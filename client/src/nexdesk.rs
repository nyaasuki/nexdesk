//! nexdesk additions to the RustDesk client core, kept in one file so that
//! upstream updates merge cleanly.

use hbb_common::{
    config::{Config, LanPeers},
    log,
};
use std::{
    net::IpAddr,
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
}
