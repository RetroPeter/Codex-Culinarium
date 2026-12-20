//! Abgleich mit den Apps. Die Apps arbeiten mit eigener Datenhaltung und auch ganz ohne Server;
//! sind sie wieder im Heimnetz, schicken sie ihre Änderungen und holen alles Neue.
//!
//! - Jede Änderung bekommt eine fortlaufende Nummer (`seq`). Ein Gerät fragt „alles seit Nummer N“.
//! - Rezepte tragen eine Version. Ein Gerät schickt die Fassung mit, auf der seine Änderung
//!   beruht; hat sich das Rezept inzwischen auf dem Server geändert, antwortet er mit einem
//!   Konflikt und der Serverfassung, und die App fragt den Benutzer.
//! - Wochenplan und Persönliches (Favorit, Bewertung …): die zuletzt geänderte Fassung gilt.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::recipes::{self, Detail, RecipeInput};
use crate::routes::admin::audit;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sqlx::SqliteConnection;

/// Nächste Änderungsnummer (innerhalb der laufenden Transaktion)
pub async fn next_seq(tx: &mut SqliteConnection) -> sqlx::Result<i64> {
    sqlx::query_scalar("UPDATE sync_counter SET value = value + 1 WHERE id = 1 RETURNING value")
        .fetch_one(&mut *tx)
        .await
}

/// Neue eindeutige Kennung (128 Bit, hexadezimal)
pub fn new_uid() -> String {
    let mut b = [0u8; 16];
    rand::thread_rng().fill_bytes(&mut b);
    b.iter().map(|x| format!("{x:02x}")).collect()
}

/// Kennungen der Geräte: 8 bis 64 Zeichen aus Buchstaben, Ziffern, `-` und `_`
pub fn valid_uid(uid: &str) -> bool {
    (8..=64).contains(&uid.len())
        && uid
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

/// Rezept als geändert markieren (neue Version, neue Änderungsnummer), z. B. nach dem
/// Umbenennen seiner Kategorie oder eines Schlagworts.
pub async fn touch_recipe(tx: &mut SqliteConnection, id: i64) -> sqlx::Result<()> {
    let seq = next_seq(tx).await?;
    sqlx::query("UPDATE recipes SET version = version + 1, seq = ?, updated_at = ? WHERE id = ?")
        .bind(seq)
        .bind(crate::now())
        .bind(id)
        .execute(&mut *tx)
        .await?;
    Ok(())
}

pub async fn tombstone(tx: &mut SqliteConnection, kind: &str, uid: &str) -> sqlx::Result<()> {
    let seq = next_seq(tx).await?;
    sqlx::query(
        "INSERT INTO tombstones (kind, uid, seq) VALUES (?, ?, ?)
         ON CONFLICT(kind, uid) DO UPDATE SET seq = excluded.seq",
    )
    .bind(kind)
    .bind(uid)
    .bind(seq)
    .execute(&mut *tx)
    .await?;
    Ok(())
}

#[derive(Deserialize)]
pub struct Since {
    #[serde(default)]
    since: i64,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct PlanSync {
    uid: String,
    day: String,
    meal: String,
    recipe_uid: Option<String>,
    note: String,
    servings: Option<f64>,
    position: i64,
    updated_at: i64,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct MarkSync {
    recipe_uid: String,
    favorite: bool,
    want_to_cook: bool,
    rating: Option<i64>,
    cooked_count: i64,
    last_cooked: Option<i64>,
    updated_at: i64,
}

#[derive(Serialize, sqlx::FromRow)]
pub struct CategorySync {
    name: String,
    position: i64,
}

#[derive(Serialize)]
pub struct Changes {
    /// Stand des Servers; beim nächsten Mal als `since` mitschicken
    seq: i64,
    recipes: Vec<Detail>,
    deleted_recipes: Vec<String>,
    plan: Vec<PlanSync>,
    deleted_plan: Vec<String>,
    marks: Vec<MarkSync>,
    /// Immer vollständig (wenige Einträge): Reihenfolge der Kategorien
    categories: Vec<CategorySync>,
}

/// Alles, was sich seit `since` geändert hat.
pub async fn changes(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<Since>,
) -> ApiResult<Json<Changes>> {
    // In einer Lesetransaktion, damit Stand und Inhalt zusammenpassen
    let mut tx = state.db.begin().await?;
    let seq: i64 = sqlx::query_scalar("SELECT value FROM sync_counter WHERE id = 1")
        .fetch_one(&mut *tx)
        .await?;
    let ids: Vec<i64> = sqlx::query_scalar("SELECT id FROM recipes WHERE seq > ? ORDER BY id")
        .bind(q.since)
        .fetch_all(&mut *tx)
        .await?;
    let deleted_recipes =
        sqlx::query_scalar("SELECT uid FROM tombstones WHERE kind = 'recipe' AND seq > ?")
            .bind(q.since)
            .fetch_all(&mut *tx)
            .await?;
    let plan = sqlx::query_as(
        "SELECT m.uid, m.day, m.meal, r.uid AS recipe_uid, m.note, m.servings, m.position, m.updated_at
         FROM meal_plan m LEFT JOIN recipes r ON r.id = m.recipe_id WHERE m.seq > ?",
    )
    .bind(q.since)
    .fetch_all(&mut *tx)
    .await?;
    let deleted_plan =
        sqlx::query_scalar("SELECT uid FROM tombstones WHERE kind = 'plan' AND seq > ?")
            .bind(q.since)
            .fetch_all(&mut *tx)
            .await?;
    let marks = sqlx::query_as(
        "SELECT r.uid AS recipe_uid, u.favorite, u.want_to_cook, u.rating, u.cooked_count, u.last_cooked, u.updated_at
         FROM user_recipes u JOIN recipes r ON r.id = u.recipe_id WHERE u.user_id = ? AND u.seq > ?",
    )
    .bind(user.id)
    .bind(q.since)
    .fetch_all(&mut *tx)
    .await?;
    let categories =
        sqlx::query_as("SELECT name, position FROM categories ORDER BY position, name")
            .fetch_all(&mut *tx)
            .await?;
    tx.commit().await?;
    let mut recipes = Vec::with_capacity(ids.len());
    for id in ids {
        recipes.push(recipes::load(&state.db, user.id, id).await?);
    }
    Ok(Json(Changes {
        seq,
        recipes,
        deleted_recipes,
        plan,
        deleted_plan,
        marks,
        categories,
    }))
}

#[derive(Deserialize)]
pub struct RecipePush {
    uid: String,
    /// Fassung, auf der die Änderung beruht; 0 = auf dem Gerät neu angelegt
    #[serde(default)]
    base_version: i64,
    /// Fehlt beim Löschen
    recipe: Option<RecipeInput>,
    /// Nach Rückfrage: die Fassung des Geräts gilt, egal was auf dem Server steht
    #[serde(default)]
    force: bool,
}

#[derive(Serialize)]
struct Pushed {
    version: i64,
    seq: i64,
}

/// Rezept vom Gerät übernehmen. 409 mit `server` (null = dort gelöscht), wenn sich das Rezept
/// inzwischen auf dem Server geändert hat.
pub async fn push_recipe(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(p): Json<RecipePush>,
) -> ApiResult<Response> {
    user.editor()?;
    if !valid_uid(&p.uid) {
        return Err(ApiError::bad_request("invalid_uid"));
    }
    let recipe = p
        .recipe
        .map(|r| r.validate(&state.cfg.images_dir()))
        .transpose()?;
    let current: Option<(i64, i64)> =
        sqlx::query_as("SELECT id, version FROM recipes WHERE uid = ?")
            .bind(&p.uid)
            .fetch_optional(&state.db)
            .await?;
    let conflict = |server: Option<Detail>| {
        (
            StatusCode::CONFLICT,
            Json(serde_json::json!({ "code": "conflict", "server": server })),
        )
            .into_response()
    };
    match (current, recipe) {
        // Neu auf dem Gerät, oder auf dem Server gelöscht
        (None, Some(r)) => {
            let deleted: Option<i64> =
                sqlx::query_scalar("SELECT seq FROM tombstones WHERE kind = 'recipe' AND uid = ?")
                    .bind(&p.uid)
                    .fetch_optional(&state.db)
                    .await?;
            if deleted.is_some() && p.base_version > 0 && !p.force {
                return Ok(conflict(None));
            }
            let id = recipes::insert(&state.db, Some(user.id), &r, &p.uid).await?;
            sqlx::query("DELETE FROM tombstones WHERE kind = 'recipe' AND uid = ?")
                .bind(&p.uid)
                .execute(&state.db)
                .await?;
            audit(&state.db, user.id, "recipe_created", &r.name).await;
            let (version, seq): (i64, i64) =
                sqlx::query_as("SELECT version, seq FROM recipes WHERE id = ?")
                    .bind(id)
                    .fetch_one(&state.db)
                    .await?;
            Ok(Json(Pushed { version, seq }).into_response())
        }
        (None, None) => Ok(StatusCode::NO_CONTENT.into_response()),
        (Some((id, version)), r) => {
            if version != p.base_version && !p.force {
                return Ok(conflict(Some(recipes::load(&state.db, user.id, id).await?)));
            }
            match r {
                Some(r) => {
                    recipes::replace(&state.db, id, &r).await?;
                    audit(&state.db, user.id, "recipe_changed", &r.name).await;
                    let (version, seq): (i64, i64) =
                        sqlx::query_as("SELECT version, seq FROM recipes WHERE id = ?")
                            .bind(id)
                            .fetch_one(&state.db)
                            .await?;
                    Ok(Json(Pushed { version, seq }).into_response())
                }
                None => {
                    let name = recipes::remove(&state.db, id).await?;
                    audit(&state.db, user.id, "recipe_deleted", name).await;
                    Ok(StatusCode::NO_CONTENT.into_response())
                }
            }
        }
    }
}

#[derive(Deserialize)]
pub struct PlanPush {
    uid: String,
    /// Fehlt beim Löschen
    entry: Option<PlanInput>,
}

#[derive(Deserialize)]
pub struct PlanInput {
    day: String,
    meal: String,
    recipe_uid: Option<String>,
    #[serde(default)]
    note: String,
    servings: Option<f64>,
    #[serde(default)]
    position: i64,
    #[serde(default)]
    updated_at: i64,
}

/// Wochenplan-Eintrag vom Gerät; die neuere Fassung gilt.
pub async fn push_plan(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(p): Json<PlanPush>,
) -> ApiResult<StatusCode> {
    if !valid_uid(&p.uid) {
        return Err(ApiError::bad_request("invalid_uid"));
    }
    let mut tx = state.db.begin().await?;
    let existing: Option<i64> =
        sqlx::query_scalar("SELECT updated_at FROM meal_plan WHERE uid = ?")
            .bind(&p.uid)
            .fetch_optional(&mut *tx)
            .await?;
    match p.entry {
        None => {
            if existing.is_some() {
                sqlx::query("DELETE FROM meal_plan WHERE uid = ?")
                    .bind(&p.uid)
                    .execute(&mut *tx)
                    .await?;
                tombstone(&mut tx, "plan", &p.uid).await?;
            }
        }
        Some(e) => {
            crate::routes::mealplan::check_fields(&e.day, &e.meal, &e.note, e.servings)?;
            if existing.is_some_and(|t| t > e.updated_at) {
                // Server hat Neueres; das Gerät bekommt es beim nächsten Abholen
                return Ok(StatusCode::NO_CONTENT);
            }
            let recipe_id: Option<i64> = match &e.recipe_uid {
                Some(uid) => Some(
                    sqlx::query_scalar("SELECT id FROM recipes WHERE uid = ?")
                        .bind(uid)
                        .fetch_optional(&mut *tx)
                        .await?
                        .ok_or(ApiError::not_found("recipe_not_found"))?,
                ),
                None => None,
            };
            if recipe_id.is_none() && e.note.trim().is_empty() {
                return Err(ApiError::bad_request("invalid_entry"));
            }
            let seq = next_seq(&mut tx).await?;
            sqlx::query(
                "INSERT INTO meal_plan (uid, day, meal, recipe_id, note, servings, position, created_by, created_at, updated_at, seq)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                 ON CONFLICT(uid) DO UPDATE SET day = excluded.day, meal = excluded.meal, recipe_id = excluded.recipe_id,
                   note = excluded.note, servings = excluded.servings, position = excluded.position,
                   updated_at = excluded.updated_at, seq = excluded.seq",
            )
            .bind(&p.uid)
            .bind(&e.day)
            .bind(&e.meal)
            .bind(recipe_id)
            .bind(e.note.trim())
            .bind(e.servings)
            .bind(e.position)
            .bind(user.id)
            .bind(crate::now())
            .bind(e.updated_at.max(1))
            .bind(seq)
            .execute(&mut *tx)
            .await?;
            sqlx::query("DELETE FROM tombstones WHERE kind = 'plan' AND uid = ?")
                .bind(&p.uid)
                .execute(&mut *tx)
                .await?;
        }
    }
    tx.commit().await?;
    audit(&state.db, user.id, "mealplan_synced", &p.uid).await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct MarkPush {
    recipe_uid: String,
    favorite: bool,
    want_to_cook: bool,
    rating: Option<i64>,
    cooked_count: i64,
    last_cooked: Option<i64>,
    updated_at: i64,
}

/// Favorit, Bewertung, „gekocht“ vom Gerät; die neuere Fassung gilt.
pub async fn push_mark(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(m): Json<MarkPush>,
) -> ApiResult<StatusCode> {
    if m.rating.is_some_and(|r| !(1..=5).contains(&r)) || !(0..=100_000).contains(&m.cooked_count) {
        return Err(ApiError::bad_request("invalid_mark"));
    }
    let mut tx = state.db.begin().await?;
    let recipe: i64 = sqlx::query_scalar("SELECT id FROM recipes WHERE uid = ?")
        .bind(&m.recipe_uid)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(ApiError::not_found("recipe_not_found"))?;
    let seq = next_seq(&mut tx).await?;
    sqlx::query(
        "INSERT INTO user_recipes (user_id, recipe_id, favorite, want_to_cook, rating, cooked_count, last_cooked, updated_at, seq)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(user_id, recipe_id) DO UPDATE SET favorite = excluded.favorite, want_to_cook = excluded.want_to_cook,
           rating = excluded.rating, cooked_count = excluded.cooked_count, last_cooked = excluded.last_cooked,
           updated_at = excluded.updated_at, seq = excluded.seq
         WHERE excluded.updated_at >= user_recipes.updated_at",
    )
    .bind(user.id)
    .bind(recipe)
    .bind(m.favorite)
    .bind(m.want_to_cook)
    .bind(m.rating)
    .bind(m.cooked_count)
    .bind(m.last_cooked)
    .bind(m.updated_at)
    .bind(seq)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Foto mit dem Namen, den das Gerät vergeben hat (offline aufgenommen)
pub async fn put_image(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(name): Path<String>,
    body: axum::body::Bytes,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let name = name.strip_suffix(".jpg").unwrap_or(&name);
    if !crate::images::valid_name(name) {
        return Err(ApiError::bad_request("invalid_image"));
    }
    if crate::images::exists(&state.cfg.images_dir(), name) {
        return Ok(StatusCode::NO_CONTENT);
    }
    crate::images::store_as(&state.cfg.images_dir(), name, body.to_vec()).await?;
    Ok(StatusCode::CREATED)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uids() {
        assert!(valid_uid(&new_uid()));
        assert!(valid_uid("3f2a-9c_1b7e"));
        assert!(!valid_uid("kurz"));
        assert!(!valid_uid("../../etc/passwd"));
    }
}
