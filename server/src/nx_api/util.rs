//! Small helpers shared by the nexdesk API: time, random codes, tokens,
//! client IP detection, login rate limiting and the error type.

use axum::{
    http::StatusCode,
    response::{IntoResponse, Response},
    Json,
};
use hbb_common::{
    rand::{self, Rng, RngCore},
    sha2::{Digest, Sha256},
};
use serde_json::json;
use std::{
    collections::HashMap,
    net::{IpAddr, SocketAddr},
    sync::Mutex,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

/// Seconds since the Unix epoch.
pub fn now() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or_default()
}

/// Letters that can't be confused with each other when read aloud or typed
/// (no 0/O, 1/I). 32 symbols, so every character carries 5 bits.
const CODE_ALPHABET: &[u8] = b"23456789ABCDEFGHJKLMNPQRSTUVWXYZ";

/// A short human code like `K7Q2-9XMA` (40 bits). Only ever stored hashed, and
/// every endpoint that accepts one is rate limited.
pub fn new_code() -> String {
    let mut rng = rand::thread_rng();
    let chars: String = (0..8)
        .map(|_| CODE_ALPHABET[rng.gen_range(0..CODE_ALPHABET.len())] as char)
        .collect();
    format!("{}-{}", &chars[..4], &chars[4..])
}

/// Accepts what a person types: lower case, spaces, missing dash.
pub fn normalize_code(code: &str) -> String {
    code.chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .map(|c| c.to_ascii_uppercase())
        .collect()
}

/// A long random bearer token (256 bits).
pub fn new_token() -> String {
    let mut buf = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut buf);
    base64::encode_config(buf, base64::URL_SAFE_NO_PAD)
}

pub fn sha256(s: &str) -> Vec<u8> {
    Sha256::digest(s.as_bytes()).to_vec()
}

/// Whether the HTTP peer is a reverse proxy whose `X-Forwarded-For` /
/// `X-Real-IP` headers we believe. `TRUST_PROXY=yes|no|auto` (default auto:
/// trust only proxies on loopback or a private network, e.g. Caddy or Nginx on
/// the same host or in the same Docker network; a client on the internet
/// cannot fake its address this way).
pub fn trust_proxy(peer: IpAddr) -> bool {
    match std::env::var("TRUST_PROXY")
        .unwrap_or_default()
        .to_lowercase()
        .as_str()
    {
        "yes" | "y" | "true" | "1" => true,
        "no" | "n" | "false" | "0" => false,
        _ => is_private(peer),
    }
}

pub fn is_private(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(v4) => v4.is_loopback() || v4.is_private() || v4.is_link_local(),
        IpAddr::V6(v6) => {
            if let Some(v4) = v6.to_ipv4_mapped() {
                return is_private(IpAddr::V4(v4));
            }
            // fc00::/7 unique local, fe80::/10 link local
            v6.is_loopback()
                || (v6.segments()[0] & 0xfe00) == 0xfc00
                || (v6.segments()[0] & 0xffc0) == 0xfe80
        }
    }
}

/// The real client address, taking a trusted reverse proxy into account.
pub fn client_ip(peer: SocketAddr, headers: &axum::http::HeaderMap) -> IpAddr {
    let peer_ip = peer.ip();
    if !trust_proxy(peer_ip) {
        return peer_ip;
    }
    if let Some(v) = headers.get("x-forwarded-for").and_then(|v| v.to_str().ok()) {
        // The last hop is the one our proxy added; earlier ones may be forged.
        if let Some(ip) = v
            .split(',')
            .rev()
            .filter_map(|s| s.trim().parse::<IpAddr>().ok())
            .next()
        {
            return ip;
        }
    }
    if let Some(ip) = headers
        .get("x-real-ip")
        .and_then(|v| v.to_str().ok())
        .and_then(|s| s.trim().parse::<IpAddr>().ok())
    {
        return ip;
    }
    peer_ip
}

/// Counts failed attempts (wrong password, wrong code) per key, where a key is
/// a client IP or a username. Too many failures in a window lock the key out
/// for a while, so passwords and codes can't be guessed.
pub struct Limiter {
    map: Mutex<HashMap<String, Entry>>,
    max_fails: u32,
    window: Duration,
    block: Duration,
}

struct Entry {
    fails: u32,
    since: Instant,
    blocked_until: Option<Instant>,
}

impl Limiter {
    pub fn new(max_fails: u32, window: Duration, block: Duration) -> Self {
        Self {
            map: Default::default(),
            max_fails,
            window,
            block,
        }
    }

    /// `Err(seconds)` while the key is locked out.
    pub fn check(&self, key: &str) -> Result<(), u64> {
        let map = self.map.lock().unwrap();
        if let Some(Some(until)) = map.get(key).map(|e| e.blocked_until) {
            let now = Instant::now();
            if until > now {
                return Err((until - now).as_secs().max(1));
            }
        }
        Ok(())
    }

    pub fn fail(&self, key: &str) {
        let mut map = self.map.lock().unwrap();
        let now = Instant::now();
        if map.len() > 100_000 {
            // Keep memory bounded under a flood: forget entries that are idle.
            let window = self.window;
            map.retain(|_, e| {
                e.blocked_until.map_or(false, |u| u > now) || now.duration_since(e.since) < window
            });
        }
        let e = map.entry(key.to_owned()).or_insert(Entry {
            fails: 0,
            since: now,
            blocked_until: None,
        });
        if now.duration_since(e.since) > self.window {
            e.fails = 0;
            e.since = now;
        }
        e.fails += 1;
        if e.fails >= self.max_fails {
            e.blocked_until = Some(now + self.block);
            e.fails = 0;
            e.since = now;
        }
    }

    pub fn reset(&self, key: &str) {
        self.map.lock().unwrap().remove(key);
    }
}

/// Every error leaves as `{"error": "..."}` with a fitting status, which is
/// the shape the RustDesk client already understands.
#[derive(Debug)]
pub struct ApiError(pub StatusCode, pub String);

pub type ApiResult<T> = Result<T, ApiError>;

impl ApiError {
    pub fn bad(msg: impl Into<String>) -> Self {
        Self(StatusCode::BAD_REQUEST, msg.into())
    }
    pub fn unauthorized() -> Self {
        Self(StatusCode::UNAUTHORIZED, "Unauthorized".into())
    }
    pub fn forbidden() -> Self {
        Self(StatusCode::FORBIDDEN, "Forbidden".into())
    }
    pub fn not_found() -> Self {
        Self(StatusCode::NOT_FOUND, "Not found".into())
    }
    pub fn conflict(msg: impl Into<String>) -> Self {
        Self(StatusCode::CONFLICT, msg.into())
    }
    pub fn too_many(secs: u64) -> Self {
        Self(
            StatusCode::TOO_MANY_REQUESTS,
            format!("Too many attempts, try again in {} seconds", secs),
        )
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (self.0, Json(json!({ "error": self.1 }))).into_response()
    }
}

impl From<sqlx::Error> for ApiError {
    fn from(e: sqlx::Error) -> Self {
        hbb_common::log::error!("nexdesk api database error: {}", e);
        Self(StatusCode::INTERNAL_SERVER_ERROR, "Database error".into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn code_format() {
        let c = new_code();
        assert_eq!(c.len(), 9);
        assert_eq!(&c[4..5], "-");
        assert_eq!(normalize_code(&c.to_lowercase()).len(), 8);
        assert_eq!(normalize_code(" k7q2 9xma "), "K7Q29XMA");
    }

    #[test]
    fn limiter_blocks_after_max() {
        let l = Limiter::new(3, Duration::from_secs(60), Duration::from_secs(60));
        assert!(l.check("a").is_ok());
        l.fail("a");
        l.fail("a");
        assert!(l.check("a").is_ok());
        l.fail("a");
        assert!(l.check("a").is_err());
        assert!(l.check("b").is_ok());
        l.reset("a");
        assert!(l.check("a").is_ok());
    }

    #[test]
    fn proxy_trust() {
        std::env::remove_var("TRUST_PROXY");
        let mut h = axum::http::HeaderMap::new();
        h.insert("x-forwarded-for", "1.2.3.4, 5.6.7.8".parse().unwrap());
        let lan: SocketAddr = "172.18.0.1:5000".parse().unwrap();
        let wan: SocketAddr = "8.8.8.8:5000".parse().unwrap();
        assert_eq!(client_ip(lan, &h).to_string(), "5.6.7.8");
        assert_eq!(client_ip(wan, &h).to_string(), "8.8.8.8");
    }
}
