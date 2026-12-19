//! nexdesk additions to the RustDesk client core, kept in one file so that
//! upstream updates merge cleanly.

use hbb_common::{
    config::{Config, LanPeers},
    log,
};
use std::{
    collections::HashSet,
    net::{IpAddr, Ipv4Addr, SocketAddr, UdpSocket},
    time::{Duration, Instant},
};

/// Hours between automatic changes of the one-time (temporary) password.
/// `0` turns the rotation off. Default: 2.
pub const OPTION_TEMP_PASSWORD_ROTATE_HOURS: &str = "nx-temporary-password-rotate-hours";
const DEFAULT_ROTATE_HOURS: u64 = 2;

/// A random key this computer makes and gives to its account's server
/// (`PUT /api/nx/devices/:id/key`). The server hands it only to the same
/// account, whose other computers send it as the password: they connect to
/// their own devices with no password prompt and no click. Shared devices
/// and help links never see it. Kept in `Config` so the service reads it too.
pub const OPTION_DEVICE_KEY: &str = "nx-device-key";

/// Whether a login presented this computer's device key. [check] hashes a
/// candidate with the connection's salt and compares it to what was sent.
pub fn device_key_ok(check: impl Fn(&str) -> bool) -> bool {
    let key = Config::get_option(OPTION_DEVICE_KEY);
    key.len() >= 32 && check(&key)
}

/// Whether a direct IP connection comes from the local network. Direct IP
/// access is on by default in nexdesk, but only for these addresses: a
/// computer with a public IP or a forwarded port would otherwise invite the
/// whole internet to guess its password. Connections from outside go through
/// a nexdesk server instead.
///
/// Allowed: private IPv4 (10/8, 172.16/12, 192.168/16), loopback, link-local,
/// carrier-grade NAT 100.64/10 (also used by Tailscale and similar VPNs),
/// IPv6 unique-local fc00::/7 and link-local fe80::/10.
pub fn is_lan_addr(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(v4) => {
            let o = v4.octets();
            v4.is_private()
                || v4.is_loopback()
                || v4.is_link_local()
                || (o[0] == 100 && (o[1] & 0xc0) == 64)
        }
        IpAddr::V6(v6) => {
            if let Some(v4) = v6.to_ipv4_mapped() {
                return is_lan_addr(IpAddr::V4(v4));
            }
            let s = v6.segments()[0];
            v6.is_loopback() || (s & 0xfe00) == 0xfc00 || (s & 0xffc0) == 0xfe80
        }
    }
}

/// Peers found by LAN discovery, with the addresses they answered from, as
/// JSON `[{"id", "hostname", "username", "platform", "ips": [...]}]`. Without
/// a server the home page connects to them by IP.
pub fn lan_peers_json() -> String {
    let peers: Vec<_> = LanPeers::load()
        .peers
        .into_iter()
        .map(|p| {
            serde_json::json!({
                "id": p.id,
                "hostname": p.hostname,
                "username": p.username,
                "platform": p.platform,
                "ips": p.ip_mac.into_keys().collect::<Vec<_>>(),
            })
        })
        .collect();
    serde_json::to_string(&peers).unwrap_or_default()
}

/// LAN discovery pings 255.255.255.255, which never crosses a NAT. A
/// virtual machine on its host's NAT network then cannot find the computer
/// it runs on, although that computer is right there: it is the network's
/// gateway (Hyper-V's Default Switch; VirtualBox's 10.0.2.2 where its NAT
/// lets the guest reach the host) or its first address (VMware's host
/// adapter, x.x.x.1). So from each local address also ping, one by one, the
/// network's own broadcast address, its gateway and its first address.
/// Private networks only; nothing goes to the internet.
#[cfg(not(target_os = "ios"))]
pub fn send_discovery_extra(sockets: &[UdpSocket], msg: &[u8], port: u16) {
    let interfaces = default_net::get_interfaces();
    let mine: HashSet<Ipv4Addr> = interfaces
        .iter()
        .flat_map(|i| i.ipv4.iter().map(|n| n.addr))
        .collect();
    for socket in sockets {
        let Ok(SocketAddr::V4(local)) = socket.local_addr() else {
            continue;
        };
        for iface in &interfaces {
            let gateway = match iface.gateway.as_ref().map(|g| g.ip_addr) {
                Some(IpAddr::V4(v4)) => Some(v4),
                _ => None,
            };
            for net in iface.ipv4.iter().filter(|n| n.addr == *local.ip()) {
                for to in discovery_targets(net.addr, net.prefix_len, gateway) {
                    if !mine.contains(&to) {
                        socket.send_to(msg, SocketAddr::from((to, port))).ok();
                    }
                }
            }
        }
    }
}

/// See [send_discovery_extra]: broadcast address, gateway and first address
/// of the private network `addr/prefix`.
fn discovery_targets(addr: Ipv4Addr, prefix: u8, gateway: Option<Ipv4Addr>) -> Vec<Ipv4Addr> {
    if !addr.is_private() || !(8..=30).contains(&prefix) {
        return vec![];
    }
    let mask = u32::MAX << (32 - prefix);
    let network = u32::from(addr) & mask;
    let mut out = vec![
        Ipv4Addr::from(network | !mask),
        Ipv4Addr::from(network + 1),
    ];
    if let Some(g) = gateway.filter(|g| g.is_private() && !out.contains(g)) {
        out.push(g);
    }
    out
}

fn rotate_hours() -> u64 {
    Config::get_option(OPTION_TEMP_PASSWORD_ROTATE_HOURS)
        .trim()
        .parse::<u64>()
        .unwrap_or(DEFAULT_ROTATE_HOURS)
}

/// Changes the one-time password every few hours (on top of RustDesk's own
/// change after each session), so a password seen on screen or sent to
/// someone stops working by itself. Runs in the server process.
pub fn start_temporary_password_rotation() {
    let spawned = std::thread::Builder::new()
        .name("nx-temp-password".into())
        .spawn(|| {
            let mut last = Instant::now();
            loop {
                std::thread::sleep(Duration::from_secs(60));
                let hours = rotate_hours();
                if hours == 0 {
                    last = Instant::now();
                    continue;
                }
                if last.elapsed() >= Duration::from_secs(hours * 3600) {
                    hbb_common::password_security::update_temporary_password();
                    log::info!("one-time password rotated (every {} h)", hours);
                    last = Instant::now();
                }
            }
        });
    if let Err(err) = spawned {
        log::warn!("could not start one-time password rotation: {}", err);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lan_addresses() {
        for a in [
            "192.168.1.5",
            "10.0.0.2",
            "172.20.1.1",
            "127.0.0.1",
            "169.254.3.4",
            "100.101.102.103",
            "fd00::1",
            "fe80::1",
            "::1",
            "::ffff:192.168.0.9",
        ] {
            assert!(is_lan_addr(a.parse().unwrap()), "{a}");
        }
        for a in ["8.8.8.8", "172.32.0.1", "100.128.0.1", "2001:db8::1", "::ffff:1.2.3.4"] {
            assert!(!is_lan_addr(a.parse().unwrap()), "{a}");
        }
    }

    #[test]
    fn discovery_reaches_a_vm_host() {
        let ip = |s: &str| s.parse::<Ipv4Addr>().unwrap();
        // VirtualBox NAT: the host is the gateway, 10.0.2.2.
        assert_eq!(
            discovery_targets(ip("10.0.2.15"), 24, Some(ip("10.0.2.2"))),
            [ip("10.0.2.255"), ip("10.0.2.1"), ip("10.0.2.2")]
        );
        // VMware NAT: gateway .2, the host's adapter .1.
        assert_eq!(
            discovery_targets(ip("192.168.80.128"), 24, Some(ip("192.168.80.2"))),
            [ip("192.168.80.255"), ip("192.168.80.1"), ip("192.168.80.2")]
        );
        // Hyper-V Default Switch: /20, gateway is the host and the first address.
        assert_eq!(
            discovery_targets(ip("172.29.70.5"), 20, Some(ip("172.29.64.1"))),
            [ip("172.29.79.255"), ip("172.29.64.1")]
        );
        // Not private, or no room for a network: nothing extra.
        assert!(discovery_targets(ip("8.8.8.8"), 24, None).is_empty());
        assert!(discovery_targets(ip("100.101.102.103"), 10, None).is_empty());
        assert!(discovery_targets(ip("192.168.1.5"), 32, None).is_empty());
        // A public gateway is never pinged.
        assert_eq!(
            discovery_targets(ip("192.168.1.5"), 24, Some(ip("8.8.8.8"))),
            [ip("192.168.1.255"), ip("192.168.1.1")]
        );
    }
}
