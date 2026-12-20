//! Kategorien (mit eigener Reihenfolge) und Schlagwörter.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::routes::admin::audit;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};

/// Rezepte einer Kategorie als geändert markieren, damit die Geräte den neuen Namen holen
async fn touch_category(tx: &mut sqlx::SqliteConnection, id: i64) -> sqlx::Result<()> {
    let ids: Vec<i64> = sqlx::query_scalar("SELECT id FROM recipes WHERE category_id = ?")
        .bind(id)
        .fetch_all(&mut *tx)
        .await?;
    for r in ids {
        crate::sync::touch_recipe(tx, r).await?;
    }
    Ok(())
}

#[derive(Serialize, sqlx::FromRow)]
pub struct Category {
    id: i64,
    name: String,
    position: i64,
    recipes: i64,
}

pub async fn categories(
    State(state): State<AppState>,
    _: CurrentUser,
) -> ApiResult<Json<Vec<Category>>> {
    Ok(Json(
        sqlx::query_as(
            "SELECT c.id, c.name, c.position, (SELECT COUNT(*) FROM recipes r WHERE r.category_id = c.id) AS recipes
             FROM categories c ORDER BY c.position, c.name COLLATE NOCASE",
        )
        .fetch_all(&state.db)
        .await?,
    ))
}

#[derive(Deserialize)]
pub struct NameInput {
    name: String,
}

fn clean_name(raw: &str, max: usize) -> ApiResult<String> {
    let name = raw.trim();
    if name.is_empty() || name.chars().count() > max || name.chars().any(char::is_control) {
        return Err(ApiError::bad_request("invalid_name"));
    }
    Ok(name.to_owned())
}

pub async fn create_category(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<NameInput>,
) -> ApiResult<(StatusCode, Json<serde_json::Value>)> {
    user.editor()?;
    let name = clean_name(&req.name, 60)?;
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO categories (name, position) VALUES (?, (SELECT COALESCE(MAX(position), 0) + 1 FROM categories)) RETURNING id",
    )
    .bind(&name)
    .fetch_one(&state.db)
    .await?;
    audit(&state.db, user.id, "category_created", &name).await;
    Ok((StatusCode::CREATED, Json(serde_json::json!({ "id": id }))))
}

pub async fn rename_category(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<NameInput>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let name = clean_name(&req.name, 60)?;
    let mut tx = state.db.begin().await?;
    let done = sqlx::query("UPDATE categories SET name = ? WHERE id = ?")
        .bind(&name)
        .bind(id)
        .execute(&mut *tx)
        .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found("category_not_found"));
    }
    touch_category(&mut tx, id).await?;
    tx.commit().await?;
    audit(&state.db, user.id, "category_renamed", &name).await;
    Ok(StatusCode::NO_CONTENT)
}

/// Löschen: die Rezepte bleiben, nur ohne Kategorie.
pub async fn delete_category(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let mut tx = state.db.begin().await?;
    touch_category(&mut tx, id).await?;
    let name: String = sqlx::query_scalar("DELETE FROM categories WHERE id = ? RETURNING name")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(ApiError::not_found("category_not_found"))?;
    tx.commit().await?;
    audit(&state.db, user.id, "category_deleted", name).await;
    Ok(StatusCode::NO_CONTENT)
}

/// Neue Reihenfolge als Liste der IDs
pub async fn order_categories(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(ids): Json<Vec<i64>>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    if ids.len() > 1000 {
        return Err(ApiError::bad_request("invalid_order"));
    }
    let mut tx = state.db.begin().await?;
    for (pos, id) in ids.iter().enumerate() {
        sqlx::query("UPDATE categories SET position = ? WHERE id = ?")
            .bind(pos as i64 + 1)
            .bind(id)
            .execute(&mut *tx)
            .await?;
    }
    tx.commit().await?;
    audit(&state.db, user.id, "categories_ordered", "").await;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Serialize, sqlx::FromRow)]
pub struct Tag {
    id: i64,
    name: String,
    recipes: i64,
}

pub async fn tags(State(state): State<AppState>, _: CurrentUser) -> ApiResult<Json<Vec<Tag>>> {
    Ok(Json(
        sqlx::query_as(
            "SELECT t.id, t.name, COUNT(rt.recipe_id) AS recipes FROM tags t
             LEFT JOIN recipe_tags rt ON rt.tag_id = t.id GROUP BY t.id ORDER BY t.name COLLATE NOCASE",
        )
        .fetch_all(&state.db)
        .await?,
    ))
}

/// Umbenennen; gibt es den neuen Namen schon, werden beide zusammengeführt.
pub async fn rename_tag(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(req): Json<NameInput>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let name = clean_name(&req.name, 40)?;
    let mut tx = state.db.begin().await?;
    let existing: Option<i64> =
        sqlx::query_scalar("SELECT id FROM tags WHERE name = ? AND id != ?")
            .bind(&name)
            .bind(id)
            .fetch_optional(&mut *tx)
            .await?;
    let affected: Vec<i64> =
        sqlx::query_scalar("SELECT recipe_id FROM recipe_tags WHERE tag_id = ?")
            .bind(id)
            .fetch_all(&mut *tx)
            .await?;
    match existing {
        Some(target) => {
            sqlx::query("INSERT OR IGNORE INTO recipe_tags (recipe_id, tag_id) SELECT recipe_id, ? FROM recipe_tags WHERE tag_id = ?")
                .bind(target)
                .bind(id)
                .execute(&mut *tx)
                .await?;
            sqlx::query("DELETE FROM tags WHERE id = ?")
                .bind(id)
                .execute(&mut *tx)
                .await?;
        }
        None => {
            let done = sqlx::query("UPDATE tags SET name = ? WHERE id = ?")
                .bind(&name)
                .bind(id)
                .execute(&mut *tx)
                .await?;
            if done.rows_affected() == 0 {
                return Err(ApiError::not_found("tag_not_found"));
            }
        }
    }
    for recipe in affected {
        crate::recipes::index(&mut tx, recipe).await?;
        crate::sync::touch_recipe(&mut tx, recipe).await?;
    }
    tx.commit().await?;
    audit(&state.db, user.id, "tag_renamed", &name).await;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete_tag(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let mut tx = state.db.begin().await?;
    let affected: Vec<i64> =
        sqlx::query_scalar("SELECT recipe_id FROM recipe_tags WHERE tag_id = ?")
            .bind(id)
            .fetch_all(&mut *tx)
            .await?;
    let name: String = sqlx::query_scalar("DELETE FROM tags WHERE id = ? RETURNING name")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(ApiError::not_found("tag_not_found"))?;
    for recipe in affected {
        crate::recipes::index(&mut tx, recipe).await?;
        crate::sync::touch_recipe(&mut tx, recipe).await?;
    }
    tx.commit().await?;
    audit(&state.db, user.id, "tag_deleted", name).await;
    Ok(StatusCode::NO_CONTENT)
}
