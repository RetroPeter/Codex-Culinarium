//! Rezeptfotos: werden beim Speichern verkleinert und als JPEG unter einem zufälligen Namen
//! abgelegt (`<name>.jpg` groß, `<name>_t.jpg` klein für Listen). Der Name ist nicht zu erraten,
//! deshalb liefert `/images/…` die Fotos ohne Anmeldung aus und Geräte dürfen sie lange behalten.

use crate::error::{ApiError, ApiResult};
use crate::state::AppState;
use axum::Router;
use axum::http::{HeaderValue, header};
use base64::Engine;
use image::{DynamicImage, ImageFormat, ImageReader};
use rand::RngCore;
use std::io::Cursor;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};
use tower_http::services::ServeDir;
use tower_http::set_header::SetResponseHeaderLayer;

/// Größtes angenommenes Foto (Handykameras liefern bis etwa 15 MB)
pub const MAX_UPLOAD: usize = 25 * 1024 * 1024;
const LARGE: u32 = 1600;
const THUMB: u32 = 480;
/// Größte Pixelzahl beim Entpacken; schützt vor „Bildbomben“
const MAX_PIXELS: u64 = 60_000_000;
/// So lange bleiben nicht mehr benutzte Fotos liegen (ältere Sicherungen brauchen sie noch)
const KEEP_UNUSED: Duration = Duration::from_secs(14 * 24 * 3600);

/// Nur Namen, wie dieser Server sie vergibt: 22 Zeichen URL-sicheres Base64
pub fn valid_name(name: &str) -> bool {
    name.len() == 22
        && name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

fn new_name() -> String {
    let mut bytes = [0u8; 16];
    rand::thread_rng().fill_bytes(&mut bytes);
    base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(bytes)
}

fn paths(dir: &Path, name: &str) -> (PathBuf, PathBuf) {
    (
        dir.join(format!("{name}.jpg")),
        dir.join(format!("{name}_t.jpg")),
    )
}

pub fn exists(dir: &Path, name: &str) -> bool {
    valid_name(name) && paths(dir, name).0.is_file()
}

fn decode(bytes: &[u8]) -> ApiResult<DynamicImage> {
    let reader = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|_| ApiError::bad_request("invalid_image"))?;
    match reader.format() {
        Some(ImageFormat::Jpeg | ImageFormat::Png | ImageFormat::WebP | ImageFormat::Gif) => {}
        _ => return Err(ApiError::bad_request("invalid_image")),
    }
    let (w, h) = reader
        .into_dimensions()
        .map_err(|_| ApiError::bad_request("invalid_image"))?;
    if u64::from(w) * u64::from(h) > MAX_PIXELS || w == 0 || h == 0 {
        return Err(ApiError::bad_request("invalid_image"));
    }
    let mut reader = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|_| ApiError::bad_request("invalid_image"))?;
    reader.no_limits();
    let img = reader
        .decode()
        .map_err(|_| ApiError::bad_request("invalid_image"))?;
    Ok(apply_orientation(img, bytes))
}

/// Handyfotos stehen oft nur laut EXIF-Angabe richtig herum
fn apply_orientation(img: DynamicImage, bytes: &[u8]) -> DynamicImage {
    let mut decoder = match image::codecs::jpeg::JpegDecoder::new(Cursor::new(bytes)) {
        Ok(d) => d,
        Err(_) => return img,
    };
    use image::ImageDecoder;
    let orientation = decoder
        .orientation()
        .unwrap_or(image::metadata::Orientation::NoTransforms);
    let mut img = img;
    img.apply_orientation(orientation);
    img
}

fn encode(img: &DynamicImage, max: u32, quality: u8) -> ApiResult<Vec<u8>> {
    let small = if img.width() > max || img.height() > max {
        img.resize(max, max, image::imageops::FilterType::Lanczos3)
    } else {
        img.clone()
    };
    let rgb = small.to_rgb8();
    let mut out = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, quality)
        .encode_image(&rgb)
        .map_err(|_| ApiError::INTERNAL)?;
    Ok(out)
}

/// Speichert ein Foto (beliebiges gängiges Format) und liefert seinen Namen.
pub async fn store(dir: &Path, bytes: Vec<u8>) -> ApiResult<String> {
    let name = new_name();
    store_as(dir, &name, bytes).await?;
    Ok(name)
}

/// Speichert ein Foto unter einem vorgegebenen (geprüften) Namen.
pub async fn store_as(dir: &Path, name: &str, bytes: Vec<u8>) -> ApiResult<()> {
    if !valid_name(name) {
        return Err(ApiError::bad_request("invalid_image"));
    }
    if bytes.len() > MAX_UPLOAD {
        return Err(ApiError::new(
            axum::http::StatusCode::PAYLOAD_TOO_LARGE,
            "too_large",
        ));
    }
    let (large, thumb) = tokio::task::spawn_blocking(move || {
        let img = decode(&bytes)?;
        Ok::<_, ApiError>((encode(&img, LARGE, 85)?, encode(&img, THUMB, 80)?))
    })
    .await
    .map_err(|_| ApiError::INTERNAL)??;
    let (lp, tp) = paths(dir, name);
    write_atomic(&tp, &thumb).await?;
    write_atomic(&lp, &large).await?;
    Ok(())
}

async fn write_atomic(path: &Path, data: &[u8]) -> std::io::Result<()> {
    let part = path.with_extension("part");
    tokio::fs::write(&part, data).await?;
    tokio::fs::rename(&part, path).await
}

/// Auslieferung unter `/images/<name>.jpg`; die Namen ändern sich nie, also darf man sie behalten.
pub fn service(dir: &Path) -> Router<AppState> {
    Router::new()
        .fallback_service(ServeDir::new(dir))
        .layer(SetResponseHeaderLayer::overriding(
            header::CACHE_CONTROL,
            HeaderValue::from_static("public, max-age=31536000, immutable"),
        ))
}

/// Räumt Fotos weg, die kein Rezept mehr benutzt und die älter als 14 Tage sind.
pub async fn sweep(state: &AppState) {
    let used: std::collections::HashSet<String> = match sqlx::query_scalar::<_, String>(
        "SELECT image FROM recipes WHERE image IS NOT NULL
             UNION SELECT j.value FROM recipes r, json_each(r.photos) j",
    )
    .fetch_all(&state.db)
    .await
    {
        Ok(v) => v.into_iter().collect(),
        Err(e) => {
            tracing::warn!("Fotos aufräumen: {e}");
            return;
        }
    };
    let dir = state.cfg.images_dir();
    let Ok(entries) = std::fs::read_dir(&dir) else {
        return;
    };
    let now = SystemTime::now();
    let mut removed = 0;
    for entry in entries.flatten() {
        let file = entry.file_name().to_string_lossy().into_owned();
        let stem = file
            .strip_suffix("_t.jpg")
            .or_else(|| file.strip_suffix(".jpg"))
            .or_else(|| file.strip_suffix(".part"))
            .unwrap_or(&file);
        if used.contains(stem) {
            continue;
        }
        let old = entry
            .metadata()
            .and_then(|m| m.modified())
            .ok()
            .and_then(|t| now.duration_since(t).ok())
            .is_some_and(|age| age > KEEP_UNUSED);
        if old && std::fs::remove_file(entry.path()).is_ok() {
            removed += 1;
        }
    }
    if removed > 0 {
        tracing::info!("{removed} nicht mehr benutzte Fotodateien entfernt");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names() {
        let n = new_name();
        assert!(valid_name(&n));
        assert!(!valid_name("../../etc/passwd"));
        assert!(!valid_name("abc"));
        assert!(!valid_name("aaaaaaaaaaaaaaaaaaaa/a"));
    }

    #[tokio::test]
    async fn stores_and_shrinks() {
        let dir = tempfile::tempdir().unwrap();
        let img = DynamicImage::new_rgb8(3000, 2000);
        let mut png = Vec::new();
        img.write_to(&mut Cursor::new(&mut png), ImageFormat::Png)
            .unwrap();
        let name = store(dir.path(), png).await.unwrap();
        let (l, t) = paths(dir.path(), &name);
        let large = image::open(l).unwrap();
        assert_eq!(large.width(), LARGE);
        assert_eq!(image::open(t).unwrap().width(), THUMB);
        assert!(store(dir.path(), b"kein bild".to_vec()).await.is_err());
    }
}
