//! Alle Rezepte als eine JSON-Datei sichern und wieder einlesen (auch auf einem anderen Server).

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::recipes::{RecipeInput, StepInput};
use crate::routes::admin::audit;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Query, State};
use axum::http::{HeaderValue, header};
use axum::response::{IntoResponse, Response};
use base64::Engine;
use serde::{Deserialize, Serialize};

pub const MAX_IMPORT: usize = 512 * 1024 * 1024;
const FORMAT: &str = "codex-culinarium";

#[derive(Serialize, Deserialize)]
pub struct ExportedRecipe {
    #[serde(flatten)]
    recipe: RecipeInput,
    /// Foto als Base64-JPEG
    #[serde(default, skip_serializing_if = "Option::is_none")]
    image_data: Option<String>,
    /// Weitere Fotos als Base64-JPEG
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    photos_data: Vec<String>,
}

#[derive(Serialize, Deserialize)]
pub struct Export {
    format: String,
    version: u32,
    exported_at: i64,
    recipes: Vec<ExportedRecipe>,
}

#[derive(Deserialize)]
pub struct ExportQuery {
    #[serde(default)]
    images: bool,
}

pub async fn export(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ExportQuery>,
) -> ApiResult<Response> {
    let ids: Vec<i64> = sqlx::query_scalar("SELECT id FROM recipes ORDER BY id")
        .fetch_all(&state.db)
        .await?;
    let mut recipes = Vec::with_capacity(ids.len());
    for id in ids {
        let detail = serde_json::to_value(crate::recipes::load(&state.db, user.id, id).await?)
            .map_err(|_| ApiError::INTERNAL)?;
        let mut recipe: RecipeInput =
            serde_json::from_value(detail).map_err(|_| ApiError::INTERNAL)?;
        let image_data = match (&recipe.image, q.images) {
            (Some(name), true) => {
                tokio::fs::read(state.cfg.images_dir().join(format!("{name}.jpg")))
                    .await
                    .ok()
                    .map(|b| base64::engine::general_purpose::STANDARD.encode(b))
            }
            _ => None,
        };
        let mut photos_data = Vec::new();
        if q.images {
            for name in &recipe.photos {
                if let Ok(b) =
                    tokio::fs::read(state.cfg.images_dir().join(format!("{name}.jpg"))).await
                {
                    photos_data.push(base64::engine::general_purpose::STANDARD.encode(b));
                }
            }
        }
        // Fotonamen gelten nur auf diesem Server
        recipe.image = None;
        recipe.photos.clear();
        recipes.push(ExportedRecipe {
            recipe,
            image_data,
            photos_data,
        });
    }
    let body = serde_json::to_vec(&Export {
        format: FORMAT.into(),
        version: 1,
        exported_at: crate::now(),
        recipes,
    })
    .map_err(|_| ApiError::INTERNAL)?;
    let mut res = body.into_response();
    let h = res.headers_mut();
    h.insert(
        header::CONTENT_TYPE,
        HeaderValue::from_static("application/json; charset=utf-8"),
    );
    h.insert(
        header::CONTENT_DISPOSITION,
        HeaderValue::from_static("attachment; filename=\"culinarium-rezepte.json\""),
    );
    Ok(res)
}

#[derive(Serialize)]
pub struct Imported {
    imported: usize,
    skipped: usize,
}

/// Liest eine Sicherung aus `GET /export` ein. Rezepte mit gleichem Namen bleiben unangetastet.
/// Auch eine Liste von schema.org-Rezepten (JSON-LD) wird verstanden.
pub async fn import(
    State(state): State<AppState>,
    user: CurrentUser,
    body: axum::body::Bytes,
) -> ApiResult<Json<Imported>> {
    user.editor()?;
    let value: serde_json::Value =
        serde_json::from_slice(&body).map_err(|_| ApiError::bad_request("invalid_file"))?;
    let entries: Vec<(RecipeInput, Option<String>, Vec<String>)> =
        if value.get("format").and_then(|f| f.as_str()) == Some(FORMAT) {
            let export: Export =
                serde_json::from_value(value).map_err(|_| ApiError::bad_request("invalid_file"))?;
            export
                .recipes
                .into_iter()
                .map(|e| (e.recipe, e.image_data, e.photos_data))
                .collect()
        } else {
            let list = match value {
                serde_json::Value::Array(a) => a,
                other => vec![other],
            };
            let found: Vec<_> = list
                .iter()
                .filter_map(crate::import::schema_recipe)
                .map(|r| (r, None, Vec::new()))
                .collect();
            if found.is_empty() {
                return Err(ApiError::bad_request("invalid_file"));
            }
            found
        };
    let mut existing: Vec<String> = sqlx::query_scalar("SELECT name FROM recipes")
        .fetch_all(&state.db)
        .await?;
    let mut result = Imported {
        imported: 0,
        skipped: 0,
    };
    for (mut recipe, image, photos) in entries {
        recipe.image = None;
        recipe.photos.clear();
        if existing
            .iter()
            .any(|n| n.eq_ignore_ascii_case(recipe.name.trim()))
        {
            result.skipped += 1;
            continue;
        }
        if let Some(data) = image
            && let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(data)
        {
            recipe.image = crate::images::store(&state.cfg.images_dir(), bytes)
                .await
                .ok();
        }
        for data in photos.into_iter().take(crate::recipes::MAX_PHOTOS) {
            if let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(data)
                && let Ok(name) = crate::images::store(&state.cfg.images_dir(), bytes).await
            {
                recipe.photos.push(name);
            }
        }
        // Timer, die eine andere Quelle nicht kennt, aus dem Text erkennen
        for step in &mut recipe.steps {
            if step.timer_seconds.is_none() {
                *step = StepInput::new(std::mem::take(&mut step.text));
            }
        }
        match recipe.validate(&state.cfg.images_dir()) {
            Ok(r) => {
                let mut tx = crate::sync::write_tx(&state.db).await?;
                crate::recipes::insert(&mut tx, user.id, &r, &crate::sync::new_uid()).await?;
                tx.commit().await?;
                result.imported += 1;
                // Auch ein zweites Rezept gleichen Namens in derselben Datei gilt als vorhanden
                existing.push(r.name);
            }
            Err(_) => result.skipped += 1,
        }
    }
    audit(
        &state.db,
        user.id,
        "recipes_imported",
        result.imported.to_string(),
    )
    .await;
    Ok(Json(result))
}
