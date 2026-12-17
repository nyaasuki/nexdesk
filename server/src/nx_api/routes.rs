//! HTTP routes of the nexdesk API.

use super::{
    store::{Device, DeviceRow, SysInfo, User},
    util::{self, now, ApiError, ApiResult},
    Admin, AppRef, Auth, ClientIp,
};
use axum::{
    extract::{ContentLengthLimit, Path},
    http::StatusCode,
    routing::{delete, get, patch, post, put},
    Extension, Json, Router,
};
use hbb_common::{log, tokio};
use serde_derive::Deserialize;
use serde_json::{json, Value};

/// Bodies are small JSON documents; the keychain is the largest.
const MAX_BODY: u64 = 64 * 1024;
const MAX_KEYCHAIN_BODY: u64 = 512 * 1024;
type Body<T> = ContentLengthLimit<Json<T>, MAX_BODY>;

/// hbbs forgets a device this long after its last registration (REG_TIMEOUT).
const REG_TIMEOUT_MS: u128 = 30_000;
/// A heartbeat newer than this means the app on the device is running.
const HEARTBEAT_FRESH: i64 = 60;

const BCRYPT_COST: u32 = 10;

pub fn router(app: AppRef) -> Router {
    Router::new()
        // RustDesk-compatible
        .route("/api/login", post(login))
        .route("/api/login-options", get(login_options))
        .route("/api/logout", post(logout))
        .route("/api/currentUser", post(current_user))
        .route("/api/heartbeat", post(heartbeat))
        .route("/api/sysinfo", post(sysinfo))
        .route("/api/sysinfo_ver", post(sysinfo_ver))
        // nexdesk
        .route("/api/nx/info", get(info))
        .route("/api/nx/setup", post(setup))
        .route("/api/nx/register", post(register))
        .route("/api/nx/me", get(me).put(update_me))
        .route("/api/nx/password", post(change_password))
        .route("/api/nx/devices", get(my_devices))
        .route(
            "/api/nx/devices/:id",
            patch(rename_device)
                .put(rename_device)
                .delete(remove_device),
        )
        .route("/api/nx/devices/:id/key", put(set_device_key))
        .route("/api/nx/keychain", get(get_keychain).put(put_keychain))
        .route(
            "/api/nx/admin/users",
            get(admin_users).post(admin_create_user),
        )
        .route(
            "/api/nx/admin/users/:id",
            patch(admin_update_user)
                .put(admin_update_user)
                .delete(admin_delete_user),
        )
        .route(
            "/api/nx/admin/invites",
            get(admin_invites).post(admin_create_invite),
        )
        .route("/api/nx/admin/invites/:id", delete(admin_delete_invite))
        .route("/api/nx/admin/devices", get(admin_devices))
        .route("/api/nx/admin/devices/:id/access", put(admin_set_access))
        .route("/api/nx/admin/login-log", get(admin_login_log))
        .route("/api/nx/admin/guests", get(admin_guests))
        .route("/api/nx/admin/guests/:id", delete(admin_end_guest))
        .route("/api/nx/admin/server", get(admin_server))
        .route(
            "/api/nx/assist",
            get(super::assist::list).post(super::assist::create),
        )
        .route("/api/nx/assist/:id", delete(super::assist::revoke))
        .route("/api/nx/guest/redeem", post(super::assist::redeem))
        .route("/api/nx/guest/peek", post(super::assist::peek))
        .route("/api/nx/guest/end", post(super::assist::end))
        .route("/a/:code", get(super::assist::page))
        .route("/a/:code/download/:os", get(super::download::download))
        .layer(Extension(app))
}

// ---------------------------------------------------------------- helpers

fn user_json(u: &User) -> Value {
    // Field names follow RustDesk's UserPayload.
    json!({
        "id": u.id,
        "name": u.username,
        "display_name": u.display_name,
        "avatar": "",
        "email": "",
        "note": "",
        "status": if u.disabled { 0 } else { 1 },
        "is_admin": u.is_admin,
    })
}

fn check_username(name: &str) -> ApiResult<String> {
    let name = name.trim();
    let n = name.chars().count();
    if !(2..=32).contains(&n)
        || !name
            .chars()
            // ASCII only: look-alike letters from other scripts would let
            // someone pass for another user (the username is what the
            // assist prompt shows to tell people apart).
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-' || c == '.')
    {
        return Err(ApiError::bad(
            "Username must be 2-32 English letters, digits, '_', '-' or '.'",
        ));
    }
    Ok(name.to_owned())
}

fn check_display_name(name: &str) -> ApiResult<String> {
    let name = name.trim();
    if name.chars().count() > 32 || name.chars().any(|c| c.is_control()) {
        return Err(ApiError::bad("Display name is too long"));
    }
    Ok(name.to_owned())
}

fn check_password(pw: &str) -> ApiResult<()> {
    let n = pw.chars().count();
    if n < 8 {
        return Err(ApiError::bad("Password must be at least 8 characters"));
    }
    if pw.len() > 72 {
        // bcrypt only looks at the first 72 bytes.
        return Err(ApiError::bad("Password is too long"));
    }
    Ok(())
}

async fn hash_password(pw: String) -> ApiResult<String> {
    tokio::task::spawn_blocking(move || bcrypt::hash(pw, BCRYPT_COST))
        .await
        .ok()
        .and_then(|r| r.ok())
        .ok_or_else(|| ApiError(StatusCode::INTERNAL_SERVER_ERROR, "Hash failed".into()))
}

async fn verify_password(pw: String, hash: Option<String>) -> bool {
    // Unknown users are checked against a fixed hash so that the response
    // time doesn't tell which usernames exist.
    static DUMMY: once_cell::sync::Lazy<String> = once_cell::sync::Lazy::new(|| {
        bcrypt::hash("nexdesk-dummy", BCRYPT_COST).unwrap_or_default()
    });
    let known = hash.is_some();
    let hash = hash.unwrap_or_else(|| DUMMY.clone());
    let ok = tokio::task::spawn_blocking(move || bcrypt::verify(pw, &hash).unwrap_or(false))
        .await
        .unwrap_or(false);
    ok && known
}

/// Both limiters for one attempt; `Err` while either is locked out.
fn check_limits(app: &AppRef, ip: &str, username: &str) -> ApiResult<()> {
    app.ip_limiter.check(ip).map_err(ApiError::too_many)?;
    if !username.is_empty() {
        app.user_limiter
            .check(&username.to_lowercase())
            .map_err(ApiError::too_many)?;
    }
    Ok(())
}

/// For endpoints that take a setup or invite code.
fn check_code_limits(app: &AppRef, ip: &str) -> ApiResult<()> {
    check_limits(app, ip, "")?;
    app.code_limiter.check("*").map_err(ApiError::too_many)
}

fn record_code_failure(app: &AppRef, ip: &str) {
    app.ip_limiter.fail(ip);
    app.code_limiter.fail("*");
}

fn record_failure(app: &AppRef, ip: &str, username: &str) {
    app.ip_limiter.fail(ip);
    if !username.is_empty() {
        app.user_limiter.fail(&username.to_lowercase());
    }
}

/// The device's uuid, if `id` is registered with this hbbs under that uuid.
/// This is what stops one device from reporting for, or claiming, another.
async fn verified_uuid(app: &AppRef, id: &str, uuid_b64: &str) -> Option<Vec<u8>> {
    if id.is_empty() || id.len() > 100 {
        return None;
    }
    let uuid = base64::decode(uuid_b64.trim())
        .ok()
        .filter(|u| !u.is_empty())?;
    let peer = app.pm.get(id).await?;
    let registered = peer.read().await.uuid.clone();
    (registered.as_ref() == uuid.as_slice()).then(|| uuid)
}

async fn issue_session(app: &AppRef, user: &User, device_id: &str, ip: &str) -> ApiResult<String> {
    let token = util::new_token();
    app.store
        .create_session(&util::sha256(&token), user.id, device_id, ip)
        .await?;
    Ok(token)
}

/// Owns the device the request came from, when it proves who it is. If the
/// device hasn't registered with hbbs yet, the claim waits (15 min) for its
/// first heartbeat with the same uuid.
async fn claim_calling_device(app: &AppRef, user_id: i64, id: &str, uuid_b64: &str) {
    let res = if let Some(uuid) = verified_uuid(app, id, uuid_b64).await {
        app.store.claim_device(id, &uuid, user_id).await
    } else {
        match base64::decode(uuid_b64.trim()) {
            Ok(uuid) if !uuid.is_empty() && !id.is_empty() && id.len() <= 100 => {
                app.store.add_pending_claim(id, &uuid, user_id).await
            }
            _ => Ok(()),
        }
    };
    if let Err(err) = res {
        log::warn!("claim device {} failed: {:?}", id, err);
    }
}

/// Whether hbbs heard from the device within its registration timeout.
pub(super) async fn is_registered(app: &AppRef, id: &str) -> bool {
    match app.pm.get_in_memory(id).await {
        Some(p) => p.read().await.last_reg_time.elapsed().as_millis() < REG_TIMEOUT_MS,
        None => false,
    }
}

/// online / busy / abnormal / offline, and when it was last seen (unix s).
async fn presence(app: &AppRef, d: &Device) -> (&'static str, i64) {
    let t = now();
    let registered = is_registered(app, &d.id).await;
    let heartbeat_fresh = t - d.last_heartbeat < HEARTBEAT_FRESH;
    let status = if registered && heartbeat_fresh && d.conns > 0 {
        "busy"
    } else if registered {
        "online"
    } else if heartbeat_fresh {
        // The app is running but hbbs can't reach it: nobody can connect.
        "abnormal"
    } else {
        "offline"
    };
    let last_online = if registered {
        t
    } else {
        d.last_registered.max(d.last_heartbeat)
    };
    (status, last_online)
}

fn platform_of(os: &str) -> &'static str {
    let lower = os.to_lowercase();
    let first = lower.split(" / ").next().unwrap_or_default();
    match first {
        "windows" => "windows",
        "macos" => "macos",
        "android" => "android",
        "linux" => "linux",
        _ if lower.contains("linux") => "linux",
        _ => "",
    }
}

async fn device_json(app: &AppRef, row: &DeviceRow, viewer: i64) -> Value {
    let d = &row.device;
    let (status, last_online) = presence(app, d).await;
    // RustDesk reports "windows / Windows 11 Pro"; keep the readable half.
    let os_name = d.os.split(" / ").nth(1).unwrap_or(&d.os).trim();
    let name = if !d.alias.is_empty() {
        &d.alias
    } else if !d.hostname.is_empty() {
        &d.hostname
    } else {
        &d.id
    };
    json!({
        "id": d.id,
        "name": name,
        "alias": d.alias,
        "hostname": d.hostname,
        "platform": platform_of(&d.os),
        "os": os_name,
        "os_user": d.os_user,
        "cpu": d.cpu,
        "memory": d.memory,
        "version": d.version,
        "owner": row.owner_name,
        "own": d.owner_id == Some(viewer),
        // The owner's computers sign in to their own devices with this,
        // no password or click. Nobody else ever gets it.
        "key": if d.owner_id == Some(viewer) { d.access_key.as_str() } else { "" },
        "status": status,
        "last_online": last_online,
    })
}

// ---------------------------------------------------------------- public

async fn info(Extension(app): Extension<AppRef>) -> Json<Value> {
    Json(json!({
        "product": "nexdesk",
        "version": env!("CARGO_PKG_VERSION"),
        "key": app.key,
        "needs_setup": app.setup_code.lock().unwrap().is_some(),
        "registration": "invite",
    }))
}

#[derive(Deserialize)]
struct SetupReq {
    code: String,
    username: String,
    password: String,
    #[serde(default)]
    display_name: String,
    #[serde(default)]
    id: String,
    #[serde(default)]
    uuid: String,
}

/// First run: the setup code printed in the server log makes the caller the
/// first administrator.
async fn setup(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    ContentLengthLimit(Json(req)): Body<SetupReq>,
) -> ApiResult<Json<Value>> {
    let ip = ip.to_string();
    check_code_limits(&app, &ip)?;
    let username = check_username(&req.username)?;
    let display_name = check_display_name(&req.display_name)?;
    check_password(&req.password)?;
    let hash = hash_password(req.password).await?;
    let given = util::sha256(&util::normalize_code(&req.code));
    {
        // Take the code under the lock so that two racing requests can't
        // both use it.
        let mut code = app.setup_code.lock().unwrap();
        match code.as_ref() {
            None => return Err(ApiError::conflict("This server is already set up")),
            Some(c) if *c != given => {
                drop(code);
                record_code_failure(&app, &ip);
                return Err(ApiError::bad("Wrong setup code"));
            }
            Some(_) => {
                code.take();
            }
        }
    }
    let user_id = match app
        .store
        .create_user(&username, &display_name, &hash, true)
        .await
    {
        Ok(id) => id,
        Err(err) => {
            // Put the code back so setup can be retried.
            *app.setup_code.lock().unwrap() = Some(given);
            return Err(err.into());
        }
    };
    let user = app
        .store
        .user_by_id(user_id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    log::info!(
        "nexdesk API: administrator '{}' created from {}",
        username,
        ip
    );
    app.ip_limiter.reset(&ip);
    claim_calling_device(&app, user.id, &req.id, &req.uuid).await;
    let token = issue_session(&app, &user, &req.id, &ip).await?;
    app.store
        .log_login(Some(user.id), &user.username, &ip, &req.id, true, "setup")
        .await?;
    Ok(Json(json!({
        "access_token": token,
        "type": "access_token",
        "user": user_json(&user),
    })))
}

#[derive(Deserialize)]
struct RegisterReq {
    invite: String,
    username: String,
    password: String,
    #[serde(default)]
    display_name: String,
    #[serde(default)]
    id: String,
    #[serde(default)]
    uuid: String,
}

/// Creates an account with a one-time registration invite from an admin.
/// There is no other way to sign up.
async fn register(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    ContentLengthLimit(Json(req)): Body<RegisterReq>,
) -> ApiResult<Json<Value>> {
    let ip = ip.to_string();
    check_code_limits(&app, &ip)?;
    let username = check_username(&req.username)?;
    let display_name = check_display_name(&req.display_name)?;
    check_password(&req.password)?;
    if app.store.user_by_name(&username).await?.is_some() {
        return Err(ApiError::conflict("Username is taken"));
    }
    let hash = hash_password(req.password).await?;
    let code_hash = util::sha256(&util::normalize_code(&req.invite));
    let user_id = match app
        .store
        .redeem_invite(&code_hash, &username, &display_name, &hash)
        .await
    {
        Ok(Some(id)) => id,
        Ok(None) => {
            record_code_failure(&app, &ip);
            return Err(ApiError::bad("Invite is invalid, used or expired"));
        }
        // Lost a race for the same username.
        Err(sqlx::Error::Database(e)) if e.message().contains("UNIQUE") => {
            return Err(ApiError::conflict("Username is taken"))
        }
        Err(err) => return Err(err.into()),
    };
    let user = app
        .store
        .user_by_id(user_id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    claim_calling_device(&app, user.id, &req.id, &req.uuid).await;
    let token = issue_session(&app, &user, &req.id, &ip).await?;
    app.store
        .log_login(
            Some(user.id),
            &user.username,
            &ip,
            &req.id,
            true,
            "register",
        )
        .await?;
    Ok(Json(json!({
        "access_token": token,
        "type": "access_token",
        "user": user_json(&user),
    })))
}

#[derive(Deserialize)]
struct LoginReq {
    #[serde(default)]
    username: String,
    #[serde(default)]
    password: String,
    #[serde(default)]
    id: String,
    #[serde(default)]
    uuid: String,
    #[serde(default, rename = "type")]
    kind: String,
}

async fn login(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    ContentLengthLimit(Json(req)): Body<LoginReq>,
) -> ApiResult<Json<Value>> {
    if !req.kind.is_empty() && req.kind != "account" {
        return Err(ApiError::bad(
            "Only username and password sign-in is supported",
        ));
    }
    let ip = ip.to_string();
    let username = req.username.trim().to_owned();
    check_limits(&app, &ip, &username)?;
    let user = app.store.user_by_name(&username).await?;
    let ok = verify_password(req.password, user.as_ref().map(|u| u.password_hash.clone())).await;
    let device_id = req.id.chars().take(100).collect::<String>();
    let known_id = user.as_ref().map(|u| u.id);
    let Some(user) = user.filter(|_| ok) else {
        record_failure(&app, &ip, &username);
        app.store
            .log_login(
                known_id,
                &username.chars().take(64).collect::<String>(),
                &ip,
                &device_id,
                false,
                "wrong password",
            )
            .await?;
        return Err(ApiError(
            StatusCode::UNAUTHORIZED,
            "Wrong username or password".into(),
        ));
    };
    if user.disabled {
        app.store
            .log_login(
                Some(user.id),
                &user.username,
                &ip,
                &device_id,
                false,
                "disabled",
            )
            .await?;
        return Err(ApiError(
            StatusCode::FORBIDDEN,
            "This account is disabled".into(),
        ));
    }
    app.user_limiter.reset(&username.to_lowercase());
    claim_calling_device(&app, user.id, &req.id, &req.uuid).await;
    let token = issue_session(&app, &user, &device_id, &ip).await?;
    app.store
        .log_login(Some(user.id), &user.username, &ip, &device_id, true, "")
        .await?;
    Ok(Json(json!({
        "access_token": token,
        "type": "access_token",
        "user": user_json(&user),
    })))
}

async fn login_options() -> Json<Value> {
    // No third-party sign-in (OIDC) providers.
    Json(json!([]))
}

async fn logout(Extension(app): Extension<AppRef>, auth: Auth) -> ApiResult<Json<Value>> {
    app.store.delete_session(&auth.token_hash).await?;
    Ok(Json(json!({})))
}

async fn current_user(auth: Auth) -> Json<Value> {
    Json(user_json(&auth.user))
}

#[derive(Deserialize)]
struct HeartbeatReq {
    #[serde(default)]
    id: String,
    #[serde(default)]
    uuid: String,
    #[serde(default)]
    conns: Vec<i64>,
}

/// Sent by every running client every 15 s (every 3 s while someone is
/// connected to it). Only devices registered with this hbbs are recorded.
async fn heartbeat(
    Extension(app): Extension<AppRef>,
    ContentLengthLimit(Json(req)): Body<HeartbeatReq>,
) -> ApiResult<Json<Value>> {
    let Some(uuid) = verified_uuid(&app, &req.id, &req.uuid).await else {
        return Ok(Json(json!({})));
    };
    if app.store.has_pending_claim(&req.id).await? {
        app.store.take_pending_claim(&req.id, &uuid).await?;
    }
    let known = app.store.device(&req.id).await?;
    app.store
        .heartbeat(&req.id, &uuid, req.conns.len() as i64)
        .await?;
    // Ask for sysinfo when we have none, e.g. after the server was reset.
    let needs_sysinfo = known.map_or(true, |d| d.hostname.is_empty() && d.os.is_empty());
    Ok(Json(if needs_sysinfo {
        json!({ "sysinfo": true })
    } else {
        json!({})
    }))
}

/// The device describes itself (host name, OS, user, CPU, memory). The
/// RustDesk client posts this as JSON and expects a plain-text answer.
async fn sysinfo(
    Extension(app): Extension<AppRef>,
    ContentLengthLimit(Json(v)): Body<Value>,
) -> ApiResult<String> {
    let s = |k: &str| {
        v.get(k)
            .and_then(Value::as_str)
            .unwrap_or_default()
            .chars()
            .take(200)
            .collect::<String>()
    };
    let id = s("id");
    let Some(uuid) = verified_uuid(&app, &id, &s("uuid")).await else {
        return Ok("ID_NOT_FOUND".to_owned());
    };
    let info = SysInfo {
        hostname: s("hostname"),
        os: s("os"),
        os_user: s("username"),
        cpu: s("cpu"),
        memory: s("memory"),
        version: s("version"),
    };
    app.store.upsert_sysinfo(&id, &uuid, &info).await?;
    Ok("SYSINFO_UPDATED".to_owned())
}

async fn sysinfo_ver() -> String {
    // No versioning: the client simply uploads when something changed.
    String::new()
}

// ---------------------------------------------------------------- signed in

async fn me(auth: Auth) -> Json<Value> {
    Json(user_json(&auth.user))
}

#[derive(Deserialize)]
struct DeviceKeyReq {
    key: String,
}

/// A device signed in to my account sets its own key (src/nexdesk.rs).
async fn set_device_key(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    Path(id): Path<String>,
    ContentLengthLimit(Json(req)): Body<DeviceKeyReq>,
) -> ApiResult<Json<Value>> {
    let ok = (32..=128).contains(&req.key.len())
        && req
            .key
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_');
    if !ok {
        return Err(ApiError::bad("Bad device key"));
    }
    if !app.store.set_device_key(&id, auth.user.id, &req.key).await? {
        return Err(ApiError::not_found());
    }
    Ok(Json(json!({})))
}

#[derive(Deserialize)]
struct UpdateMeReq {
    display_name: String,
}

/// Change my own nickname (display name).
async fn update_me(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    ContentLengthLimit(Json(req)): Body<UpdateMeReq>,
) -> ApiResult<Json<Value>> {
    let display_name = check_display_name(&req.display_name)?;
    app.store
        .update_user(auth.user.id, Some(&display_name), None, None)
        .await?;
    let user = app
        .store
        .user_by_id(auth.user.id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(user_json(&user)))
}

#[derive(Deserialize)]
struct PasswordReq {
    old_password: String,
    new_password: String,
}

async fn change_password(
    Extension(app): Extension<AppRef>,
    ClientIp(ip): ClientIp,
    auth: Auth,
    ContentLengthLimit(Json(req)): Body<PasswordReq>,
) -> ApiResult<Json<Value>> {
    let ip = ip.to_string();
    check_limits(&app, &ip, &auth.user.username)?;
    check_password(&req.new_password)?;
    if !verify_password(req.old_password, Some(auth.user.password_hash.clone())).await {
        record_failure(&app, &ip, &auth.user.username);
        return Err(ApiError::bad("Current password is wrong"));
    }
    let hash = hash_password(req.new_password).await?;
    app.store.set_password(auth.user.id, &hash).await?;
    // Every other signed-in device has to sign in again.
    app.store
        .delete_user_sessions(auth.user.id, Some(&auth.token_hash))
        .await?;
    Ok(Json(json!({})))
}

async fn my_devices(Extension(app): Extension<AppRef>, auth: Auth) -> ApiResult<Json<Value>> {
    let rows = app.store.devices_for(auth.user.id).await?;
    let mut out = Vec::with_capacity(rows.len());
    for r in &rows {
        out.push(device_json(&app, r, auth.user.id).await);
    }
    let guests = super::assist::guests_json(&app, auth.user.id).await?;
    Ok(Json(json!({ "devices": out, "guests": guests, "server_time": now() })))
}

#[derive(Deserialize)]
struct RenameReq {
    alias: String,
}

async fn rename_device(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    Path(id): Path<String>,
    ContentLengthLimit(Json(req)): Body<RenameReq>,
) -> ApiResult<Json<Value>> {
    let d = app
        .store
        .device(&id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if d.owner_id != Some(auth.user.id) && !auth.user.is_admin {
        return Err(ApiError::not_found());
    }
    let alias = req.alias.trim();
    if alias.chars().count() > 64 || alias.chars().any(|c| c.is_control()) {
        return Err(ApiError::bad("Name is too long"));
    }
    app.store.set_alias(&id, alias).await?;
    Ok(Json(json!({})))
}

/// Takes a device off the owner's list (it comes back if the owner signs in
/// on it again).
async fn remove_device(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    let d = app
        .store
        .device(&id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if d.owner_id != Some(auth.user.id) && !auth.user.is_admin {
        return Err(ApiError::not_found());
    }
    app.store.release_device(&id).await?;
    Ok(Json(json!({})))
}

async fn get_keychain(Extension(app): Extension<AppRef>, auth: Auth) -> ApiResult<Json<Value>> {
    Ok(Json(match app.store.keychain(auth.user.id).await? {
        Some((version, blob, updated_at)) => json!({
            "version": version,
            "blob": base64::encode(blob),
            "updated_at": updated_at,
        }),
        None => json!({ "version": 0, "blob": null, "updated_at": 0 }),
    }))
}

#[derive(Deserialize)]
struct KeychainReq {
    /// The version the client last read (0 if none).
    version: i64,
    /// Encrypted on the device; the server never sees the contents.
    blob: String,
}

async fn put_keychain(
    Extension(app): Extension<AppRef>,
    auth: Auth,
    ContentLengthLimit(Json(req)): ContentLengthLimit<Json<KeychainReq>, MAX_KEYCHAIN_BODY>,
) -> ApiResult<Json<Value>> {
    let blob = base64::decode(&req.blob).map_err(|_| ApiError::bad("blob must be base64"))?;
    match app
        .store
        .put_keychain(auth.user.id, req.version, &blob)
        .await?
    {
        Some(version) => Ok(Json(json!({ "version": version }))),
        None => Err(ApiError::conflict(
            "Keychain changed on another device; read it again and retry",
        )),
    }
}

// ---------------------------------------------------------------- admin

async fn admin_users(Extension(app): Extension<AppRef>, _a: Admin) -> ApiResult<Json<Value>> {
    let users: Vec<Value> = app
        .store
        .users()
        .await?
        .iter()
        .map(|u| {
            let mut v = user_json(u);
            v["created_at"] = json!(u.created_at);
            v
        })
        .collect();
    Ok(Json(json!({ "users": users })))
}

#[derive(Deserialize)]
struct CreateUserReq {
    username: String,
    password: String,
    #[serde(default)]
    display_name: String,
    #[serde(default)]
    is_admin: bool,
}

async fn admin_create_user(
    Extension(app): Extension<AppRef>,
    _a: Admin,
    ContentLengthLimit(Json(req)): Body<CreateUserReq>,
) -> ApiResult<Json<Value>> {
    let username = check_username(&req.username)?;
    let display_name = check_display_name(&req.display_name)?;
    check_password(&req.password)?;
    if app.store.user_by_name(&username).await?.is_some() {
        return Err(ApiError::conflict("Username is taken"));
    }
    let hash = hash_password(req.password).await?;
    let id = app
        .store
        .create_user(&username, &display_name, &hash, req.is_admin)
        .await?;
    let user = app
        .store
        .user_by_id(id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(user_json(&user)))
}

#[derive(Deserialize)]
struct UpdateUserReq {
    display_name: Option<String>,
    is_admin: Option<bool>,
    disabled: Option<bool>,
    password: Option<String>,
}

async fn admin_update_user(
    Extension(app): Extension<AppRef>,
    Admin(me): Admin,
    Path(id): Path<i64>,
    ContentLengthLimit(Json(req)): Body<UpdateUserReq>,
) -> ApiResult<Json<Value>> {
    let user = app
        .store
        .user_by_id(id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let loses_admin = user.is_admin
        && !user.disabled
        && (req.is_admin == Some(false) || req.disabled == Some(true));
    if loses_admin && app.store.admin_count().await? <= 1 {
        return Err(ApiError::conflict(
            "The last administrator can't be removed",
        ));
    }
    let display_name = req
        .display_name
        .as_deref()
        .map(check_display_name)
        .transpose()?;
    if let Some(pw) = &req.password {
        check_password(pw)?;
    }
    app.store
        .update_user(id, display_name.as_deref(), req.is_admin, req.disabled)
        .await?;
    let new_password = req.password.is_some();
    if let Some(pw) = req.password {
        let hash = hash_password(pw).await?;
        app.store.set_password(id, &hash).await?;
    }
    // A new password or a disabled account signs the user out everywhere
    // (but never the admin's own current session).
    if req.disabled == Some(true) || new_password {
        let keep = (id == me.user.id).then(|| me.token_hash.as_slice());
        app.store.delete_user_sessions(id, keep).await?;
    }
    let user = app
        .store
        .user_by_id(id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(user_json(&user)))
}

async fn admin_delete_user(
    Extension(app): Extension<AppRef>,
    Admin(me): Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<Value>> {
    let user = app
        .store
        .user_by_id(id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if user.id == me.user.id {
        return Err(ApiError::conflict("You can't delete your own account"));
    }
    if user.is_admin && !user.disabled && app.store.admin_count().await? <= 1 {
        return Err(ApiError::conflict(
            "The last administrator can't be removed",
        ));
    }
    app.store.delete_user(id).await?;
    Ok(Json(json!({})))
}

async fn admin_invites(Extension(app): Extension<AppRef>, _a: Admin) -> ApiResult<Json<Value>> {
    let t = now();
    let invites: Vec<Value> = app
        .store
        .invites()
        .await?
        .iter()
        .map(|i| {
            let state = if i.used_by.is_some() {
                "used"
            } else if i.expires_at <= t {
                "expired"
            } else {
                "active"
            };
            json!({
                "id": i.id,
                "note": i.note,
                "created_by": i.created_by,
                "created_at": i.created_at,
                "expires_at": i.expires_at,
                "used_by": i.used_by,
                "used_at": i.used_at,
                "state": state,
            })
        })
        .collect();
    Ok(Json(json!({ "invites": invites })))
}

#[derive(Deserialize)]
struct InviteReq {
    #[serde(default)]
    note: String,
}

/// The code is shown once, here; only its hash is stored.
async fn admin_create_invite(
    Extension(app): Extension<AppRef>,
    Admin(me): Admin,
    ContentLengthLimit(Json(req)): Body<InviteReq>,
) -> ApiResult<Json<Value>> {
    let note = req.note.trim().chars().take(100).collect::<String>();
    let code = util::new_code();
    let id = app
        .store
        .create_invite(
            &util::sha256(&util::normalize_code(&code)),
            &note,
            me.user.id,
        )
        .await?;
    Ok(Json(json!({
        "id": id,
        "code": code,
        "note": note,
        "expires_at": now() + super::store::INVITE_TTL,
    })))
}

async fn admin_delete_invite(
    Extension(app): Extension<AppRef>,
    _a: Admin,
    Path(id): Path<i64>,
) -> ApiResult<Json<Value>> {
    if !app.store.delete_invite(id).await? {
        return Err(ApiError::not_found());
    }
    Ok(Json(json!({})))
}

async fn admin_devices(
    Extension(app): Extension<AppRef>,
    Admin(me): Admin,
) -> ApiResult<Json<Value>> {
    let rows = app.store.all_devices().await?;
    let mut out = Vec::with_capacity(rows.len());
    for r in &rows {
        let mut v = device_json(&app, r, me.user.id).await;
        v["access"] = json!(app.store.device_access(&r.device.id).await?);
        out.push(v);
    }
    Ok(Json(json!({ "devices": out, "server_time": now() })))
}

#[derive(Deserialize)]
struct AccessReq {
    user_ids: Vec<i64>,
}

/// Who besides the owner may see a device.
async fn admin_set_access(
    Extension(app): Extension<AppRef>,
    _a: Admin,
    Path(id): Path<String>,
    ContentLengthLimit(Json(req)): Body<AccessReq>,
) -> ApiResult<Json<Value>> {
    app.store
        .device(&id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    for uid in &req.user_ids {
        app.store
            .user_by_id(*uid)
            .await?
            .ok_or_else(|| ApiError::bad("Unknown user"))?;
    }
    app.store.set_device_access(&id, &req.user_ids).await?;
    Ok(Json(json!({})))
}

async fn admin_guests(Extension(app): Extension<AppRef>, _a: Admin) -> ApiResult<Json<Value>> {
    let mut out = Vec::new();
    for g in app.store.all_guests().await? {
        let online = is_registered(&app, &g.device_id).await;
        out.push(json!({
            "id": g.device_id,
            "kind": g.kind,
            "note": g.note,
            "hostname": g.hostname,
            "platform": g.platform,
            "since": g.created_at,
            "expires_at": g.expires_at,
            "owner": g.owner,
            "owner_name": g.owner_name,
            "status": if online { "online" } else { "offline" },
        }));
    }
    Ok(Json(json!({ "guests": out, "server_time": now() })))
}

async fn admin_end_guest(
    Extension(app): Extension<AppRef>,
    _a: Admin,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    if app.store.admin_end_guest(&id).await? {
        Ok(StatusCode::NO_CONTENT)
    } else {
        Err(ApiError::not_found())
    }
}

/// Read-only: these come from the server's environment.
async fn admin_server(
    Extension(app): Extension<AppRef>,
    _a: Admin,
    base: super::assist::PublicBase,
) -> ApiResult<Json<Value>> {
    let (users, devices) = app.store.counts().await?;
    Ok(Json(json!({
        "version": env!("CARGO_PKG_VERSION"),
        "url": base.url,
        "host": base.host,
        "key": app.key,
        "registration": "invite",
        "allow_anonymous": super::assist::allow_anonymous(),
        "always_relay": crate::always_use_relay(),
        "release_repo": super::download::release_repo(),
        "users": users,
        "devices": devices,
    })))
}

async fn admin_login_log(Extension(app): Extension<AppRef>, _a: Admin) -> ApiResult<Json<Value>> {
    let entries: Vec<Value> = app
        .store
        .login_log(200)
        .await?
        .iter()
        .map(|l| {
            json!({
                "id": l.id,
                "user_id": l.user_id,
                "username": l.username,
                "ip": l.ip,
                "device_id": l.device_id,
                "ok": l.ok,
                "reason": l.reason,
                "at": l.at,
            })
        })
        .collect();
    Ok(Json(json!({ "entries": entries })))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn platforms() {
        assert_eq!(platform_of("windows / Windows 11 Pro"), "windows");
        assert_eq!(platform_of("macOS / macOS 15.1"), "macos");
        assert_eq!(platform_of("Debian GNU/Linux 12"), "linux");
        assert_eq!(platform_of(""), "");
    }

    #[test]
    fn usernames() {
        assert!(check_username("岛风").is_err());
        // Cyrillic "а" looks like Latin "a".
        assert!(check_username("d\u{0430}o").is_err());
        assert!(check_username("dao.feng-1").is_ok());
        assert!(check_username("a").is_err());
        assert!(check_username("has space").is_err());
        assert!(check_password("short").is_err());
        assert!(check_password("long enough").is_ok());
    }
}
