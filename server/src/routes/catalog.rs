//! Kategorien: anlegen, umbenennen, löschen und ordnen.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::recipes::{category_id, one_line};
use crate::routes::admin::audit;
use crate::state::AppState;
use crate::sync::{next_seq, write_tx};
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};

#[derive(Serialize, sqlx::FromRow)]
pub struct Category {
    id: i64,
    name: String,
}

pub async fn categories(
    State(state): State<AppState>,
    _: CurrentUser,
) -> ApiResult<Json<Vec<Category>>> {
    Ok(Json(
        sqlx::query_as("SELECT id, name FROM categories ORDER BY position, name COLLATE NOCASE")
            .fetch_all(&state.db)
            .await?,
    ))
}

/// Nur `to`: anlegen. Nur `from`: löschen. Beides: umbenennen, gibt es `to` schon, zusammenführen.
#[derive(Deserialize)]
pub struct CategoryChange {
    from: Option<String>,
    to: Option<String>,
}

/// Änderung vom Gerät. Betroffene Rezepte gelten als geändert, damit alle Geräte sie abholen.
pub async fn change_category(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(c): Json<CategoryChange>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let to = c.to.as_deref().map(str::trim);
    if to.is_some_and(|t| t.is_empty() || one_line(t, 60)) || (to.is_none() && c.from.is_none()) {
        return Err(ApiError::bad_request("invalid_category"));
    }
    let mut tx = write_tx(&state.db).await?;
    let old: Option<(i64, i64)> =
        sqlx::query_as("SELECT id, position FROM categories WHERE name = ?")
            .bind(&c.from)
            .fetch_optional(&mut *tx)
            .await?;
    let new: Option<i64> = sqlx::query_scalar("SELECT id FROM categories WHERE name = ?")
        .bind(to)
        .fetch_optional(&mut *tx)
        .await?;
    if let Some((old, position)) = old {
        // Gibt es den neuen Namen noch nicht (oder nur anders geschrieben), behält die Kategorie ihre ID
        let target = if to.is_some() {
            new.or(Some(old))
        } else {
            None
        };
        let seq = next_seq(&mut tx).await?;
        sqlx::query(
            "UPDATE recipes SET category_id = ?, version = version + 1, seq = ? WHERE category_id = ?",
        )
        .bind(target)
        .bind(seq)
        .bind(old)
        .execute(&mut *tx)
        .await?;
        if target == Some(old) {
            sqlx::query("UPDATE categories SET name = ? WHERE id = ?")
                .bind(to)
                .bind(old)
                .execute(&mut *tx)
                .await?;
        } else {
            sqlx::query("DELETE FROM categories WHERE id = ?")
                .bind(old)
                .execute(&mut *tx)
                .await?;
            sqlx::query("UPDATE categories SET position = MIN(position, ?) WHERE id = ?")
                .bind(position)
                .bind(target)
                .execute(&mut *tx)
                .await?;
        }
    } else {
        category_id(&mut tx, to).await?;
    }
    tx.commit().await?;
    let detail = format!(
        "{} → {}",
        c.from.as_deref().unwrap_or("–"),
        to.unwrap_or("–")
    );
    audit(&state.db, user.id, "category_changed", detail).await;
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
