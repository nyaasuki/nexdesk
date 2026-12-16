//! nexdesk account API, served by hbbs itself on port 21114 (rendezvous port
//! minus 2, where the RustDesk client already looks for an API server).
//!
//! What it does:
//! - accounts and sign-in (RustDesk-compatible `/api/login`, `/api/logout`,
//!   `/api/currentUser`, so the stock client login keeps working);
//! - device presence (RustDesk-compatible `/api/heartbeat` and
//!   `/api/sysinfo`), combined with hbbs' own registration table to tell
//!   online / busy / abnormal / offline;
//! - nexdesk endpoints under `/api/nx/` for the home page, the encrypted
//!   server keychain, first-run setup and in-app administration.
//!
//! The API speaks plain HTTP. Put it behind a reverse proxy (Caddy, Nginx)
//! for HTTPS; see server/README.md.

mod assist;
mod download;
mod routes;
mod store;
mod util;

use crate::peer::PeerMap;
use axum::{
    async_trait,
    extract::{ConnectInfo, FromRequest, RequestParts},
    http::header::AUTHORIZATION,
    Extension,
};
use hbb_common::{log, tokio};
use std::{
    net::{IpAddr, SocketAddr},
    sync::{Arc, Mutex},
    time::Duration,
};
use store::{Store, User};
use util::{ApiError, Limiter};

pub use assist::{may_connect, Gate};

pub struct App {
    store: Store,
    pm: PeerMap,
    /// hbbs' public key (base64), handed to clients so they only need to
    /// type the server's address.
    key: String,
    /// One-time setup code, hashed. Present only while the server has no
    /// administrator; whoever enters it first becomes the administrator.
    setup_code: Mutex<Option<Vec<u8>>>,
    /// Failed sign-ins and code attempts, per client IP.
    ip_limiter: Limiter,
    /// Failed sign-ins per username, so one account can't be guessed at from
    /// many addresses.
    user_limiter: Limiter,
    /// Wrong setup and invite codes from everyone together. Behind some
    /// proxies the per-IP limit can be dodged by faking `X-Forwarded-For`;
    /// this caps guessing anyway (the codes have 40 bits).
    code_limiter: Limiter,
}

pub type AppRef = Arc<App>;

/// Starts the API next to the rendezvous server. Failures are logged and
/// leave hbbs running: signalling and relaying must not depend on the API.
pub fn spawn(pm: PeerMap, key: String, rendezvous_port: i32) {
    tokio::spawn(async move {
        if let Err(err) = run(pm, key, rendezvous_port).await {
            log::error!("nexdesk API stopped: {}", err);
        }
    });
}

async fn run(pm: PeerMap, key: String, rendezvous_port: i32) -> hbb_common::ResultType<()> {
    let db = std::env::var("NX_DB_URL").unwrap_or_else(|_| "sqlite://./nexdesk.sqlite3".to_owned());
    let store = Store::open(&db).await?;
    log::info!("nexdesk API database: {}", db);

    let setup_code = if store.admin_count().await? == 0 {
        let code = util::new_code();
        announce_setup_code(&code);
        Some(util::sha256(&util::normalize_code(&code)))
    } else {
        None
    };

    let app = Arc::new(App {
        store,
        pm,
        key,
        setup_code: Mutex::new(setup_code),
        ip_limiter: Limiter::new(10, Duration::from_secs(600), Duration::from_secs(900)),
        user_limiter: Limiter::new(5, Duration::from_secs(600), Duration::from_secs(900)),
        code_limiter: Limiter::new(200, Duration::from_secs(600), Duration::from_secs(900)),
    });

    assist::install(app.clone());

    {
        let app = app.clone();
        tokio::spawn(async move {
            let mut tick = tokio::time::interval(Duration::from_secs(3600));
            loop {
                tick.tick().await;
                if let Err(err) = app.store.purge_expired().await {
                    log::warn!("nexdesk API cleanup failed: {}", err);
                }
            }
        });
    }

    {
        // Record "last online" for devices while hbbs sees them.
        let app = app.clone();
        tokio::spawn(async move {
            let mut tick = tokio::time::interval(Duration::from_secs(20));
            loop {
                tick.tick().await;
                let ids = match app.store.device_ids().await {
                    Ok(ids) => ids,
                    Err(err) => {
                        log::warn!("nexdesk API presence update failed: {}", err);
                        continue;
                    }
                };
                let mut online = Vec::new();
                for id in ids {
                    if routes::is_registered(&app, &id).await {
                        online.push(id);
                    }
                }
                if let Err(err) = app.store.mark_registered(&online).await {
                    log::warn!("nexdesk API presence update failed: {}", err);
                }
            }
        });
    }

    let addr: SocketAddr = match std::env::var("API_ADDR") {
        Ok(a) if !a.is_empty() => a.parse()?,
        _ => SocketAddr::from(([0, 0, 0, 0], (rendezvous_port - 2) as u16)),
    };
    log::info!("nexdesk API listening on http://{}", addr);
    axum::Server::try_bind(&addr)?
        .serve(routes::router(app).into_make_service_with_connect_info::<SocketAddr>())
        .await?;
    Ok(())
}

fn announce_setup_code(code: &str) {
    let line = "=".repeat(60);
    log::warn!("{}", line);
    log::warn!("This nexdesk server has no administrator yet.");
    log::warn!("In the nexdesk app, add this server and enter the setup code:");
    log::warn!("");
    log::warn!("    {}", code);
    log::warn!("");
    log::warn!("The code works once. A new one is printed on every restart");
    log::warn!("until an administrator exists.");
    log::warn!("{}", line);
}

/// The caller's real IP (see `util::client_ip`).
pub struct ClientIp(pub IpAddr);

#[async_trait]
impl<B: Send> FromRequest<B> for ClientIp {
    type Rejection = ApiError;
    async fn from_request(req: &mut RequestParts<B>) -> Result<Self, Self::Rejection> {
        let peer = req
            .extensions()
            .get::<ConnectInfo<SocketAddr>>()
            .map(|c| c.0)
            .unwrap_or_else(|| SocketAddr::from(([127, 0, 0, 1], 0)));
        Ok(Self(util::client_ip(peer, req.headers())))
    }
}

/// A signed-in user, from `Authorization: Bearer <token>`.
pub struct Auth {
    pub user: User,
    pub token_hash: Vec<u8>,
}

#[async_trait]
impl<B: Send> FromRequest<B> for Auth {
    type Rejection = ApiError;
    async fn from_request(req: &mut RequestParts<B>) -> Result<Self, Self::Rejection> {
        let Extension(app) = Extension::<AppRef>::from_request(req)
            .await
            .map_err(|_| ApiError::unauthorized())?;
        let token = req
            .headers()
            .get(AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .and_then(|v| {
                v.strip_prefix("Bearer ")
                    .or_else(|| v.strip_prefix("bearer "))
            })
            .map(str::trim)
            .filter(|t| !t.is_empty())
            .ok_or_else(ApiError::unauthorized)?;
        let token_hash = util::sha256(token);
        let user = app
            .store
            .session_user(&token_hash)
            .await?
            .ok_or_else(ApiError::unauthorized)?;
        Ok(Self { user, token_hash })
    }
}

/// A signed-in administrator.
pub struct Admin(pub Auth);

#[async_trait]
impl<B: Send> FromRequest<B> for Admin {
    type Rejection = ApiError;
    async fn from_request(req: &mut RequestParts<B>) -> Result<Self, Self::Rejection> {
        let auth = Auth::from_request(req).await?;
        if !auth.user.is_admin {
            return Err(ApiError::forbidden());
        }
        Ok(Self(auth))
    }
}
