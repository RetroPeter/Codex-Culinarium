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
use serde::{Deserialize, Serialize};
use sqlx::{Sqlite, SqliteConnection, SqlitePool, Transaction};

/// Transaktion, die von Anfang an als einzige schreibt: Zwischen Prüfen und Ändern kommt kein
/// anderes Gerät dazwischen.
pub async fn write_tx(db: &SqlitePool) -> sqlx::Result<Transaction<'static, Sqlite>> {
    db.begin_with("BEGIN IMMEDIATE").await
}

/// Nächste Änderungsnummer (innerhalb der laufenden Transaktion)
pub async fn next_seq(tx: &mut SqliteConnection) -> sqlx::Result<i64> {
    sqlx::query_scalar("UPDATE sync_counter SET value = value + 1 WHERE id = 1 RETURNING value")
        .fetch_one(&mut *tx)
        .await
}

/// Neue eindeutige Kennung (128 Bit, hexadezimal)
pub fn new_uid() -> String {
    let mut b = [0u8; 16];
    rand::fill(&mut b);
    b.iter().map(|x| format!("{x:02x}")).collect()
}

/// Kennungen der Geräte: 8 bis 64 Zeichen aus Buchstaben, Ziffern, `-` und `_`
pub fn valid_uid(uid: &str) -> bool {
    (8..=64).contains(&uid.len())
        && uid
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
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
        match recipes::load(&state.db, user.id, id).await {
            Ok(recipe) => recipes.push(recipe),
            // Gerade von einem anderen Gerät gelöscht: kommt beim nächsten Abgleich als gelöscht
            Err(e) if e.status == StatusCode::NOT_FOUND => {}
            Err(e) => return Err(e),
        }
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

/// Stand eines geschriebenen Rezepts
#[derive(Serialize)]
pub struct Pushed {
    pub version: i64,
    pub seq: i64,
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
    let conflict = |server: Option<Detail>| {
        (
            StatusCode::CONFLICT,
            Json(serde_json::json!({ "code": "conflict", "server": server })),
        )
            .into_response()
    };
    let mut tx = write_tx(&state.db).await?;
    let current: Option<(i64, i64)> =
        sqlx::query_as("SELECT id, version FROM recipes WHERE uid = ?")
            .bind(&p.uid)
            .fetch_optional(&mut *tx)
            .await?;
    let (pushed, action, name) = match (current, recipe) {
        (None, None) => return Ok(StatusCode::NO_CONTENT.into_response()),
        (Some((id, version)), _) if version != p.base_version && !p.force => {
            drop(tx);
            return Ok(conflict(Some(recipes::load(&state.db, user.id, id).await?)));
        }
        // Neu auf dem Gerät, oder auf dem Server gelöscht
        (None, Some(r)) => {
            let deleted = sqlx::query("DELETE FROM tombstones WHERE kind = 'recipe' AND uid = ?")
                .bind(&p.uid)
                .execute(&mut *tx)
                .await?
                .rows_affected()
                > 0;
            // Ohne commit bleibt die Löschmarke stehen
            if deleted && p.base_version > 0 && !p.force {
                return Ok(conflict(None));
            }
            let pushed = recipes::insert(&mut tx, user.id, &r, &p.uid).await?;
            (Some(pushed), "recipe_created", r.name)
        }
        (Some((id, _)), Some(r)) => {
            let pushed = recipes::replace(&mut tx, id, &r).await?;
            (Some(pushed), "recipe_changed", r.name)
        }
        (Some((id, _)), None) => (None, "recipe_deleted", recipes::remove(&mut tx, id).await?),
    };
    tx.commit().await?;
    audit(&state.db, user.id, action, name).await;
    Ok(match pushed {
        Some(p) => Json(p).into_response(),
        None => StatusCode::NO_CONTENT.into_response(),
    })
}

const MEALS: &[&str] = &["breakfast", "lunch", "dinner", "snack"];

/// „JJJJ-MM-TT“ mit plausiblen Werten
fn valid_day(d: &str) -> bool {
    let b = d.as_bytes();
    if b.len() != 10 || b[4] != b'-' || b[7] != b'-' {
        return false;
    }
    let num = |s: &str| s.parse::<u32>().ok();
    match (num(&d[0..4]), num(&d[5..7]), num(&d[8..10])) {
        (Some(y), Some(m), Some(day)) => {
            (2000..=2200).contains(&y) && (1..=12).contains(&m) && (1..=31).contains(&day)
        }
        _ => false,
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

impl PlanInput {
    fn check(&self) -> ApiResult<()> {
        let ok = valid_day(&self.day)
            && MEALS.contains(&self.meal.as_str())
            && self.note.chars().count() <= 300
            && !self.note.chars().any(char::is_control)
            && self.servings.is_none_or(|s| s > 0.0 && s <= 1000.0);
        if ok {
            Ok(())
        } else {
            Err(ApiError::bad_request("invalid_entry"))
        }
    }
}

/// Wochenplan-Eintrag vom Gerät; die neuere Fassung gilt.
pub async fn push_plan(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(p): Json<PlanPush>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    if !valid_uid(&p.uid) {
        return Err(ApiError::bad_request("invalid_uid"));
    }
    let mut tx = write_tx(&state.db).await?;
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
            e.check()?;
            // Höchstens die Uhr des Servers: Ein Gerät mit vorgehender Uhr hielte den Eintrag sonst fest
            let updated_at = e.updated_at.min(crate::now()).max(1);
            if existing.is_some_and(|t| t > updated_at) {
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
            .bind(updated_at)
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
    let mut tx = write_tx(&state.db).await?;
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
    // Höchstens die Uhr des Servers, wie beim Wochenplan
    .bind(m.updated_at.min(crate::now()))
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
    fn days() {
        assert!(valid_day("2026-12-20"));
        assert!(!valid_day("2026-13-01"));
        assert!(!valid_day("20-12-2026"));
        assert!(!valid_day("2026-12-2x"));
    }

    #[test]
    fn uids() {
        assert!(valid_uid(&new_uid()));
        assert!(valid_uid("3f2a-9c_1b7e"));
        assert!(!valid_uid("kurz"));
        assert!(!valid_uid("../../etc/passwd"));
    }
}
