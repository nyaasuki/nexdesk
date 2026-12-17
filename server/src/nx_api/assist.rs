//! Assist links, long-term help links, the web page they open, and the
//! connection gate that keeps guests reachable only by the link's owner.
//!
//! - A one-time **assist link** (`kind` "once") lets someone with no account
//!   join this server for one session: it opens for 30 minutes and works once.
//! - A long-term **help link** ("help") lets family raise a help request
//!   whenever they need one; each request stays open for 30 minutes.
//! - A **control link** ("control") is the other direction: someone with no
//!   account opens it to connect to the owner's computer. It works once, for
//!   30 minutes, and only for that one computer.
//!
//! Either way the other computer gets a guest token, never an account. A
//! guest that joined to be helped is reachable only by the link's owner; one
//! that came to help can reach only the owner's computer. The person being
//! connected to still clicks "Allow" for every connection.

use super::{
    store::{Assist, RedeemError},
    util::{self, now, ApiError, ApiResult},
    AppRef, Auth, ClientIp,
};
use axum::{
    async_trait,
    extract::{ConnectInfo, ContentLengthLimit, FromRequest, Path, RequestParts},
    http::{header, HeaderMap, HeaderValue, StatusCode},
    response::{IntoResponse, Response},
    Extension, Json,
};
use hbb_common::log;
use once_cell::sync::OnceCell;
use serde_derive::Deserialize;
use serde_json::{json, Value};
use std::net::SocketAddr;

/// Active one-time links per account.
pub const MAX_ONCE_LINKS: i64 = 5;
/// Help links per account.
pub const MAX_HELP_LINKS: i64 = 10;

type Body<T> = ContentLengthLimit<Json<T>, { 16 * 1024 }>;

static APP: OnceCell<AppRef> = OnceCell::new();

pub(super) fn install(app: AppRef) {
    APP.set(app).ok();
}

/// Whether the rendezvous server should pass a connection request on to
/// `target`. `token` is the requester's API session token (the client sends
/// it with every request).
///
/// - A computer that joined through a link: only its link's owner, and only
///   while the request or session is open.
/// - Any other device: only someone signed in to an account on this server,
///   unless `NX_ALLOW_ANONYMOUS=Y`. The server's key is public (it is in every
///   link), so without this anyone could use the server to reach its devices.
pub async fn may_connect(target: &str, token: &str) -> Gate {
    let Some(app) = APP.get() else {
        // The API is not running (failed to start): behave like stock hbbs.
        return Gate::Allow;
    };
    if !token.is_empty() {
        match app.store.controller_gate(&util::sha256(token), target).await {
            Ok(true) => return Gate::Allow,
            Ok(false) => {}
            Err(err) => log::warn!("nexdesk gate: controller lookup failed: {}", err),
        }
    }
    let user = if token.is_empty() {
        None
    } else {
        match app.store.session_user(&util::sha256(token)).await {
            Ok(u) => u,
            Err(err) => {
                log::warn!("nexdesk gate: session lookup failed: {}", err);
                None
            }
        }
    };
    let guest = match app.store.guest_gate(target).await {
        Ok(g) => g,
        Err(err) => {
            log::warn!("nexdesk gate: guest lookup failed: {}", err);
            return Gate::NotFound;
        }
    };
    decide(guest, user.map(|u| u.id), allow_anonymous())
}

/// `guest`: `None` for an ordinary device, `Some(owner)` for one that joined
/// through a link (`Some(None)` once that has ended).
fn decide(guest: Option<Option<i64>>, user: Option<i64>, anonymous_ok: bool) -> Gate {
    match guest {
        Some(Some(owner)) if user == Some(owner) => Gate::Allow,
        Some(_) => Gate::NotFound,
        None if user.is_some() || anonymous_ok => Gate::Allow,
        None => Gate::SignIn,
    }
}

#[derive(Debug, PartialEq)]
pub enum Gate {
    Allow,
    /// Answer as if the ID did not exist.
    NotFound,
    /// Tell the requester to sign in to this server first.
    SignIn,
}

pub(super) fn allow_anonymous() -> bool {
    matches!(
        std::env::var("NX_ALLOW_ANONYMOUS")
            .unwrap_or_default()
            .to_uppercase()
            .as_str(),
        "Y" | "YES" | "TRUE" | "1"
    )
}

// ---- the owner's links ----

#[derive(Deserialize)]
pub struct CreateReq {
    kind: String,
    #[serde(default)]
    note: String,
    /// For "control": this computer's ID, which must be the caller's own.
    #[serde(default)]
    id: String,
}

fn link_json(a: &Assist, base: &PublicBase) -> Value {
    json!({
        "id": a.id,
        "kind": a.kind,
        "note": a.note,
        "created_at": a.created_at,
        "expires_at": a.expires_at,
        "used_at": a.used_at,
        // Help links can be copied again; one-time codes are shown once.
        "url": if a.code.is_empty() { Value::Null } else { json!(base.link(&a.code)) },
    })
}

pub async fn create(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    base: PublicBase,
    ContentLengthLimit(Json(req)): Body<CreateReq>,
) -> ApiResult<Json<Value>> {
    let (kind, max) = match req.kind.as_str() {
        "once" => ("once", MAX_ONCE_LINKS),
        "control" => ("control", MAX_ONCE_LINKS),
        "help" => ("help", MAX_HELP_LINKS),
        _ => return Err(ApiError::bad("kind must be once, control or help")),
    };
    let target = if kind == "control" {
        let own = match app.store.device(&req.id).await? {
            Some(d) => d.owner_id == Some(auth.user.id),
            None => false,
        };
        if !own {
            return Err(ApiError::forbidden());
        }
        req.id.as_str()
    } else {
        ""
    };
    if app.store.live_assist_count(auth.user.id, kind == "help").await? >= max {
        return Err(ApiError::conflict(format!("at most {} links", max)));
    }
    let note = req.note.trim().chars().take(100).collect::<String>();
    let code = util::new_code();
    let hash = util::sha256(&util::normalize_code(&code));
    let stored_code = if kind == "help" { code.as_str() } else { "" };
    let a = app
        .store
        .create_assist(kind, &hash, stored_code, auth.user.id, &note, target)
        .await?;
    let mut out = link_json(&a, &base);
    out["code"] = json!(code);
    out["url"] = json!(base.link(&code));
    Ok(Json(out))
}

pub async fn list(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    base: PublicBase,
) -> ApiResult<Json<Value>> {
    let links: Vec<Value> = app
        .store
        .assists_for(auth.user.id)
        .await?
        .iter()
        .map(|a| link_json(a, &base))
        .collect();
    Ok(Json(json!({ "links": links, "server_time": now() })))
}

pub async fn revoke(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    Path(id): Path<i64>,
) -> ApiResult<Json<Value>> {
    if !app.store.revoke_assist(id, auth.user.id).await? {
        return Err(ApiError::not_found());
    }
    Ok(Json(json!({})))
}

/// The "temporary assist" group of the owner's home page.
pub async fn guests_json(app: &AppRef, owner_id: i64) -> ApiResult<Vec<Value>> {
    let mut out = Vec::new();
    for g in app.store.guests_for(owner_id).await? {
        let online = super::routes::is_registered(app, &g.device_id).await;
        out.push(json!({
            "id": g.device_id,
            "kind": g.kind,
            "note": g.note,
            "hostname": g.hostname,
            "platform": g.platform,
            "since": g.created_at,
            "expires_at": g.expires_at,
            "status": if online { "online" } else { "offline" },
        }));
    }
    Ok(out)
}

// ---- the guest's side ----

#[derive(Deserialize)]
pub struct RedeemReq {
    code: String,
    id: String,
    #[serde(default)]
    hostname: String,
    #[serde(default)]
    platform: String,
}

fn valid_device_id(id: &str) -> bool {
    !id.is_empty() && id.len() <= 100 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// Exchanges a link's code for a guest token. For a one-time link this uses
/// it up; for a help link it raises a new help request.
pub async fn redeem(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    ContentLengthLimit(Json(req)): Body<RedeemReq>,
) -> ApiResult<Json<Value>> {
    let ip = ip.to_string();
    if !valid_device_id(&req.id) {
        return Err(ApiError::bad("invalid id"));
    }
    app.ip_limiter.check(&ip).map_err(ApiError::too_many)?;
    app.code_limiter.check("*").map_err(ApiError::too_many)?;
    let token = util::new_token();
    let hostname = req.hostname.trim().chars().take(100).collect::<String>();
    let platform = req.platform.trim().chars().take(20).collect::<String>();
    let r = app
        .store
        .redeem_assist(
            &util::sha256(&util::normalize_code(&req.code)),
            &req.id,
            &hostname,
            &platform,
            &util::sha256(&token),
        )
        .await?;
    match r {
        Ok(r) => Ok(Json(json!({
            "token": token,
            "kind": r.assist.kind,
            "helper": display_name(&r.owner),
            "helper_username": r.owner.username,
            "expires_at": r.expires_at,
            // For "control": the computer to connect to.
            "target": r.assist.target_id,
        }))),
        Err(RedeemError::TooSoon) => Err(ApiError::too_many(super::store::HELP_REQUEST_INTERVAL as u64)),
        Err(RedeemError::Invalid) => {
            app.ip_limiter.fail(&ip);
            app.code_limiter.fail("*");
            Err(ApiError::not_found())
        }
    }
}

#[derive(Deserialize)]
pub struct PeekReq {
    code: String,
}

/// Who a link belongs to, without using it: the app shows "Ask 岛风 for
/// help" before a help link is added. Says no more than the link's web page.
pub async fn peek(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    ContentLengthLimit(Json(req)): Body<PeekReq>,
) -> ApiResult<Json<Value>> {
    let ip = ip.to_string();
    app.ip_limiter.check(&ip).map_err(ApiError::too_many)?;
    app.code_limiter.check("*").map_err(ApiError::too_many)?;
    match app
        .store
        .open_assist(&util::sha256(&util::normalize_code(&req.code)))
        .await?
    {
        Some((a, owner)) => Ok(Json(json!({
            "kind": a.kind,
            "helper": display_name(&owner),
            "helper_username": owner.username,
        }))),
        None => {
            app.ip_limiter.fail(&ip);
            app.code_limiter.fail("*");
            Err(ApiError::not_found())
        }
    }
}

/// The guest ends the session (the "Disconnect" button), after which nobody
/// can connect to it through this server.
pub async fn end(Extension(app): Extension<AppRef>, headers: HeaderMap) -> ApiResult<Json<Value>> {
    let token = headers
        .get(header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .map(str::trim)
        .unwrap_or_default();
    if token.is_empty() || !app.store.end_guest(&util::sha256(token)).await? {
        return Err(ApiError::unauthorized());
    }
    Ok(Json(json!({})))
}

fn display_name(u: &super::store::User) -> String {
    if u.display_name.trim().is_empty() {
        u.username.clone()
    } else {
        u.display_name.clone()
    }
}

// ---- the web page ----

/// Where this server is reached from the outside: `NX_PUBLIC_URL`, or the
/// request's host (through a trusted reverse proxy, its forwarded host).
pub struct PublicBase {
    /// e.g. `https://home.example.com`
    pub url: String,
    /// e.g. `home.example.com`, the address the app connects to.
    pub host: String,
}

impl PublicBase {
    fn link(&self, code: &str) -> String {
        format!("{}/a/{}", self.url, code)
    }

    fn from_parts(peer: SocketAddr, headers: &HeaderMap) -> Self {
        if let Ok(url) = std::env::var("NX_PUBLIC_URL") {
            let url = url.trim().trim_end_matches('/').to_owned();
            if !url.is_empty() {
                let host = url.split("://").nth(1).unwrap_or(&url).split('/').next().unwrap_or("");
                return Self {
                    host: strip_port(host).to_owned(),
                    url,
                };
            }
        }
        let get = |name: &str| {
            headers
                .get(name)
                .and_then(|v| v.to_str().ok())
                .map(|v| v.split(',').next().unwrap_or("").trim().to_owned())
                .filter(|v| !v.is_empty())
        };
        let proxied = util::trust_proxy(peer.ip());
        let mut host = get("host").unwrap_or_default();
        let mut proto = "http".to_owned();
        if proxied {
            if let Some(h) = get("x-forwarded-host") {
                host = h;
            }
            if let Some(p) = get("x-forwarded-proto") {
                if p == "https" || p == "http" {
                    proto = p;
                }
            }
        }
        if !valid_host(&host) {
            host = peer_host(peer);
        }
        Self {
            url: format!("{}://{}", proto, host),
            host: strip_port(&host).to_owned(),
        }
    }
}

fn valid_host(h: &str) -> bool {
    !h.is_empty()
        && h.len() <= 255
        && h.chars().all(|c| c.is_ascii_alphanumeric() || ".-:[]".contains(c))
}

fn peer_host(peer: SocketAddr) -> String {
    // Should not happen with HTTP/1.1, which requires Host.
    format!("{}", SocketAddr::new(peer.ip(), 21114))
}

fn strip_port(host: &str) -> &str {
    if let Some(rest) = host.strip_prefix('[') {
        // [v6]:port
        return rest.split(']').next().unwrap_or(rest);
    }
    match host.rsplit_once(':') {
        Some((h, p)) if !h.contains(':') && p.chars().all(|c| c.is_ascii_digit()) => h,
        _ => host,
    }
}

#[async_trait]
impl<B: Send> FromRequest<B> for PublicBase {
    type Rejection = ApiError;
    async fn from_request(req: &mut RequestParts<B>) -> Result<Self, Self::Rejection> {
        let peer = req
            .extensions()
            .get::<ConnectInfo<SocketAddr>>()
            .map(|c| c.0)
            .unwrap_or_else(|| SocketAddr::from(([127, 0, 0, 1], 0)));
        Ok(Self::from_parts(peer, req.headers()))
    }
}

const PAGE: &str = include_str!("assist_page.html");

fn html_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&#39;"),
            _ => out.push(c),
        }
    }
    out
}

fn url_encode(s: &str) -> String {
    let mut out = String::new();
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-_.~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{:02X}", b));
        }
    }
    out
}

fn download_url() -> String {
    std::env::var("NX_DOWNLOAD_URL")
        .ok()
        .filter(|s| s.starts_with("https://") || s.starts_with("http://"))
        .unwrap_or_else(|| "https://github.com/nyaasuki/nexdesk/releases/latest".to_owned())
}

/// The app link: `nexdesk://nx/assist?server=…&api=…&key=…&code=…`.
fn app_link(base: &PublicBase, key: &str, code: &str) -> String {
    format!(
        "nexdesk://nx/assist?server={}&api={}&key={}&code={}",
        url_encode(&base.host),
        url_encode(&base.url),
        url_encode(key),
        url_encode(code)
    )
}

/// Whether the browser prefers Chinese (its first `Accept-Language` tag);
/// everyone else gets English.
pub fn prefers_chinese(headers: &HeaderMap) -> bool {
    headers
        .get(header::ACCEPT_LANGUAGE)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.split(',').next())
        .map(|tag| tag.trim().to_ascii_lowercase().starts_with("zh"))
        .unwrap_or(false)
}

/// Fixed texts of the page, as `(key, Chinese, English)`.
const PAGE_TEXT: &[(&str, &str, &str)] = &[
    ("lang", "zh-CN", "en"),
    ("from", "来自", "From"),
    ("cap", "点了之后会怎样", "What happens next"),
    (
        "step1",
        "打开 nexdesk。没装的话会提示下载，下载后双击打开就行。",
        "nexdesk opens. If it isn't installed, download it and double-click to open.",
    ),
    ("footer", "开源远程桌面", "open-source remote desktop"),
    ("close", "关闭", "Close"),
    ("opening", "正在打开 nexdesk…", "Opening nexdesk…"),
    (
        "opening_hint",
        "浏览器问“要打开 nexdesk 吗？”时，点“打开”。",
        "If your browser asks to open nexdesk, click Open.",
    ),
    ("install", "还没安装 nexdesk？", "nexdesk not installed?"),
    (
        "install_hint",
        "安装后打开 nexdesk，再回来点一次上面的按钮。",
        "Install and open nexdesk, then click the button above again.",
    ),
    ("download", "下载 nexdesk", "Download nexdesk"),
    ("installed", "已经装了？", "Already installed?"),
    ("retry", "再试一次", "Try again"),
];

pub fn render_page(
    base: &PublicBase,
    key: &str,
    code: &str,
    found: Option<(&Assist, &str)>,
    zh: bool,
) -> String {
    let l = |c: String, e: String| if zh { c } else { e };
    let host = html_escape(&base.host);
    let step = |i: u8, text: String| {
        format!(r#"<div class="step"><i>{}</i><span>{}</span></div>"#, i, text)
    };
    let (state, name, title, sub, button, steps, warn, link) = match found {
        None => (
            "invalid",
            String::new(),
            l("这个链接已失效".into(), "This link no longer works".into()),
            l("请让对方重新发一个。".into(), "Ask for a new one.".into()),
            String::new(),
            String::new(),
            String::new(),
            String::new(),
        ),
        Some((a, name)) => {
            let n = html_escape(name);
            let link = html_escape(&app_link(base, key, code));
            let trust = l(
                format!("只在你认识并信任 {} 时点击。nexdesk 不会让你输入密码，也不会让你付款。", n),
                format!("Only click if you know and trust {}. nexdesk never asks for passwords or payment.", n),
            );
            let once = l(
                "这个链接 30 分钟内有效，只能用一次。".into(),
                "This link works once, within 30 minutes.".into(),
            );
            let controlled = step(
                2,
                l(
                    format!("{0} 连接时，你的电脑会再弹一次确认。点“允许”后，{0} 能看到你的屏幕，并操作你的鼠标和键盘。", n),
                    format!("When {0} connects, your computer asks again. After you click Allow, {0} can see your screen and use your mouse and keyboard.", n),
                ),
            ) + &step(
                3,
                l(
                    "随时点屏幕角落的“断开”就能结束。".into(),
                    "Click Disconnect in the corner of the screen to end it any time.".into(),
                ),
            );
            match a.kind.as_str() {
                "once" => (
                    "once",
                    n.clone(),
                    l(format!("{} 想帮你看看电脑", n), format!("{} wants to help with your computer", n)),
                    l(format!("{} 发来了一个远程协助链接。", n), format!("{} sent you a remote help link.", n)),
                    l(format!("让 {} 控制你的电脑", n), format!("Let {} control your computer", n)),
                    controlled,
                    format!("{} {}", trust, once),
                    link,
                ),
                "control" => (
                    "control",
                    n.clone(),
                    l(format!("{} 请你帮忙看看电脑", n), format!("{} asked you to help with their computer", n)),
                    l(format!("{} 发来了一个远程协助链接。", n), format!("{} sent you a remote help link.", n)),
                    l(format!("连接 {} 的电脑", n), format!("Connect to {}'s computer", n)),
                    step(
                        2,
                        l(
                            format!("nexdesk 会直接连接 {0} 的电脑，{0} 点“允许”后你就能操作。", n),
                            format!("nexdesk connects to {0}'s computer. Once {0} clicks Allow, you can use it.", n),
                        ),
                    ) + &step(3, l("关掉连接窗口就结束。".into(), "Close the window to end it.".into())),
                    once,
                    link,
                ),
                _ => (
                    "help",
                    n.clone(),
                    l(format!("有问题时，向 {} 求助", n), format!("Ask {} for help when you need it", n)),
                    l(
                        format!("第一次点会添加 {} 为求助对象，以后在 nexdesk 的“求助”里点一下就行。", n),
                        format!("The first click adds {}. After that, use Ask for help in nexdesk.", n),
                    ),
                    l(format!("向 {} 求助", n), format!("Ask {} for help", n)),
                    controlled,
                    trust,
                    link,
                ),
            }
        }
    };
    let initial = name.chars().next().map(String::from).unwrap_or_default();
    let icon = if state == "help" {
        // life buoy
        r#"<circle cx="12" cy="12" r="10"/><path d="m4.93 4.93 4.24 4.24"/><path d="m14.83 9.17 4.24-4.24"/><path d="m14.83 14.83 4.24 4.24"/><path d="m9.17 14.83-4.24 4.24"/><circle cx="12" cy="12" r="4"/>"#
    } else {
        // monitor
        r#"<rect width="20" height="14" x="2" y="3" rx="2"/><line x1="8" x2="16" y1="21" y2="21"/><line x1="12" x2="12" y1="17" y2="21"/>"#
    };
    let page = PAGE
        .replace("{{state}}", state)
        .replace("{{host}}", &host)
        .replace("{{initial}}", &initial)
        .replace("{{name}}", &name)
        .replace("{{title}}", &title)
        .replace("{{sub}}", &sub)
        .replace("{{icon}}", icon)
        .replace("{{button}}", &button)
        .replace("{{steps}}", &steps)
        .replace("{{warn}}", &warn)
        .replace("{{app_link}}", &link)
        .replace("{{code_path}}", &html_escape(&url_encode(code)))
        .replace("{{download}}", &html_escape(&download_url()));
    let mut page = page;
    for (k, c, e) in PAGE_TEXT {
        page = page.replace(&format!("{{{{t:{}}}}}", k), if zh { c } else { e });
    }
    page
}

pub async fn page(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    base: PublicBase,
    Path(code): Path<String>,
    headers: HeaderMap,
) -> Response {
    let zh = prefers_chinese(&headers);
    let ip = ip.to_string();
    let limited = app.ip_limiter.check(&ip).is_err() || app.code_limiter.check("*").is_err();
    let found = if limited || code.len() > 32 {
        None
    } else {
        match app
            .store
            .open_assist(&util::sha256(&util::normalize_code(&code)))
            .await
        {
            Ok(f) => f,
            Err(err) => {
                log::warn!("nexdesk assist page: {}", err);
                None
            }
        }
    };
    if found.is_none() && !limited {
        app.ip_limiter.fail(&ip);
        app.code_limiter.fail("*");
    }
    let status = if found.is_some() {
        StatusCode::OK
    } else {
        StatusCode::NOT_FOUND
    };
    let body = match &found {
        Some((a, owner)) => render_page(&base, &app.key, &code, Some((a, &display_name(owner))), zh),
        None => render_page(&base, &app.key, &code, None, zh),
    };
    let mut res = (status, body).into_response();
    let h = res.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_static("text/html; charset=utf-8"));
    h.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    // The code is in the URL: never send it on as a referrer.
    h.insert(header::REFERRER_POLICY, HeaderValue::from_static("no-referrer"));
    h.insert(header::X_FRAME_OPTIONS, HeaderValue::from_static("DENY"));
    h.insert(
        header::CONTENT_SECURITY_POLICY,
        HeaderValue::from_static(
            "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'",
        ),
    );
    res
}

#[cfg(test)]
mod tests {
    use super::*;

    fn base() -> PublicBase {
        PublicBase {
            url: "https://home.example.com".into(),
            host: "home.example.com".into(),
        }
    }

    #[test]
    fn hosts() {
        assert_eq!(strip_port("home.example.com:443"), "home.example.com");
        assert_eq!(strip_port("1.2.3.4:21114"), "1.2.3.4");
        assert_eq!(strip_port("[::1]:21114"), "::1");
        assert_eq!(strip_port("home.example.com"), "home.example.com");
        assert!(valid_host("home.example.com:21114"));
        assert!(!valid_host("evil.com/<script>"));
        assert!(!valid_host(""));
    }

    #[test]
    fn page_escapes_names() {
        let a = Assist {
            id: 1,
            kind: "once".into(),
            code: String::new(),
            owner_id: 1,
            note: String::new(),
            created_at: 0,
            expires_at: Some(1),
            used_at: None,
            target_id: String::new(),
        };
        let html = render_page(&base(), "KEY+/=", "K7Q2-9XMA", Some((&a, "<b>岛风</b>")), true);
        assert!(html.contains("让 &lt;b&gt;岛风&lt;/b&gt; 控制你的电脑"));
        assert!(!html.contains("<b>岛风"));
        assert!(html.contains("nexdesk://nx/assist?server=home.example.com&amp;api=https%3A%2F%2Fhome.example.com&amp;key=KEY%2B%2F%3D&amp;code=K7Q2-9XMA"));
        assert!(html.contains("30 分钟内有效"));
        let gone = render_page(&base(), "KEY", "nope", None, true);
        assert!(gone.contains("这个链接已失效"));
        assert!(!gone.contains("nexdesk://"));
    }

    #[test]
    fn control_page() {
        let a = Assist {
            id: 1,
            kind: "control".into(),
            code: String::new(),
            owner_id: 1,
            note: String::new(),
            created_at: 0,
            expires_at: Some(1),
            used_at: None,
            target_id: "111".into(),
        };
        let html = render_page(&base(), "KEY", "ABCD-EFGH", Some((&a, "岛风")), true);
        assert!(html.contains("连接 岛风 的电脑"));
        assert!(html.contains("data-state=\"control\""));
        assert!(!html.contains("{{"));
        let en = render_page(&base(), "KEY", "ABCD-EFGH", Some((&a, "Dao")), false);
        assert!(en.contains("Connect to Dao's computer"));
        assert!(en.contains("lang=\"en\""));
        assert!(!en.contains("{{"));
        // No Chinese left on the English page.
        assert!(!en.chars().any(|c| ('\u{4e00}'..='\u{9fff}').contains(&c)));
    }

    #[test]
    fn gate() {
        // Ordinary devices: any account, or anyone if the server allows it.
        assert_eq!(decide(None, Some(1), false), Gate::Allow);
        assert_eq!(decide(None, None, false), Gate::SignIn);
        assert_eq!(decide(None, None, true), Gate::Allow);
        // Guests: only the link's owner, never anonymous, never once ended.
        assert_eq!(decide(Some(Some(1)), Some(1), false), Gate::Allow);
        assert_eq!(decide(Some(Some(1)), Some(2), true), Gate::NotFound);
        assert_eq!(decide(Some(Some(1)), None, true), Gate::NotFound);
        assert_eq!(decide(Some(None), Some(1), true), Gate::NotFound);
    }

    #[test]
    fn device_ids() {
        assert!(valid_device_id("123456789"));
        assert!(!valid_device_id(""));
        assert!(!valid_device_id("a b"));
    }
}
