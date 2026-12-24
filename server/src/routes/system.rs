use crate::auth::{self, Tokens};
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::state::AppState;
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};

#[derive(Serialize)]
pub struct SystemInfo {
    name: &'static str,
    version: &'static str,
    setup_required: bool,
    /// Zufällige feste Nummer dieser Datenbank: Daran erkennt die App denselben Server wieder,
    /// auch nach dem Zurückspielen einer Sicherung. Kein Nachweis der Echtheit.
    id: String,
    /// Wechselt, wenn eine Sicherung zurückgespielt wurde (siehe `AppState::open`)
    sync_epoch: String,
}

pub async fn info(State(state): State<AppState>) -> ApiResult<Json<SystemInfo>> {
    let users: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users")
        .fetch_one(&state.db)
        .await?;
    let (id, sync_epoch) = sqlx::query_as("SELECT server_id, epoch FROM sync_counter WHERE id = 1")
        .fetch_one(&state.db)
        .await?;
    Ok(Json(SystemInfo {
        name: "Codex Culinarium Server",
        version: env!("CARGO_PKG_VERSION"),
        setup_required: users == 0,
        id,
        sync_epoch,
    }))
}

#[derive(Deserialize)]
pub struct SetupRequest {
    username: String,
    password: String,
    #[serde(default)]
    display_name: String,
    #[serde(default)]
    device: String,
}

/// Legt den ersten Administrator an. Geht nur, solange es noch keinen Benutzer gibt.
pub async fn setup(
    State(state): State<AppState>,
    Json(req): Json<SetupRequest>,
) -> ApiResult<Json<Tokens>> {
    let username = auth::check_username(&req.username)?;
    auth::check_password_rules(&req.password)?;
    let hash = auth::hash_password(req.password).await?;
    let display = auth::display_name_or(&req.display_name, username)?;

    // Bedingtes INSERT, damit zwei gleichzeitige Einrichtungen nicht beide einen Admin anlegen.
    let id = sqlx::query_scalar::<_, i64>(
        "INSERT INTO users (username, display_name, password_hash, is_admin, can_edit, created_at)
         SELECT ?, ?, ?, 1, 1, ? WHERE NOT EXISTS (SELECT 1 FROM users) RETURNING id",
    )
    .bind(username)
    .bind(display)
    .bind(hash)
    .bind(now())
    .fetch_optional(&state.db)
    .await?
    .ok_or(ApiError::new(StatusCode::CONFLICT, "already_set_up"))?;

    Ok(Json(
        auth::issue_session(&state.db, id, req.device.trim()).await?,
    ))
}
