//! SQLite storage for accounts, sessions, devices, invites and keychains.
//!
//! Kept in its own database file (`nexdesk.sqlite3` by default, `NX_DB_URL`
//! to change it) so that the upstream hbbs schema in `db_v2.sqlite3` stays
//! untouched and upstream updates merge cleanly.

use super::util::now;
use sqlx::{
    sqlite::{SqliteConnectOptions, SqliteJournalMode, SqlitePoolOptions},
    Row, SqlitePool,
};
use std::{str::FromStr, time::Duration};

pub type DbResult<T> = Result<T, sqlx::Error>;

/// Sessions last 90 days after the last use.
pub const SESSION_TTL: i64 = 90 * 24 * 3600;
/// Registration invites are single use and expire after 24 hours.
pub const INVITE_TTL: i64 = 24 * 3600;

const SCHEMA: &str = "
create table if not exists nx_user (
    id integer primary key autoincrement,
    username text not null unique collate nocase,
    display_name text not null default '',
    password_hash text not null,
    is_admin integer not null default 0,
    disabled integer not null default 0,
    created_at integer not null
);
create table if not exists nx_session (
    token_hash blob primary key,
    user_id integer not null references nx_user(id) on delete cascade,
    device_id text not null default '',
    ip text not null default '',
    created_at integer not null,
    last_seen integer not null,
    expires_at integer not null
);
create index if not exists nx_session_user on nx_session(user_id);
create table if not exists nx_device (
    id text primary key,
    uuid blob not null,
    owner_id integer references nx_user(id) on delete set null,
    alias text not null default '',
    hostname text not null default '',
    os text not null default '',
    os_user text not null default '',
    cpu text not null default '',
    memory text not null default '',
    version text not null default '',
    conns integer not null default 0,
    last_heartbeat integer not null default 0,
    last_registered integer not null default 0,
    created_at integer not null
);
create index if not exists nx_device_owner on nx_device(owner_id);
create table if not exists nx_device_access (
    device_id text not null references nx_device(id) on delete cascade,
    user_id integer not null references nx_user(id) on delete cascade,
    primary key (device_id, user_id)
);
create table if not exists nx_pending_claim (
    device_id text primary key,
    uuid blob not null,
    user_id integer not null references nx_user(id) on delete cascade,
    created_at integer not null
);
create table if not exists nx_invite (
    id integer primary key autoincrement,
    code_hash blob not null unique,
    note text not null default '',
    created_by integer not null,
    created_at integer not null,
    expires_at integer not null,
    used_by integer,
    used_at integer
);
create table if not exists nx_keychain (
    user_id integer primary key references nx_user(id) on delete cascade,
    version integer not null,
    blob blob not null,
    updated_at integer not null
);
create table if not exists nx_login_log (
    id integer primary key autoincrement,
    user_id integer,
    username text not null,
    ip text not null,
    device_id text not null default '',
    ok integer not null,
    reason text not null default '',
    at integer not null
);
create index if not exists nx_login_log_at on nx_login_log(at);
create table if not exists nx_assist (
    id integer primary key autoincrement,
    kind text not null,
    code_hash blob not null unique,
    code text not null default '',
    owner_id integer not null references nx_user(id) on delete cascade,
    note text not null default '',
    created_at integer not null,
    expires_at integer,
    used_at integer,
    revoked_at integer,
    last_request_at integer not null default 0,
    target_id text not null default ''
);
create index if not exists nx_assist_owner on nx_assist(owner_id);
create table if not exists nx_guest (
    token_hash blob primary key,
    assist_id integer not null references nx_assist(id) on delete cascade,
    owner_id integer not null references nx_user(id) on delete cascade,
    device_id text not null,
    hostname text not null default '',
    platform text not null default '',
    created_at integer not null,
    expires_at integer not null,
    ended_at integer
);
create index if not exists nx_guest_device on nx_guest(device_id);
create index if not exists nx_guest_owner on nx_guest(owner_id);
";

/// A one-time assist link can be opened for 30 minutes.
pub const ASSIST_LINK_TTL: i64 = 30 * 60;
/// How long the helper may connect after a one-time link was used.
pub const ASSIST_GUEST_TTL: i64 = 2 * 3600;
/// How long a help request from a long-term help link stays open.
pub const HELP_REQUEST_TTL: i64 = 30 * 60;
/// A long-term help link can raise a request at most this often.
pub const HELP_REQUEST_INTERVAL: i64 = 60;
/// Ended or expired guests are kept this long, and stay unreachable.
const GUEST_KEEP: i64 = 24 * 3600;

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct User {
    pub id: i64,
    pub username: String,
    pub display_name: String,
    pub password_hash: String,
    pub is_admin: bool,
    pub disabled: bool,
    pub created_at: i64,
}

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct Device {
    pub id: String,
    pub uuid: Vec<u8>,
    pub owner_id: Option<i64>,
    pub alias: String,
    pub hostname: String,
    pub os: String,
    pub os_user: String,
    pub cpu: String,
    pub memory: String,
    pub version: String,
    pub conns: i64,
    pub last_heartbeat: i64,
    pub last_registered: i64,
    pub created_at: i64,
    /// Set by the device itself; lets its owner's other computers sign in
    /// to it without a password or a click. Only ever sent to the owner.
    pub access_key: String,
}

/// A device row plus its owner's name, for listings.
#[derive(Debug, Clone)]
pub struct DeviceRow {
    pub device: Device,
    pub owner_name: String,
}

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct Invite {
    pub id: i64,
    pub note: String,
    pub created_by: i64,
    pub created_at: i64,
    pub expires_at: i64,
    pub used_by: Option<i64>,
    pub used_at: Option<i64>,
}

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct LoginLog {
    pub id: i64,
    pub user_id: Option<i64>,
    pub username: String,
    pub ip: String,
    pub device_id: String,
    pub ok: bool,
    pub reason: String,
    pub at: i64,
}

/// What a device reports about itself (RustDesk `/api/sysinfo`).
#[derive(Debug, Default, Clone)]
pub struct SysInfo {
    pub hostname: String,
    pub os: String,
    pub os_user: String,
    pub cpu: String,
    pub memory: String,
    pub version: String,
}

/// An assist link (`kind` "once"), a long-term help link ("help"), or a
/// link that lets someone control the owner's computer `target_id`
/// ("control").
#[derive(Debug, Clone, sqlx::FromRow)]
pub struct Assist {
    pub id: i64,
    pub kind: String,
    pub code: String,
    pub owner_id: i64,
    pub note: String,
    pub created_at: i64,
    pub expires_at: Option<i64>,
    pub used_at: Option<i64>,
    pub target_id: String,
}

/// A computer that joined through an assist or help link and is waiting for,
/// or in, a session with the link's owner.
#[derive(Debug, Clone, sqlx::FromRow)]
pub struct Guest {
    pub kind: String,
    pub note: String,
    pub device_id: String,
    pub hostname: String,
    pub platform: String,
    pub created_at: i64,
    pub expires_at: i64,
}

/// A live guest with the account that let it in, for the administrator.
#[derive(Debug, Clone, sqlx::FromRow)]
pub struct AdminGuest {
    pub kind: String,
    pub note: String,
    pub device_id: String,
    pub hostname: String,
    pub platform: String,
    pub created_at: i64,
    pub expires_at: i64,
    pub owner: String,
    pub owner_name: String,
}

/// Why redeeming a link failed.
#[derive(Debug, PartialEq)]
pub enum RedeemError {
    /// Unknown, used, expired or revoked: the caller learns nothing more.
    Invalid,
    /// A help link raised a request less than a minute ago.
    TooSoon,
}

pub struct Redeemed {
    pub assist: Assist,
    pub owner: User,
    pub expires_at: i64,
}

#[derive(Clone)]
pub struct Store {
    pool: SqlitePool,
}

const DEVICE_COLS: &str = "d.id, d.uuid, d.owner_id, d.alias, d.hostname, d.os, d.os_user, d.cpu, \
     d.memory, d.version, d.conns, d.last_heartbeat, d.last_registered, d.created_at, d.access_key, \
     coalesce(u.username, '') as owner_name";

fn device_row(r: &sqlx::sqlite::SqliteRow) -> DbResult<DeviceRow> {
    use sqlx::FromRow;
    Ok(DeviceRow {
        device: Device::from_row(r)?,
        owner_name: r.try_get("owner_name")?,
    })
}

impl Store {
    pub async fn open(url: &str) -> DbResult<Self> {
        let opts = SqliteConnectOptions::from_str(url)?
            .create_if_missing(true)
            .journal_mode(SqliteJournalMode::Wal)
            .foreign_keys(true)
            .busy_timeout(Duration::from_secs(5));
        let pool = SqlitePoolOptions::new()
            .max_connections(4)
            .connect_with(opts)
            .await?;
        let store = Self { pool };
        store.migrate().await?;
        Ok(store)
    }

    #[cfg(test)]
    pub async fn memory() -> Self {
        let opts = SqliteConnectOptions::from_str("sqlite::memory:")
            .unwrap()
            .foreign_keys(true);
        // One connection: every in-memory connection would be its own database.
        let pool = SqlitePoolOptions::new()
            .max_connections(1)
            .connect_with(opts)
            .await
            .unwrap();
        let store = Self { pool };
        store.migrate().await.unwrap();
        store
    }

    async fn migrate(&self) -> DbResult<()> {
        for stmt in SCHEMA.split(';').map(str::trim).filter(|s| !s.is_empty()) {
            sqlx::query(stmt).execute(&self.pool).await?;
        }
        // Columns added after a table first shipped.
        self.add_column("nx_assist", "target_id", "text not null default ''")
            .await?;
        self.add_column("nx_device", "access_key", "text not null default ''")
            .await?;
        Ok(())
    }

    async fn add_column(&self, table: &str, column: &str, decl: &str) -> DbResult<()> {
        let names: Vec<String> =
            sqlx::query_scalar(&format!("select name from pragma_table_info('{}')", table))
                .fetch_all(&self.pool)
                .await?;
        if !names.iter().any(|n| n == column) {
            sqlx::query(&format!("alter table {} add column {} {}", table, column, decl))
                .execute(&self.pool)
                .await?;
        }
        Ok(())
    }

    // ---- users ----

    pub async fn admin_count(&self) -> DbResult<i64> {
        sqlx::query_scalar("select count(*) from nx_user where is_admin = 1 and disabled = 0")
            .fetch_one(&self.pool)
            .await
    }

    pub async fn create_user(
        &self,
        username: &str,
        display_name: &str,
        password_hash: &str,
        is_admin: bool,
    ) -> DbResult<i64> {
        let r = sqlx::query(
            "insert into nx_user(username, display_name, password_hash, is_admin, created_at) values(?, ?, ?, ?, ?)",
        )
        .bind(username)
        .bind(display_name)
        .bind(password_hash)
        .bind(is_admin)
        .bind(now())
        .execute(&self.pool)
        .await?;
        Ok(r.last_insert_rowid())
    }

    pub async fn user_by_name(&self, username: &str) -> DbResult<Option<User>> {
        sqlx::query_as("select * from nx_user where username = ?")
            .bind(username)
            .fetch_optional(&self.pool)
            .await
    }

    pub async fn user_by_id(&self, id: i64) -> DbResult<Option<User>> {
        sqlx::query_as("select * from nx_user where id = ?")
            .bind(id)
            .fetch_optional(&self.pool)
            .await
    }

    pub async fn users(&self) -> DbResult<Vec<User>> {
        sqlx::query_as("select * from nx_user order by id")
            .fetch_all(&self.pool)
            .await
    }

    pub async fn set_password(&self, user_id: i64, password_hash: &str) -> DbResult<()> {
        sqlx::query("update nx_user set password_hash = ? where id = ?")
            .bind(password_hash)
            .bind(user_id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    pub async fn update_user(
        &self,
        user_id: i64,
        display_name: Option<&str>,
        is_admin: Option<bool>,
        disabled: Option<bool>,
    ) -> DbResult<()> {
        if let Some(v) = display_name {
            sqlx::query("update nx_user set display_name = ? where id = ?")
                .bind(v)
                .bind(user_id)
                .execute(&self.pool)
                .await?;
        }
        if let Some(v) = is_admin {
            sqlx::query("update nx_user set is_admin = ? where id = ?")
                .bind(v)
                .bind(user_id)
                .execute(&self.pool)
                .await?;
        }
        if let Some(v) = disabled {
            sqlx::query("update nx_user set disabled = ? where id = ?")
                .bind(v)
                .bind(user_id)
                .execute(&self.pool)
                .await?;
        }
        Ok(())
    }

    pub async fn delete_user(&self, user_id: i64) -> DbResult<()> {
        sqlx::query("delete from nx_user where id = ?")
            .bind(user_id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    // ---- sessions ----

    pub async fn create_session(
        &self,
        token_hash: &[u8],
        user_id: i64,
        device_id: &str,
        ip: &str,
    ) -> DbResult<()> {
        let t = now();
        sqlx::query(
            "insert into nx_session(token_hash, user_id, device_id, ip, created_at, last_seen, expires_at) values(?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(token_hash)
        .bind(user_id)
        .bind(device_id)
        .bind(ip)
        .bind(t)
        .bind(t)
        .bind(t + SESSION_TTL)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    /// The user behind a token, if the session is alive and the account is
    /// enabled. Using a session extends it.
    pub async fn session_user(&self, token_hash: &[u8]) -> DbResult<Option<User>> {
        let t = now();
        let user: Option<User> = sqlx::query_as(
            "select u.* from nx_session s join nx_user u on u.id = s.user_id
             where s.token_hash = ? and s.expires_at > ? and u.disabled = 0",
        )
        .bind(token_hash)
        .bind(t)
        .fetch_optional(&self.pool)
        .await?;
        if user.is_some() {
            // Only write once a minute per session, not on every request.
            sqlx::query(
                "update nx_session set last_seen = ?, expires_at = ? where token_hash = ? and last_seen < ?",
            )
            .bind(t)
            .bind(t + SESSION_TTL)
            .bind(token_hash)
            .bind(t - 60)
            .execute(&self.pool)
            .await?;
        }
        Ok(user)
    }

    pub async fn delete_session(&self, token_hash: &[u8]) -> DbResult<()> {
        sqlx::query("delete from nx_session where token_hash = ?")
            .bind(token_hash)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    /// Signs the user out everywhere, optionally keeping one session.
    pub async fn delete_user_sessions(&self, user_id: i64, keep: Option<&[u8]>) -> DbResult<()> {
        sqlx::query("delete from nx_session where user_id = ? and token_hash != ?")
            .bind(user_id)
            .bind(keep.unwrap_or(&[]))
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    pub async fn purge_expired(&self) -> DbResult<()> {
        let t = now();
        sqlx::query("delete from nx_session where expires_at <= ?")
            .bind(t)
            .execute(&self.pool)
            .await?;
        // Keep invites a week after they expire so admins can see what happened.
        sqlx::query("delete from nx_invite where expires_at <= ?")
            .bind(t - 7 * 24 * 3600)
            .execute(&self.pool)
            .await?;
        sqlx::query("delete from nx_pending_claim where created_at <= ?")
            .bind(t - 15 * 60)
            .execute(&self.pool)
            .await?;
        sqlx::query("delete from nx_guest where max(expires_at, coalesce(ended_at, 0)) <= ?")
            .bind(t - GUEST_KEEP)
            .execute(&self.pool)
            .await?;
        sqlx::query(
            "delete from nx_assist where (revoked_at is not null and revoked_at <= ?)
             or (kind = 'once' and expires_at <= ? and used_at is null)
             or (kind = 'once' and used_at <= ?)",
        )
        .bind(t - GUEST_KEEP)
        .bind(t - GUEST_KEEP)
        .bind(t - ASSIST_GUEST_TTL - GUEST_KEEP)
        .execute(&self.pool)
        .await?;
        sqlx::query("delete from nx_login_log where at <= ?")
            .bind(t - 180 * 24 * 3600)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    // ---- devices ----

    pub async fn device(&self, id: &str) -> DbResult<Option<Device>> {
        sqlx::query_as("select * from nx_device where id = ?")
            .bind(id)
            .fetch_optional(&self.pool)
            .await
    }

    /// Records what a device says about itself. `uuid` has already been
    /// checked against the device's registration with this hbbs.
    pub async fn upsert_sysinfo(&self, id: &str, uuid: &[u8], info: &SysInfo) -> DbResult<()> {
        sqlx::query(
            "insert into nx_device(id, uuid, hostname, os, os_user, cpu, memory, version, created_at)
             values(?, ?, ?, ?, ?, ?, ?, ?, ?)
             on conflict(id) do update set uuid = excluded.uuid, hostname = excluded.hostname,
               os = excluded.os, os_user = excluded.os_user, cpu = excluded.cpu,
               memory = excluded.memory, version = excluded.version",
        )
        .bind(id)
        .bind(uuid)
        .bind(&info.hostname)
        .bind(&info.os)
        .bind(&info.os_user)
        .bind(&info.cpu)
        .bind(&info.memory)
        .bind(&info.version)
        .bind(now())
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    pub async fn heartbeat(&self, id: &str, uuid: &[u8], conns: i64) -> DbResult<()> {
        sqlx::query(
            "insert into nx_device(id, uuid, conns, last_heartbeat, created_at) values(?, ?, ?, ?, ?)
             on conflict(id) do update set uuid = excluded.uuid, conns = excluded.conns,
               last_heartbeat = excluded.last_heartbeat",
        )
        .bind(id)
        .bind(uuid)
        .bind(conns)
        .bind(now())
        .bind(now())
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    /// Makes `user_id` the owner of a device (the account signed in on it).
    pub async fn claim_device(&self, id: &str, uuid: &[u8], user_id: i64) -> DbResult<()> {
        sqlx::query(
            "insert into nx_device(id, uuid, owner_id, created_at) values(?, ?, ?, ?)
             on conflict(id) do update set uuid = excluded.uuid, owner_id = excluded.owner_id,
                 access_key = case when nx_device.owner_id is excluded.owner_id
                                   then nx_device.access_key else '' end",
        )
        .bind(id)
        .bind(uuid)
        .bind(user_id)
        .bind(now())
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    /// Remembers that `user_id` signed in on a device that hbbs doesn't know
    /// yet (the app usually signs in right after pointing itself at this
    /// server, before it has registered). Applied by `take_pending_claim`
    /// once the device registers and proves the same uuid.
    pub async fn add_pending_claim(&self, id: &str, uuid: &[u8], user_id: i64) -> DbResult<()> {
        sqlx::query(
            "insert into nx_pending_claim(device_id, uuid, user_id, created_at) values(?, ?, ?, ?)
             on conflict(device_id) do update set uuid = excluded.uuid, user_id = excluded.user_id,
               created_at = excluded.created_at",
        )
        .bind(id)
        .bind(uuid)
        .bind(user_id)
        .bind(now())
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    /// Claims the device for the pending user if the uuid matches and the
    /// claim is under 15 minutes old.
    pub async fn take_pending_claim(&self, id: &str, uuid: &[u8]) -> DbResult<()> {
        let user: Option<i64> = sqlx::query_scalar(
            "select user_id from nx_pending_claim where device_id = ? and uuid = ? and created_at > ?",
        )
        .bind(id)
        .bind(uuid)
        .bind(now() - 15 * 60)
        .fetch_optional(&self.pool)
        .await?;
        sqlx::query("delete from nx_pending_claim where device_id = ?")
            .bind(id)
            .execute(&self.pool)
            .await?;
        if let Some(user_id) = user {
            self.claim_device(id, uuid, user_id).await?;
        }
        Ok(())
    }

    pub async fn has_pending_claim(&self, id: &str) -> DbResult<bool> {
        let n: i64 =
            sqlx::query_scalar("select count(*) from nx_pending_claim where device_id = ?")
                .bind(id)
                .fetch_one(&self.pool)
                .await?;
        Ok(n > 0)
    }

    pub async fn release_device(&self, id: &str) -> DbResult<()> {
        sqlx::query("update nx_device set owner_id = null, alias = '', access_key = '' where id = ?")
            .bind(id)
            .execute(&self.pool)
            .await?;
        sqlx::query("delete from nx_device_access where device_id = ?")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    pub async fn device_ids(&self) -> DbResult<Vec<String>> {
        sqlx::query_scalar("select id from nx_device")
            .fetch_all(&self.pool)
            .await
    }

    /// Remembers that these devices are registered with hbbs right now, so
    /// "last online" survives hbbs forgetting them or a restart.
    pub async fn mark_registered(&self, ids: &[String]) -> DbResult<()> {
        let t = now();
        let mut tx = self.pool.begin().await?;
        for id in ids {
            sqlx::query("update nx_device set last_registered = ? where id = ?")
                .bind(t)
                .bind(id)
                .execute(&mut tx)
                .await?;
        }
        tx.commit().await
    }

    pub async fn set_alias(&self, id: &str, alias: &str) -> DbResult<()> {
        sqlx::query("update nx_device set alias = ? where id = ?")
            .bind(alias)
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    /// Devices the user owns or has been given access to.
    /// Only the device's owner may set its key. Returns whether it was set.
    pub async fn set_device_key(&self, id: &str, owner: i64, key: &str) -> DbResult<bool> {
        let r = sqlx::query("update nx_device set access_key = ? where id = ? and owner_id = ?")
            .bind(key)
            .bind(id)
            .bind(owner)
            .execute(&self.pool)
            .await?;
        Ok(r.rows_affected() > 0)
    }

    pub async fn devices_for(&self, user_id: i64) -> DbResult<Vec<DeviceRow>> {
        let sql = format!(
            "select {DEVICE_COLS} from nx_device d left join nx_user u on u.id = d.owner_id
             where d.owner_id = ?1
                or d.id in (select device_id from nx_device_access where user_id = ?1)
             order by d.id"
        );
        let rows = sqlx::query(&sql)
            .bind(user_id)
            .fetch_all(&self.pool)
            .await?;
        rows.iter().map(device_row).collect()
    }

    /// Every device that has signed in or reported to this server.
    pub async fn all_devices(&self) -> DbResult<Vec<DeviceRow>> {
        let sql = format!(
            "select {DEVICE_COLS} from nx_device d left join nx_user u on u.id = d.owner_id order by d.id"
        );
        let rows = sqlx::query(&sql).fetch_all(&self.pool).await?;
        rows.iter().map(device_row).collect()
    }

    pub async fn can_see(&self, user_id: i64, device_id: &str) -> DbResult<bool> {
        let n: i64 = sqlx::query_scalar(
            "select count(*) from nx_device d where d.id = ?1 and (d.owner_id = ?2
               or exists(select 1 from nx_device_access a where a.device_id = ?1 and a.user_id = ?2))",
        )
        .bind(device_id)
        .bind(user_id)
        .fetch_one(&self.pool)
        .await?;
        Ok(n > 0)
    }

    pub async fn device_access(&self, device_id: &str) -> DbResult<Vec<i64>> {
        sqlx::query_scalar(
            "select user_id from nx_device_access where device_id = ? order by user_id",
        )
        .bind(device_id)
        .fetch_all(&self.pool)
        .await
    }

    pub async fn set_device_access(&self, device_id: &str, user_ids: &[i64]) -> DbResult<()> {
        let mut tx = self.pool.begin().await?;
        sqlx::query("delete from nx_device_access where device_id = ?")
            .bind(device_id)
            .execute(&mut tx)
            .await?;
        for uid in user_ids {
            sqlx::query("insert or ignore into nx_device_access(device_id, user_id) values(?, ?)")
                .bind(device_id)
                .bind(uid)
                .execute(&mut tx)
                .await?;
        }
        tx.commit().await
    }

    // ---- invites ----

    pub async fn create_invite(&self, code_hash: &[u8], note: &str, by: i64) -> DbResult<i64> {
        let t = now();
        let r = sqlx::query(
            "insert into nx_invite(code_hash, note, created_by, created_at, expires_at) values(?, ?, ?, ?, ?)",
        )
        .bind(code_hash)
        .bind(note)
        .bind(by)
        .bind(t)
        .bind(t + INVITE_TTL)
        .execute(&self.pool)
        .await?;
        Ok(r.last_insert_rowid())
    }

    pub async fn invites(&self) -> DbResult<Vec<Invite>> {
        sqlx::query_as(
            "select id, note, created_by, created_at, expires_at, used_by, used_at from nx_invite order by id desc",
        )
        .fetch_all(&self.pool)
        .await
    }

    pub async fn delete_invite(&self, id: i64) -> DbResult<bool> {
        let r = sqlx::query("delete from nx_invite where id = ? and used_by is null")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(r.rows_affected() > 0)
    }

    /// Creates an account with an invite, in one transaction so that an
    /// invite can never be used twice. `Ok(None)`: invalid, used or expired.
    pub async fn redeem_invite(
        &self,
        code_hash: &[u8],
        username: &str,
        display_name: &str,
        password_hash: &str,
    ) -> DbResult<Option<i64>> {
        let t = now();
        let mut tx = self.pool.begin().await?;
        let invite: Option<i64> = sqlx::query_scalar(
            "select id from nx_invite where code_hash = ? and used_by is null and expires_at > ?",
        )
        .bind(code_hash)
        .bind(t)
        .fetch_optional(&mut tx)
        .await?;
        let Some(invite_id) = invite else {
            return Ok(None);
        };
        let r = sqlx::query(
            "insert into nx_user(username, display_name, password_hash, is_admin, created_at) values(?, ?, ?, 0, ?)",
        )
        .bind(username)
        .bind(display_name)
        .bind(password_hash)
        .bind(t)
        .execute(&mut tx)
        .await?;
        let user_id = r.last_insert_rowid();
        sqlx::query("update nx_invite set used_by = ?, used_at = ? where id = ?")
            .bind(user_id)
            .bind(t)
            .bind(invite_id)
            .execute(&mut tx)
            .await?;
        tx.commit().await?;
        Ok(Some(user_id))
    }

    // ---- assist and help links ----

    pub async fn create_assist(
        &self,
        kind: &str,
        code_hash: &[u8],
        code: &str,
        owner_id: i64,
        note: &str,
        target_id: &str,
    ) -> DbResult<Assist> {
        let t = now();
        let expires_at = (kind != "help").then(|| t + ASSIST_LINK_TTL);
        let r = sqlx::query(
            "insert into nx_assist(kind, code_hash, code, owner_id, note, created_at, expires_at, target_id)
             values(?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(kind)
        .bind(code_hash)
        .bind(code)
        .bind(owner_id)
        .bind(note)
        .bind(t)
        .bind(expires_at)
        .bind(target_id)
        .execute(&self.pool)
        .await?;
        Ok(Assist {
            id: r.last_insert_rowid(),
            kind: kind.to_owned(),
            code: code.to_owned(),
            owner_id,
            note: note.to_owned(),
            created_at: t,
            expires_at,
            used_at: None,
            target_id: target_id.to_owned(),
        })
    }

    /// Help links, or one-time links of either direction, that can still be
    /// opened.
    pub async fn live_assist_count(&self, owner_id: i64, help: bool) -> DbResult<i64> {
        sqlx::query_scalar(
            "select count(*) from nx_assist where owner_id = ? and (kind = 'help') = ?
             and revoked_at is null and (kind = 'help' or (used_at is null and expires_at > ?))",
        )
        .bind(owner_id)
        .bind(help)
        .bind(now())
        .fetch_one(&self.pool)
        .await
    }

    /// The owner's links that are not revoked: help links, and one-time
    /// links that are unused and unexpired or used within the last day.
    pub async fn assists_for(&self, owner_id: i64) -> DbResult<Vec<Assist>> {
        let t = now();
        sqlx::query_as(
            "select id, kind, code, owner_id, note, created_at, expires_at, used_at, target_id from nx_assist
             where owner_id = ? and revoked_at is null
             and (kind = 'help' or (used_at is null and expires_at > ?) or used_at > ?)
             order by id desc",
        )
        .bind(owner_id)
        .bind(t)
        .bind(t - GUEST_KEEP)
        .fetch_all(&self.pool)
        .await
    }

    /// Revokes a link and ends every guest that came through it.
    pub async fn revoke_assist(&self, id: i64, owner_id: i64) -> DbResult<bool> {
        let t = now();
        let mut tx = self.pool.begin().await?;
        let r = sqlx::query(
            "update nx_assist set revoked_at = ? where id = ? and owner_id = ? and revoked_at is null",
        )
        .bind(t)
        .bind(id)
        .bind(owner_id)
        .execute(&mut tx)
        .await?;
        if r.rows_affected() == 0 {
            return Ok(false);
        }
        sqlx::query("update nx_guest set ended_at = ? where assist_id = ? and ended_at is null")
            .bind(t)
            .bind(id)
            .execute(&mut tx)
            .await?;
        tx.commit().await?;
        Ok(true)
    }

    /// A link that can be opened right now, with its owner.
    pub async fn open_assist(&self, code_hash: &[u8]) -> DbResult<Option<(Assist, User)>> {
        let assist: Option<Assist> = sqlx::query_as(
            "select a.id, a.kind, a.code, a.owner_id, a.note, a.created_at, a.expires_at, a.used_at, a.target_id
             from nx_assist a join nx_user u on u.id = a.owner_id
             where a.code_hash = ? and a.revoked_at is null and u.disabled = 0
             and (a.kind = 'help' or (a.used_at is null and a.expires_at > ?))",
        )
        .bind(code_hash)
        .bind(now())
        .fetch_optional(&self.pool)
        .await?;
        let Some(assist) = assist else {
            return Ok(None);
        };
        Ok(self.user_by_id(assist.owner_id).await?.map(|u| (assist, u)))
    }

    /// Lets a computer join through a link, in one transaction so a
    /// one-time link can never be used twice. The guest token's hash is
    /// stored; the token itself only goes back to the guest.
    pub async fn redeem_assist(
        &self,
        code_hash: &[u8],
        device_id: &str,
        hostname: &str,
        platform: &str,
        token_hash: &[u8],
    ) -> DbResult<Result<Redeemed, RedeemError>> {
        let t = now();
        let mut tx = self.pool.begin().await?;
        let assist: Option<Assist> = sqlx::query_as(
            "select a.id, a.kind, a.code, a.owner_id, a.note, a.created_at, a.expires_at, a.used_at, a.target_id
             from nx_assist a join nx_user u on u.id = a.owner_id
             where a.code_hash = ? and a.revoked_at is null and u.disabled = 0
             and (a.kind = 'help' or (a.used_at is null and a.expires_at > ?))",
        )
        .bind(code_hash)
        .bind(t)
        .fetch_optional(&mut tx)
        .await?;
        let Some(assist) = assist else {
            return Ok(Err(RedeemError::Invalid));
        };
        let expires_at = if assist.kind != "help" {
            sqlx::query("update nx_assist set used_at = ? where id = ?")
                .bind(t)
                .bind(assist.id)
                .execute(&mut tx)
                .await?;
            t + ASSIST_GUEST_TTL
        } else {
            let r = sqlx::query(
                "update nx_assist set last_request_at = ? where id = ? and last_request_at <= ?",
            )
            .bind(t)
            .bind(assist.id)
            .bind(t - HELP_REQUEST_INTERVAL)
            .execute(&mut tx)
            .await?;
            if r.rows_affected() == 0 {
                return Ok(Err(RedeemError::TooSoon));
            }
            t + HELP_REQUEST_TTL
        };
        // A new request from the same computer replaces the old one.
        sqlx::query("update nx_guest set ended_at = ? where device_id = ? and ended_at is null")
            .bind(t)
            .bind(device_id)
            .execute(&mut tx)
            .await?;
        sqlx::query(
            "insert into nx_guest(token_hash, assist_id, owner_id, device_id, hostname, platform, created_at, expires_at)
             values(?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(token_hash)
        .bind(assist.id)
        .bind(assist.owner_id)
        .bind(device_id)
        .bind(hostname)
        .bind(platform)
        .bind(t)
        .bind(expires_at)
        .execute(&mut tx)
        .await?;
        let owner: User = sqlx::query_as("select * from nx_user where id = ?")
            .bind(assist.owner_id)
            .fetch_one(&mut tx)
            .await?;
        tx.commit().await?;
        Ok(Ok(Redeemed {
            assist,
            owner,
            expires_at,
        }))
    }

    /// Ends a guest's access, from the guest itself. `false`: unknown token.
    pub async fn end_guest(&self, token_hash: &[u8]) -> DbResult<bool> {
        let r = sqlx::query("update nx_guest set ended_at = ? where token_hash = ? and ended_at is null")
            .bind(now())
            .bind(token_hash)
            .execute(&self.pool)
            .await?;
        Ok(r.rows_affected() > 0)
    }

    /// Every guest on the server that hasn't ended or expired, for the
    /// administrator.
    pub async fn all_guests(&self) -> DbResult<Vec<AdminGuest>> {
        sqlx::query_as(
            "select a.kind, a.note, g.device_id, g.hostname, g.platform, g.created_at, g.expires_at,
                    u.username as owner, u.display_name as owner_name
             from nx_guest g join nx_assist a on a.id = g.assist_id
             join nx_user u on u.id = g.owner_id
             where g.ended_at is null and g.expires_at > ?
             order by g.created_at desc",
        )
        .bind(now())
        .fetch_all(&self.pool)
        .await
    }

    /// Ends every live guest session of `device_id` (administrator).
    pub async fn admin_end_guest(&self, device_id: &str) -> DbResult<bool> {
        let r = sqlx::query(
            "update nx_guest set ended_at = ? where device_id = ? and ended_at is null",
        )
        .bind(now())
        .bind(device_id)
        .execute(&self.pool)
        .await?;
        Ok(r.rows_affected() > 0)
    }

    pub async fn counts(&self) -> DbResult<(i64, i64)> {
        let users = sqlx::query_scalar("select count(*) from nx_user")
            .fetch_one(&self.pool)
            .await?;
        let devices = sqlx::query_scalar("select count(*) from nx_device")
            .fetch_one(&self.pool)
            .await?;
        Ok((users, devices))
    }

    /// Guests the owner can connect to now.
    pub async fn guests_for(&self, owner_id: i64) -> DbResult<Vec<Guest>> {
        sqlx::query_as(
            "select a.kind, a.note, g.device_id, g.hostname, g.platform, g.created_at, g.expires_at
             from nx_guest g join nx_assist a on a.id = g.assist_id
             where g.owner_id = ? and g.ended_at is null and g.expires_at > ?
             and a.kind != 'control'
             order by g.created_at desc",
        )
        .bind(owner_id)
        .bind(now())
        .fetch_all(&self.pool)
        .await
    }

    /// For the connection gate: if `device_id` joined through a link within
    /// the last day, who may connect to it now (`None`: nobody any more).
    pub async fn guest_gate(&self, device_id: &str) -> DbResult<Option<Option<i64>>> {
        let row: Option<(i64, i64, Option<i64>, String)> = sqlx::query_as(
            "select g.owner_id, g.expires_at, g.ended_at, a.kind
             from nx_guest g join nx_assist a on a.id = g.assist_id
             where g.device_id = ? order by g.created_at desc limit 1",
        )
        .bind(device_id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(|(owner, expires_at, ended_at, kind)| {
            // Someone who came to control the owner's computer is never
            // reachable themselves.
            (kind != "control" && ended_at.is_none() && expires_at > now()).then(|| owner)
        }))
    }

    /// For the connection gate: whether `token_hash` belongs to someone who
    /// opened a "control" link for `target`, and may still connect to it.
    pub async fn controller_gate(&self, token_hash: &[u8], target: &str) -> DbResult<bool> {
        let n: i64 = sqlx::query_scalar(
            "select count(*) from nx_guest g join nx_assist a on a.id = g.assist_id
             where g.token_hash = ? and a.kind = 'control' and a.target_id = ?
             and a.revoked_at is null and g.ended_at is null and g.expires_at > ?",
        )
        .bind(token_hash)
        .bind(target)
        .bind(now())
        .fetch_one(&self.pool)
        .await?;
        Ok(n > 0)
    }

    // ---- keychain ----

    pub async fn keychain(&self, user_id: i64) -> DbResult<Option<(i64, Vec<u8>, i64)>> {
        let row =
            sqlx::query("select version, blob, updated_at from nx_keychain where user_id = ?")
                .bind(user_id)
                .fetch_optional(&self.pool)
                .await?;
        row.map(|r| Ok((r.try_get(0)?, r.try_get(1)?, r.try_get(2)?)))
            .transpose()
    }

    /// Saves a new keychain if the caller saw the latest version (`expected`,
    /// 0 for none yet). Returns the new version, or `None` on a conflict.
    pub async fn put_keychain(
        &self,
        user_id: i64,
        expected: i64,
        blob: &[u8],
    ) -> DbResult<Option<i64>> {
        let t = now();
        let r = if expected == 0 {
            sqlx::query(
                "insert or ignore into nx_keychain(user_id, version, blob, updated_at) values(?, 1, ?, ?)",
            )
            .bind(user_id)
            .bind(blob)
            .bind(t)
            .execute(&self.pool)
            .await?
        } else {
            sqlx::query(
                "update nx_keychain set version = version + 1, blob = ?, updated_at = ? where user_id = ? and version = ?",
            )
            .bind(blob)
            .bind(t)
            .bind(user_id)
            .bind(expected)
            .execute(&self.pool)
            .await?
        };
        Ok(if r.rows_affected() == 1 {
            Some(expected + 1)
        } else {
            None
        })
    }

    // ---- login log ----

    pub async fn log_login(
        &self,
        user_id: Option<i64>,
        username: &str,
        ip: &str,
        device_id: &str,
        ok: bool,
        reason: &str,
    ) -> DbResult<()> {
        sqlx::query(
            "insert into nx_login_log(user_id, username, ip, device_id, ok, reason, at) values(?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(user_id)
        .bind(username)
        .bind(ip)
        .bind(device_id)
        .bind(ok)
        .bind(reason)
        .bind(now())
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    pub async fn login_log(&self, limit: i64) -> DbResult<Vec<LoginLog>> {
        sqlx::query_as("select * from nx_login_log order by id desc limit ?")
            .bind(limit)
            .fetch_all(&self.pool)
            .await
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run<F: std::future::Future<Output = ()>>(f: F) {
        hbb_common::tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap()
            .block_on(f)
    }

    #[test]
    fn invite_is_single_use() {
        run(async {
            let s = Store::memory().await;
            let admin = s.create_user("admin", "", "h", true).await.unwrap();
            s.create_invite(b"code", "for mom", admin).await.unwrap();
            let first = s.redeem_invite(b"code", "mom", "", "h").await.unwrap();
            assert!(first.is_some());
            let second = s.redeem_invite(b"code", "dad", "", "h").await.unwrap();
            assert!(second.is_none());
            assert!(s
                .redeem_invite(b"nope", "x", "", "h")
                .await
                .unwrap()
                .is_none());
        });
    }

    #[test]
    fn once_link_works_once_and_only_for_its_owner() {
        run(async {
            let s = Store::memory().await;
            let me = s.create_user("me", "", "h", false).await.unwrap();
            let other = s.create_user("other", "", "h", false).await.unwrap();
            let a = s.create_assist("once", b"c1", "", me, "mom", "").await.unwrap();
            assert_eq!(s.live_assist_count(me, false).await.unwrap(), 1);
            assert!(s.open_assist(b"c1").await.unwrap().is_some());
            // Not a guest yet: an ordinary device.
            assert_eq!(s.guest_gate("123").await.unwrap(), None);
            let r = s.redeem_assist(b"c1", "123", "pc", "windows", b"t1").await.unwrap();
            let r = r.unwrap();
            assert_eq!(r.owner.id, me);
            assert_eq!(r.assist.id, a.id);
            // Used up: neither the page nor a second computer gets in.
            assert!(s.open_assist(b"c1").await.unwrap().is_none());
            let again = s.redeem_assist(b"c1", "456", "", "", b"t2").await.unwrap();
            assert_eq!(again.err(), Some(RedeemError::Invalid));
            assert_eq!(s.live_assist_count(me, false).await.unwrap(), 0);
            // Only the owner may connect, and only the owner sees it.
            assert_eq!(s.guest_gate("123").await.unwrap(), Some(Some(me)));
            assert_eq!(s.guests_for(me).await.unwrap().len(), 1);
            assert!(s.guests_for(other).await.unwrap().is_empty());
            // The guest ends it: nobody may connect any more.
            let all = s.all_guests().await.unwrap();
            assert_eq!(all.len(), 1);
            assert_eq!(all[0].owner, "me");
            assert!(s.end_guest(b"t1").await.unwrap());
            assert!(!s.end_guest(b"t1").await.unwrap());
            assert!(s.all_guests().await.unwrap().is_empty());
            assert!(!s.admin_end_guest("123").await.unwrap());
            assert_eq!(s.guest_gate("123").await.unwrap(), Some(None));
            assert!(s.guests_for(me).await.unwrap().is_empty());
        });
    }

    #[test]
    fn help_link_is_reusable_but_rate_limited() {
        run(async {
            let s = Store::memory().await;
            let me = s.create_user("me", "", "h", false).await.unwrap();
            let a = s.create_assist("help", b"h1", "K7Q2-9XMA", me, "", "").await.unwrap();
            assert_eq!(a.expires_at, None);
            assert!(s.redeem_assist(b"h1", "123", "", "", b"t1").await.unwrap().is_ok());
            let soon = s.redeem_assist(b"h1", "123", "", "", b"t2").await.unwrap();
            assert_eq!(soon.err(), Some(RedeemError::TooSoon));
            // Pretend a minute went by.
            sqlx::query("update nx_assist set last_request_at = 0")
                .execute(&s.pool)
                .await
                .unwrap();
            assert!(s.redeem_assist(b"h1", "123", "", "", b"t3").await.unwrap().is_ok());
            // The new request replaced the old one.
            assert_eq!(s.guests_for(me).await.unwrap().len(), 1);
            assert!(!s.end_guest(b"t1").await.unwrap());
            // The link still opens, and its code can be copied again.
            let (open, _) = s.open_assist(b"h1").await.unwrap().unwrap();
            assert_eq!(open.code, "K7Q2-9XMA");
        });
    }

    #[test]
    fn control_link_reaches_only_the_owners_computer() {
        run(async {
            let s = Store::memory().await;
            let me = s.create_user("me", "", "h", false).await.unwrap();
            let a = s.create_assist("control", b"c1", "", me, "", "111").await.unwrap();
            assert!(a.expires_at.is_some());
            assert_eq!(s.live_assist_count(me, false).await.unwrap(), 1);
            let r = s.redeem_assist(b"c1", "999", "", "", b"t1").await.unwrap().unwrap();
            assert_eq!(r.assist.target_id, "111");
            // One time only.
            let again = s.redeem_assist(b"c1", "998", "", "", b"t2").await.unwrap();
            assert_eq!(again.err(), Some(RedeemError::Invalid));
            // The token opens my computer and nothing else.
            assert!(s.controller_gate(b"t1", "111").await.unwrap());
            assert!(!s.controller_gate(b"t1", "222").await.unwrap());
            assert!(!s.controller_gate(b"t2", "111").await.unwrap());
            // The helper's computer is not a guest of mine: nobody reaches it.
            assert_eq!(s.guest_gate("999").await.unwrap(), Some(None));
            assert!(s.guests_for(me).await.unwrap().is_empty());
            // Ending it closes the way in.
            assert!(s.end_guest(b"t1").await.unwrap());
            assert!(!s.controller_gate(b"t1", "111").await.unwrap());
        });
    }

    #[test]
    fn old_databases_get_new_columns() {
        run(async {
            let s = Store::memory().await;
            // Running the migration again is harmless.
            s.migrate().await.unwrap();
            let me = s.create_user("me", "", "h", false).await.unwrap();
            let a = s.create_assist("control", b"c1", "", me, "", "111").await.unwrap();
            assert_eq!(s.assists_for(me).await.unwrap()[0].target_id, a.target_id);
        });
    }

    #[test]
    fn revoking_a_link_ends_its_guests() {
        run(async {
            let s = Store::memory().await;
            let me = s.create_user("me", "", "h", false).await.unwrap();
            let other = s.create_user("other", "", "h", false).await.unwrap();
            let a = s.create_assist("help", b"h1", "X", me, "", "").await.unwrap();
            s.redeem_assist(b"h1", "123", "", "", b"t1").await.unwrap().unwrap();
            assert!(!s.revoke_assist(a.id, other).await.unwrap());
            assert!(s.revoke_assist(a.id, me).await.unwrap());
            assert_eq!(s.guest_gate("123").await.unwrap(), Some(None));
            assert!(s.open_assist(b"h1").await.unwrap().is_none());
            assert!(s.assists_for(me).await.unwrap().is_empty());
            let r = s.redeem_assist(b"h1", "123", "", "", b"t2").await.unwrap();
            assert_eq!(r.err(), Some(RedeemError::Invalid));
        });
    }

    #[test]
    fn disabled_owner_links_stop_working() {
        run(async {
            let s = Store::memory().await;
            let me = s.create_user("me", "", "h", false).await.unwrap();
            s.create_assist("help", b"h1", "X", me, "", "").await.unwrap();
            sqlx::query("update nx_user set disabled = 1")
                .execute(&s.pool)
                .await
                .unwrap();
            assert!(s.open_assist(b"h1").await.unwrap().is_none());
            let r = s.redeem_assist(b"h1", "123", "", "", b"t").await.unwrap();
            assert_eq!(r.err(), Some(RedeemError::Invalid));
        });
    }

    #[test]
    fn keychain_versions() {
        run(async {
            let s = Store::memory().await;
            let u = s.create_user("a", "", "h", false).await.unwrap();
            assert_eq!(s.put_keychain(u, 0, b"v1").await.unwrap(), Some(1));
            assert_eq!(s.put_keychain(u, 0, b"again").await.unwrap(), None);
            assert_eq!(s.put_keychain(u, 1, b"v2").await.unwrap(), Some(2));
            assert_eq!(s.put_keychain(u, 1, b"stale").await.unwrap(), None);
            assert_eq!(s.keychain(u).await.unwrap().unwrap().1, b"v2".to_vec());
        });
    }

    #[test]
    fn device_visibility() {
        run(async {
            let s = Store::memory().await;
            let a = s.create_user("a", "", "h", false).await.unwrap();
            let b = s.create_user("b", "", "h", false).await.unwrap();
            s.claim_device("111", b"u", a).await.unwrap();
            assert!(s.can_see(a, "111").await.unwrap());
            assert!(!s.can_see(b, "111").await.unwrap());
            s.set_device_access("111", &[b]).await.unwrap();
            assert!(s.can_see(b, "111").await.unwrap());
            assert_eq!(s.devices_for(b).await.unwrap().len(), 1);
            assert_eq!(s.devices_for(b).await.unwrap()[0].owner_name, "a");
            s.release_device("111").await.unwrap();
            assert!(!s.can_see(a, "111").await.unwrap());
            assert!(!s.can_see(b, "111").await.unwrap());
        });
    }

    #[test]
    fn device_key_belongs_to_the_owner() {
        run(async {
            let s = Store::memory().await;
            let a = s.create_user("a", "", "h", false).await.unwrap();
            let b = s.create_user("b", "", "h", false).await.unwrap();
            s.claim_device("111", b"u", a).await.unwrap();
            let key = "k".repeat(32);
            assert!(!s.set_device_key("111", b, &key).await.unwrap());
            assert!(s.set_device_key("111", a, &key).await.unwrap());
            assert_eq!(s.device("111").await.unwrap().unwrap().access_key, key);
            // Signing in again as the same account keeps it...
            s.claim_device("111", b"u", a).await.unwrap();
            assert_eq!(s.device("111").await.unwrap().unwrap().access_key, key);
            // ...another account, or letting go of the device, drops it.
            s.claim_device("111", b"u", b).await.unwrap();
            assert_eq!(s.device("111").await.unwrap().unwrap().access_key, "");
            s.set_device_key("111", b, &key).await.unwrap();
            s.release_device("111").await.unwrap();
            assert_eq!(s.device("111").await.unwrap().unwrap().access_key, "");
        });
    }

    #[test]
    fn pending_claim_needs_matching_uuid() {
        run(async {
            let s = Store::memory().await;
            let a = s.create_user("a", "", "h", false).await.unwrap();
            s.add_pending_claim("222", b"uuid", a).await.unwrap();
            s.take_pending_claim("222", b"other").await.unwrap();
            assert!(!s.can_see(a, "222").await.unwrap());
            s.add_pending_claim("222", b"uuid", a).await.unwrap();
            s.take_pending_claim("222", b"uuid").await.unwrap();
            assert!(s.can_see(a, "222").await.unwrap());
            assert!(!s.has_pending_claim("222").await.unwrap());
        });
    }

    #[test]
    fn sessions_follow_account_state() {
        run(async {
            let s = Store::memory().await;
            let a = s.create_user("a", "", "h", false).await.unwrap();
            s.create_session(b"t1", a, "", "").await.unwrap();
            assert!(s.session_user(b"t1").await.unwrap().is_some());
            s.update_user(a, None, None, Some(true)).await.unwrap();
            assert!(s.session_user(b"t1").await.unwrap().is_none());
        });
    }
}
