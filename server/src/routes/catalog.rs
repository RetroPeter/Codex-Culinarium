//! Reihenfolge der Kategorien; angelegt werden sie mit den Rezepten.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::routes::admin::audit;
use crate::state::AppState;
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::Serialize;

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
