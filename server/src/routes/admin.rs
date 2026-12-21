//! Protokoll der Verwaltungsaktionen und Sicherungen.

use crate::auth::Admin;
use crate::backup;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::SqlitePool;

/// Schreibt einen Protokolleintrag. Ein Fehler hier darf die eigentliche Aktion nicht scheitern lassen.
pub async fn audit(db: &SqlitePool, user_id: i64, action: &str, detail: impl AsRef<str>) {
    let result = sqlx::query(
        "INSERT INTO audit_log (user_id, action, detail, created_at) VALUES (?, ?, ?, ?)",
    )
    .bind(user_id)
    .bind(action)
    .bind(detail.as_ref())
    .bind(now())
    .execute(db)
    .await;
    if let Err(e) = result {
        tracing::warn!("Protokolleintrag fehlgeschlagen: {e}");
    }
}

/// „192.168.178.30:8080“ → „http://192.168.178.30:8080“; Schrägstriche am Ende fallen weg.
pub fn with_scheme(raw: &str) -> String {
    let t = raw.trim().trim_end_matches('/');
    if t.is_empty() || t.contains("://") {
        t.to_owned()
    } else {
        format!("http://{t}")
    }
}

/// http(s)-Adresse ohne Zugangsdaten
pub fn valid_http_url(value: &str) -> bool {
    url::Url::parse(value).is_ok_and(|u| {
        matches!(u.scheme(), "http" | "https") && u.username().is_empty() && u.host().is_some()
    })
}


#[derive(Serialize, sqlx::FromRow)]
pub struct AuditEntry {
    id: i64,
    username: Option<String>,
    action: String,
    detail: String,
    created_at: i64,
}

#[derive(Deserialize)]
pub struct PageQuery {
    limit: Option<i64>,
    cursor: Option<String>,
}

#[derive(Serialize)]
pub struct Page<T> {
    items: Vec<T>,
    next_cursor: Option<String>,
}

pub async fn audit_log(
    State(state): State<AppState>,
    _: Admin,
    Query(q): Query<PageQuery>,
) -> ApiResult<Json<Page<AuditEntry>>> {
    let limit = q.limit.unwrap_or(100).clamp(1, 500);
    let offset: i64 = match q.cursor.as_deref() {
        None => 0,
        Some(c) => c
            .parse()
            .ok()
            .filter(|o| *o >= 0)
            .ok_or(ApiError::bad_request("invalid_cursor"))?,
    };
    let mut items: Vec<AuditEntry> = sqlx::query_as(
        "SELECT a.id, u.username, a.action, a.detail, a.created_at FROM audit_log a LEFT JOIN users u ON u.id = a.user_id
         ORDER BY a.id DESC LIMIT ? OFFSET ?",
    )
    .bind(limit + 1)
    .bind(offset)
    .fetch_all(&state.db)
    .await?;
    let next_cursor = (items.len() as i64 > limit).then(|| (offset + limit).to_string());
    items.truncate(limit as usize);
    Ok(Json(Page { items, next_cursor }))
}

#[derive(Serialize)]
pub struct Backups {
    items: Vec<backup::Backup>,
    /// Eine Sicherung ist vorgemerkt und wird beim nächsten Neustart eingespielt.
    restore_pending: bool,
}

pub async fn backups(State(state): State<AppState>, _: Admin) -> ApiResult<Json<Backups>> {
    Ok(Json(Backups {
        items: backup::list(&backup::dir(&state.cfg))?,
        restore_pending: backup::pending_restore(&state.cfg).exists(),
    }))
}

pub async fn create_backup(
    State(state): State<AppState>,
    Admin(user): Admin,
) -> ApiResult<(StatusCode, Json<backup::Backup>)> {
    let made = backup::create(&state.db, &state.cfg, "manual").await?;
    audit(&state.db, user.id, "backup_created", &made.name).await;
    Ok((StatusCode::CREATED, Json(made)))
}

pub async fn restore_backup(
    State(state): State<AppState>,
    Admin(user): Admin,
    Path(name): Path<String>,
) -> ApiResult<StatusCode> {
    if !backup::stage_restore(&state.cfg, &name).await? {
        return Err(ApiError::not_found("backup_not_found"));
    }
    audit(&state.db, user.id, "backup_restore_staged", &name).await;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn cancel_restore(
    State(state): State<AppState>,
    Admin(user): Admin,
) -> ApiResult<StatusCode> {
    match std::fs::remove_file(backup::pending_restore(&state.cfg)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e.into()),
        _ => {}
    }
    audit(&state.db, user.id, "backup_restore_cancelled", "").await;
    Ok(StatusCode::NO_CONTENT)
}
