pub mod auth;
pub mod backup;
pub mod config;
pub mod error;
pub mod images;
pub mod import;
pub mod netguard;
pub mod parse;
pub mod recipes;
pub mod routes;
pub mod state;
pub mod sync;
pub mod throttle;
pub mod web;

use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::http::{HeaderValue, header};
use axum::routing::{get, post, put};
use routes::{admin, catalog, mealplan, shopping, system, transfer, users};
use tower_http::set_header::SetResponseHeaderLayer;

pub fn now() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs() as i64)
}

pub fn app(state: state::AppState) -> Router {
    let api = Router::new()
        .route("/system", get(system::info))
        .route("/system/setup", post(system::setup))
        .route("/auth/login", post(auth::login))
        .route("/auth/refresh", post(auth::refresh))
        .route("/auth/logout", post(auth::logout))
        .route("/me", get(users::me).patch(users::update_me))
        .route("/me/password", put(users::change_password))
        .route(
            "/me/preferences",
            get(users::get_preferences).patch(users::patch_preferences),
        )
        .route("/users", get(users::list).post(users::create))
        .route(
            "/users/{id}",
            axum::routing::patch(users::update).delete(users::delete),
        )
        .route("/recipes", get(recipes::list).post(recipes::create))
        .route(
            "/recipes/{id}",
            get(recipes::get_one)
                .put(recipes::update)
                .delete(recipes::delete),
        )
        .route("/recipes/{id}/mine", put(recipes::put_mine))
        .route("/recipes/{id}/cooked", post(recipes::cooked))
        .route(
            "/images",
            post(recipes::upload_image).layer(DefaultBodyLimit::max(images::MAX_UPLOAD)),
        )
        .route(
            "/images/{name}",
            put(sync::put_image).layer(DefaultBodyLimit::max(images::MAX_UPLOAD)),
        )
        .route("/sync", get(sync::changes))
        .route("/sync/recipe", post(sync::push_recipe))
        .route("/sync/plan", post(sync::push_plan))
        .route("/sync/mark", post(sync::push_mark))
        .route("/import/url", post(recipes::import_url))
        .route(
            "/import/file",
            post(transfer::import).layer(DefaultBodyLimit::max(transfer::MAX_IMPORT)),
        )
        .route("/export", get(transfer::export))
        .route("/parse/ingredients", post(recipes::parse_ingredients))
        .route(
            "/categories",
            get(catalog::categories)
                .post(catalog::create_category)
                .put(catalog::order_categories),
        )
        .route(
            "/categories/{id}",
            axum::routing::patch(catalog::rename_category).delete(catalog::delete_category),
        )
        .route("/tags", get(catalog::tags))
        .route(
            "/tags/{id}",
            axum::routing::patch(catalog::rename_tag).delete(catalog::delete_tag),
        )
        .route("/mealplan", get(mealplan::list).post(mealplan::create))
        .route("/mealplan/ingredients", get(mealplan::ingredients))
        .route(
            "/mealplan/{id}",
            axum::routing::patch(mealplan::update).delete(mealplan::delete),
        )
        .route("/shopping", get(shopping::status).post(shopping::send))
        .route(
            "/settings",
            get(admin::get_settings).patch(admin::update_settings),
        )
        .route("/audit-log", get(admin::audit_log))
        .route("/backups", get(admin::backups).post(admin::create_backup))
        .route(
            "/backups/restore",
            axum::routing::delete(admin::cancel_restore),
        )
        .route("/backups/{name}/restore", post(admin::restore_backup))
        // Unbekannte Schnittstellen-Pfade sind ein Fehler, nicht die Weboberfläche
        .fallback(|| async { error::ApiError::not_found("not_found") });

    let web_dir = state.cfg.web_dir.clone();
    let images_dir = state.cfg.images_dir();
    Router::new()
        // Antworten mit Tokens und persönlichen Daten nirgends zwischenspeichern
        .nest(
            "/api/v1",
            api.layer(SetResponseHeaderLayer::if_not_present(
                header::CACHE_CONTROL,
                HeaderValue::from_static("no-store"),
            )),
        )
        .nest("/images", images::service(&images_dir))
        .fallback_service(web::service(&web_dir))
        .layer(axum::middleware::map_response(error::normalize_response))
        .layer(axum::middleware::from_fn_with_state(
            state.clone(),
            netguard::middleware,
        ))
        .layer(SetResponseHeaderLayer::if_not_present(
            header::X_CONTENT_TYPE_OPTIONS,
            HeaderValue::from_static("nosniff"),
        ))
        .layer(SetResponseHeaderLayer::if_not_present(
            header::X_FRAME_OPTIONS,
            HeaderValue::from_static("DENY"),
        ))
        .layer(SetResponseHeaderLayer::if_not_present(
            header::REFERRER_POLICY,
            HeaderValue::from_static("no-referrer"),
        ))
        .layer(tower_http::trace::TraceLayer::new_for_http())
        .with_state(state)
}
