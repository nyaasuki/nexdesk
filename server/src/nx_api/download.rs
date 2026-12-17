//! Downloads behind an assist link: `/a/:code/download/:os`.
//!
//! The person opening a link may have nothing installed. The page's
//! download button comes here; this server fetches the client from the
//! project's latest GitHub release once, checks it against the release's
//! `SHA256SUMS`, keeps it in `./downloads/`, and hands it out from then on
//! (GitHub can be slow or unreachable from where the person is).
//!
//! The Windows download is named `nexdesk-assist.<api in hex>.<code>.exe`.
//! The app reads its own file name on first start and opens the link, so
//! a double-click is all it takes. The name carries no key: the app asks
//! this server for it.

use super::{
    util::{self, ApiError},
    AppRef, ClientIp,
};
use super::assist::PublicBase;
use axum::{
    body::{Body, Bytes},
    extract::Path,
    http::{header, HeaderValue, StatusCode},
    response::{IntoResponse, Response},
    Extension,
};
use hbb_common::{
    log,
    sha2::{Digest, Sha256},
    tokio::{self, io::AsyncReadExt, io::AsyncWriteExt, sync::Mutex},
};
use once_cell::sync::Lazy;
use std::{
    path::PathBuf,
    time::{Duration, Instant},
};

const DIR: &str = "downloads";
/// How long the latest release is trusted before GitHub is asked again.
const RELEASE_TTL: Duration = Duration::from_secs(3600);

/// The release asset for a system, by the end of its name.
fn asset_suffix(os: &str) -> Option<&'static str> {
    match os {
        "windows" => Some("-windows-x64.exe"),
        "macos" => Some("-macos-arm64.dmg"),
        _ => None,
    }
}

pub(super) fn release_repo() -> String {
    std::env::var("NX_RELEASE_REPO")
        .ok()
        .filter(|r| r.split('/').count() == 2 && r.chars().all(|c| c.is_ascii_alphanumeric() || "-_./".contains(c)))
        .unwrap_or_else(|| "nyaasuki/nexdesk".to_owned())
}

/// The file name the Windows download is saved as.
pub fn windows_name(api: &str, code: &str) -> String {
    let hex: String = api.bytes().map(|b| format!("{:02x}", b)).collect();
    format!("nexdesk-assist.{}.{}.exe", hex, code)
}

#[derive(Clone)]
struct Asset {
    name: String,
    url: String,
    sha256: String,
}

/// Assets of the latest release, and when they were looked up.
static RELEASE: Lazy<Mutex<Option<(Instant, Vec<Asset>)>>> = Lazy::new(|| Mutex::new(None));
/// One download from GitHub at a time.
static FETCH: Lazy<Mutex<()>> = Lazy::new(|| Mutex::new(()));

fn client() -> reqwest::Result<reqwest::Client> {
    reqwest::Client::builder()
        .user_agent("nexdesk-server")
        .connect_timeout(Duration::from_secs(15))
        .build()
}

async fn latest_assets() -> Result<Vec<Asset>, String> {
    let mut cached = RELEASE.lock().await;
    if let Some((at, assets)) = cached.as_ref() {
        if at.elapsed() < RELEASE_TTL {
            return Ok(assets.clone());
        }
    }
    let c = client().map_err(|e| e.to_string())?;
    let url = format!("https://api.github.com/repos/{}/releases/latest", release_repo());
    let rel: serde_json::Value = c
        .get(&url)
        .header("Accept", "application/vnd.github+json")
        .send()
        .await
        .and_then(|r| r.error_for_status())
        .map_err(|e| e.to_string())?
        .json()
        .await
        .map_err(|e| e.to_string())?;
    let list: Vec<(String, String)> = rel["assets"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|x| Some((x["name"].as_str()?.to_owned(), x["browser_download_url"].as_str()?.to_owned())))
                .collect()
        })
        .unwrap_or_default();
    let sums_url = list
        .iter()
        .find(|(n, _)| n == "SHA256SUMS")
        .map(|(_, u)| u.clone())
        .ok_or("the release has no SHA256SUMS")?;
    let sums = c
        .get(&sums_url)
        .send()
        .await
        .and_then(|r| r.error_for_status())
        .map_err(|e| e.to_string())?
        .text()
        .await
        .map_err(|e| e.to_string())?;
    let assets: Vec<Asset> = list
        .into_iter()
        .filter_map(|(name, url)| {
            let sha256 = parse_sum(&sums, &name)?;
            Some(Asset { name, url, sha256 })
        })
        .collect();
    *cached = Some((Instant::now(), assets.clone()));
    Ok(assets)
}

/// The hash for `name` in a `sha256sum` listing.
fn parse_sum(sums: &str, name: &str) -> Option<String> {
    sums.lines().find_map(|l| {
        let mut parts = l.split_whitespace();
        let hash = parts.next()?;
        let file = parts.next()?.trim_start_matches('*');
        (file == name && hash.len() == 64 && hash.chars().all(|c| c.is_ascii_hexdigit()))
            .then(|| hash.to_ascii_lowercase())
    })
}

fn safe_name(name: &str) -> bool {
    !name.is_empty()
        && !name.starts_with('.')
        && name.chars().all(|c| c.is_ascii_alphanumeric() || "-_.".contains(c))
}

/// The asset on disk, fetched and checked first if needed.
async fn cached_file(asset: &Asset) -> Result<PathBuf, String> {
    if !safe_name(&asset.name) {
        return Err(format!("unexpected asset name {:?}", asset.name));
    }
    let path = PathBuf::from(DIR).join(&asset.name);
    let _guard = FETCH.lock().await;
    if tokio::fs::metadata(&path).await.is_ok() {
        return Ok(path);
    }
    tokio::fs::create_dir_all(DIR).await.map_err(|e| e.to_string())?;
    let tmp = PathBuf::from(DIR).join(format!(".{}.part", asset.name));
    let mut resp = client()
        .map_err(|e| e.to_string())?
        .get(&asset.url)
        .send()
        .await
        .and_then(|r| r.error_for_status())
        .map_err(|e| e.to_string())?;
    let mut file = tokio::fs::File::create(&tmp).await.map_err(|e| e.to_string())?;
    let mut hasher = Sha256::new();
    while let Some(chunk) = resp.chunk().await.map_err(|e| e.to_string())? {
        hasher.update(&chunk);
        file.write_all(&chunk).await.map_err(|e| e.to_string())?;
    }
    file.flush().await.map_err(|e| e.to_string())?;
    drop(file);
    let got: String = hasher.finalize().iter().map(|b| format!("{:02x}", b)).collect();
    if got != asset.sha256 {
        let _ = tokio::fs::remove_file(&tmp).await;
        return Err(format!("{}: SHA-256 mismatch", asset.name));
    }
    tokio::fs::rename(&tmp, &path).await.map_err(|e| e.to_string())?;
    // Older versions of the same file are no longer needed.
    if let Ok(mut dir) = tokio::fs::read_dir(DIR).await {
        let suffix = asset_suffix_of(&asset.name);
        while let Ok(Some(e)) = dir.next_entry().await {
            let n = e.file_name().to_string_lossy().to_string();
            if n != asset.name && !n.starts_with('.') && asset_suffix_of(&n) == suffix {
                let _ = tokio::fs::remove_file(e.path()).await;
            }
        }
    }
    log::info!("nexdesk download: cached {}", asset.name);
    Ok(path)
}

fn asset_suffix_of(name: &str) -> Option<&'static str> {
    ["windows", "macos"]
        .into_iter()
        .filter_map(asset_suffix)
        .find(|s| name.ends_with(s))
}

pub async fn download(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    base: PublicBase,
    Path((code, os)): Path<(String, String)>,
) -> Response {
    let ip = ip.to_string();
    let not_found = || (StatusCode::NOT_FOUND, "Not found").into_response();
    let Some(suffix) = asset_suffix(&os) else {
        return not_found();
    };
    if app.ip_limiter.check(&ip).is_err() || app.code_limiter.check("*").is_err() {
        return ApiError::too_many(60).into_response();
    }
    // Only for links that can still be opened.
    let valid = code.len() <= 32
        && matches!(
            app.store.open_assist(&util::sha256(&util::normalize_code(&code))).await,
            Ok(Some(_))
        );
    if !valid {
        app.ip_limiter.fail(&ip);
        app.code_limiter.fail("*");
        return not_found();
    }
    let assets = match latest_assets().await {
        Ok(a) => a,
        Err(err) => {
            log::warn!("nexdesk download: {}", err);
            return (StatusCode::BAD_GATEWAY, "No release available yet").into_response();
        }
    };
    let Some(asset) = assets.into_iter().find(|a| a.name.ends_with(suffix)) else {
        return (StatusCode::NOT_FOUND, "No release for this system yet").into_response();
    };
    let path = match cached_file(&asset).await {
        Ok(p) => p,
        Err(err) => {
            log::warn!("nexdesk download: {}", err);
            return (StatusCode::BAD_GATEWAY, "Download failed, try again later").into_response();
        }
    };
    let name = if os == "windows" {
        windows_name(&base.url, &util::normalize_code(&code))
    } else {
        asset.name.clone()
    };
    serve(path, &name).await
}

/// Streams a file as an attachment called `name`.
async fn serve(path: PathBuf, name: &str) -> Response {
    let mut file = match tokio::fs::File::open(&path).await {
        Ok(f) => f,
        Err(_) => return (StatusCode::NOT_FOUND, "Not found").into_response(),
    };
    let len = file.metadata().await.map(|m| m.len()).unwrap_or(0);
    let (mut tx, body) = Body::channel();
    tokio::spawn(async move {
        let mut buf = vec![0u8; 256 * 1024];
        loop {
            match file.read(&mut buf).await {
                Ok(0) | Err(_) => break,
                Ok(n) => {
                    if tx.send_data(Bytes::copy_from_slice(&buf[..n])).await.is_err() {
                        break;
                    }
                }
            }
        }
    });
    let mut res = Response::new(axum::body::boxed(body));
    let h = res.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_static("application/octet-stream"));
    if len > 0 {
        h.insert(header::CONTENT_LENGTH, HeaderValue::from(len));
    }
    if let Ok(v) = HeaderValue::from_str(&format!("attachment; filename=\"{}\"", name)) {
        h.insert(header::CONTENT_DISPOSITION, v);
    }
    h.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    res
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names() {
        assert_eq!(
            windows_name("https://h.io", "K7Q29XMA"),
            "nexdesk-assist.68747470733a2f2f682e696f.K7Q29XMA.exe"
        );
        // Upstream treats "-qs-" / "-qs.exe" in a file name as quick support
        // and "install.exe" as setup; hex and a dashless code avoid both.
        let n = windows_name("https://aqs-.example", "ABQS").to_lowercase();
        assert!(!n.contains("-qs") && !n.ends_with("install.exe"));
        assert_eq!(asset_suffix_of("nexdesk-0.1.0-windows-x64.exe"), Some("-windows-x64.exe"));
        assert!(!safe_name("../x"));
        assert!(!safe_name(".hidden"));
    }

    #[test]
    fn sums() {
        let h = "a".repeat(64);
        let s = format!("{h}  nexdesk-0.1.0-windows-x64.exe\n{h} *nexdesk-0.1.0-macos-arm64.dmg\n");
        assert_eq!(parse_sum(&s, "nexdesk-0.1.0-windows-x64.exe"), Some(h.clone()));
        assert_eq!(parse_sum(&s, "nexdesk-0.1.0-macos-arm64.dmg"), Some(h));
        assert_eq!(parse_sum(&s, "other"), None);
    }
}
