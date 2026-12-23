//! Einkaufen über GoodsList: der Server reicht die Zutaten an die eingestellte Liste weiter.
//! So kennen die Apps weder Adresse noch Listencode, und der Browser braucht keine Freigabe
//! für einen fremden Server.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::netguard::http_allowed;
use crate::routes::admin::valid_http_url;
use crate::state::AppState;
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use std::error::Error;
use std::time::Duration;

/// Grenzen von GoodsList
const MAX_TEXT: usize = 200;
const MAX_AMOUNT: usize = 20;
const MAX_AUTHOR: usize = 40;
const MAX_ITEMS: usize = 100;

struct Target {
    base: String,
    code: String,
}

/// So lange darf https beim Ausprobieren schweigen
const PROBE_TIME: Duration = Duration::from_secs(4);

/// Prüft eine eingegebene GoodsList-Adresse. Ohne http(s):// erst https, dann http (nur lokal).
/// Ein ungültiges Zertifikat ist nie ein Grund für http. Meldet sich dort etwas anderes als
/// GoodsList, wird die Adresse abgelehnt; antwortet niemand, gilt sie trotzdem.
pub async fn find_server(state: &AppState, raw: &str) -> ApiResult<String> {
    let t = raw.trim().trim_end_matches('/');
    if t.is_empty() {
        return Ok(String::new());
    }
    let mut candidates = if t.contains("://") {
        vec![t.to_owned()]
    } else {
        vec![format!("https://{t}"), format!("http://{t}")]
    };
    if !valid_http_url(&candidates[0]) {
        return Err(ApiError::bad_request("invalid_url"));
    }
    candidates.retain(|url| http_allowed(url));
    let Some(fallback) = candidates.last().cloned() else {
        return Err(ApiError::bad_request("https_required"));
    };
    let mut foreign = None;
    for url in candidates {
        match require_goodslist(state, &url).await {
            Ok(()) => return Ok(url),
            Err(e) if e.code == "goodslist_unreachable" => {}
            Err(e) if e.code == "wrong_goodslist" => foreign = Some(e),
            Err(e) => return Err(e),
        }
    }
    foreign.map_or(Ok(fallback), Err)
}

/// Läuft unter der Adresse wirklich GoodsList? Fragt ohne Listencode, damit der nie an einen
/// fremden Server geht.
async fn require_goodslist(state: &AppState, base: &str) -> ApiResult<()> {
    let wrong = || ApiError::bad_request("wrong_goodslist");
    let res = state
        .http
        .get(format!("{base}/info"))
        .timeout(PROBE_TIME)
        .send()
        .await
        .map_err(|e| {
            if untrusted_certificate(&e) {
                ApiError::bad_request("certificate_untrusted")
            } else {
                unreachable()
            }
        })?;
    match res.status().as_u16() {
        200 => {}
        // Auch ein echter GoodsList-Server (oder sein Proxy) kann gerade so antworten
        403 | 429 | 500.. => return Err(unreachable()),
        _ => return Err(wrong()),
    }
    let info: serde_json::Value = res.json().await.map_err(|e| {
        if e.is_decode() {
            wrong()
        } else {
            unreachable()
        }
    })?;
    if is_goodslist(&info) {
        Ok(())
    } else {
        Err(wrong())
    }
}

/// Seit 1.5.6 nennt GoodsList seinen Namen; ältere Server verraten sich durch `words_hash`.
fn is_goodslist(info: &serde_json::Value) -> bool {
    match info.get("name") {
        Some(name) => name == "GoodsList",
        None => info["version"].is_string() && info["words_hash"].is_string(),
    }
}

fn untrusted_certificate(e: &reqwest::Error) -> bool {
    std::iter::successors(e.source(), |e| (*e).source())
        .any(|e| e.to_string().contains("certificate"))
}

/// GoodsList des Benutzers: Adresse und Liste aus seinen persönlichen Einstellungen
async fn target(state: &AppState, user: i64) -> ApiResult<Target> {
    let (url, code): (Option<String>, Option<String>) =
        sqlx::query_as("SELECT goodslist_url, goodslist_code FROM users WHERE id = ?")
            .bind(user)
            .fetch_one(&state.db)
            .await?;
    match (url, code) {
        // Vor 1.0.10 ließ sich auch eine http-Adresse im Internet speichern
        (Some(base), Some(_)) if !base.is_empty() && !http_allowed(&base) => {
            Err(ApiError::bad_request("https_required"))
        }
        (Some(base), Some(code)) if !base.is_empty() && !code.is_empty() => Ok(Target {
            base: base.trim_end_matches('/').to_owned(),
            code,
        }),
        _ => Err(ApiError::new(
            StatusCode::CONFLICT,
            "goodslist_not_configured",
        )),
    }
}

fn unreachable() -> ApiError {
    ApiError::new(StatusCode::BAD_GATEWAY, "goodslist_unreachable")
}

#[derive(Serialize)]
pub struct Status {
    configured: bool,
    /// Name der Liste laut GoodsList
    list_name: Option<String>,
}

pub async fn status(State(state): State<AppState>, user: CurrentUser) -> ApiResult<Json<Status>> {
    let t = match target(&state, user.id).await {
        Ok(t) => t,
        Err(e) if e.code == "goodslist_not_configured" => {
            return Ok(Json(Status {
                configured: false,
                list_name: None,
            }));
        }
        Err(e) => return Err(e),
    };
    require_goodslist(&state, &t.base).await?;
    let res = state
        .http
        .get(format!("{}/list", t.base))
        .header("X-GoodsList-List", &t.code)
        .send()
        .await
        .map_err(|_| unreachable())?;
    match res.status().as_u16() {
        200 => {}
        404 => {
            return Err(ApiError::new(
                StatusCode::BAD_GATEWAY,
                "goodslist_list_not_found",
            ));
        }
        _ => return Err(unreachable()),
    }
    let body: serde_json::Value = res.json().await.map_err(|_| unreachable())?;
    Ok(Json(Status {
        configured: true,
        list_name: body.get("name").and_then(|n| n.as_str()).map(str::to_owned),
    }))
}

#[derive(Deserialize)]
pub struct Item {
    text: String,
    #[serde(default)]
    amount: String,
}

#[derive(Deserialize)]
pub struct SendInput {
    items: Vec<Item>,
}

#[derive(Serialize, Default)]
pub struct Sent {
    added: usize,
    /// Stand schon offen auf der Liste
    skipped: usize,
}

fn cut(s: &str, max: usize) -> String {
    s.chars().take(max).collect()
}

/// Passt Text und Menge an die Grenzen von GoodsList an; eine zu lange Menge wandert in den Text.
fn shape(item: &Item) -> Option<(String, String)> {
    let text = item.text.split_whitespace().collect::<Vec<_>>().join(" ");
    let amount = item.amount.split_whitespace().collect::<Vec<_>>().join(" ");
    if text.is_empty() {
        return None;
    }
    if amount.chars().count() > MAX_AMOUNT {
        return Some((cut(&format!("{amount} {text}"), MAX_TEXT), String::new()));
    }
    Some((cut(&text, MAX_TEXT), amount))
}

pub async fn send(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(input): Json<SendInput>,
) -> ApiResult<Json<Sent>> {
    if input.items.is_empty() || input.items.len() > MAX_ITEMS {
        return Err(ApiError::bad_request("invalid_items"));
    }
    let t = target(&state, user.id).await?;
    require_goodslist(&state, &t.base).await?;
    let author: String = sqlx::query_scalar("SELECT goodslist_author FROM users WHERE id = ?")
        .bind(user.id)
        .fetch_one(&state.db)
        .await?;
    let author = cut(&author, MAX_AUTHOR);
    let mut sent = Sent::default();
    for item in &input.items {
        let Some((text, amount)) = shape(item) else {
            continue;
        };
        let mut body = serde_json::json!({ "text": text, "single": true, "author": author });
        if !amount.is_empty() {
            body["amount"] = serde_json::Value::String(amount);
        }
        let res = state
            .http
            .post(format!("{}/items", t.base))
            .header("X-GoodsList-List", &t.code)
            .json(&body)
            .send()
            .await
            .map_err(|_| unreachable())?;
        match res.status().as_u16() {
            200 | 201 => {
                let v: serde_json::Value = res.json().await.unwrap_or_default();
                let created = v
                    .get("created")
                    .and_then(|c| c.as_array())
                    .map_or(0, Vec::len);
                sent.added += created;
                sent.skipped += v
                    .get("skipped")
                    .and_then(serde_json::Value::as_u64)
                    .unwrap_or(0) as usize;
            }
            404 => {
                return Err(ApiError::new(
                    StatusCode::BAD_GATEWAY,
                    "goodslist_list_not_found",
                ));
            }
            429 => return Err(ApiError::new(StatusCode::BAD_GATEWAY, "goodslist_busy")),
            _ => return Err(unreachable()),
        }
    }
    Ok(Json(sent))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recognizes_goodslist() {
        let ok = |v| is_goodslist(&v);
        assert!(ok(serde_json::json!({"name": "GoodsList"})));
        assert!(ok(
            serde_json::json!({"version": "1.5.5", "words_hash": "ab"})
        ));
        for v in [
            serde_json::json!({"name": "Cartarium Server", "version": "1", "words_hash": "ab"}),
            serde_json::json!({"version": "1.5.5"}),
            serde_json::json!([]),
            serde_json::json!("GoodsList"),
        ] {
            assert!(!ok(v));
        }
    }

    #[test]
    fn shapes_items() {
        let i = |t: &str, a: &str| Item {
            text: t.into(),
            amount: a.into(),
        };
        assert_eq!(
            shape(&i(" Kürbis ", "1 kg")),
            Some(("Kürbis".into(), "1 kg".into()))
        );
        assert_eq!(shape(&i("  ", "1 kg")), None);
        let long = shape(&i("Mehl", "250 g (oder etwas mehr)")).unwrap();
        assert_eq!(long, ("250 g (oder etwas mehr) Mehl".into(), String::new()));
        assert_eq!(shape(&i(&"x".repeat(300), "")).unwrap().0.len(), MAX_TEXT);
    }
}
