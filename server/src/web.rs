//! Weboberfläche: der Web-Build der App, ausgeliefert vom Server selbst.

use axum::Router;
use axum::http::{HeaderValue, header};
use std::path::Path;
use tower_http::compression::CompressionLayer;
use tower_http::services::{ServeDir, ServeFile};
use tower_http::set_header::SetResponseHeaderLayer;

/// Nur eigene Inhalte laden und nur mit dem eigenen Server sprechen. WebAssembly braucht
/// `wasm-unsafe-eval`; Flutter setzt Stile direkt an Elemente, daher `unsafe-inline` nur für Stile.
/// Rezeptfotos kommen vom eigenen Server; beim Import holt der Server sie, nie der Browser.
const CSP: &str = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; \
img-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' blob:; worker-src 'self' blob:; \
frame-ancestors 'none'; base-uri 'self'; form-action 'self'";

/// Statische Dateien; unbekannte Pfade bekommen die Startseite (die App kümmert sich um die Adresse).
/// Alles wird vor Benutzung neu geprüft, damit nach einem Update keine alte Fassung hängen bleibt.
pub fn service(dir: &Path) -> Router {
    let files = ServeDir::new(dir).fallback(ServeFile::new(dir.join("index.html")));
    Router::new()
        .fallback_service(files)
        .layer(SetResponseHeaderLayer::overriding(
            header::CACHE_CONTROL,
            HeaderValue::from_static("no-cache"),
        ))
        .layer(SetResponseHeaderLayer::overriding(
            header::CONTENT_SECURITY_POLICY,
            HeaderValue::from_static(CSP),
        ))
        // Die App sind rund 12 MB (main.dart.js, canvaskit.wasm); gepackt etwa ein Drittel.
        .layer(CompressionLayer::new())
}
