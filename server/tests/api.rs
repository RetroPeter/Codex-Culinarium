//! Durchläuft die Schnittstelle wie die App: Einrichtung, Rezepte, Suche, Rechte, Wochenplan,
//! Import, Sicherung und GoodsList (gegen einen nachgebauten GoodsList-Server).

use axum::body::Body;
use axum::http::{Request, StatusCode, header};
use culinarium_server::{app, config::Config, state::AppState};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use std::sync::{Arc, Mutex};
use tower::ServiceExt;

struct Ctx {
    state: AppState,
    _dir: tempfile::TempDir,
}

async fn ctx_with(allow_private: bool) -> Ctx {
    let dir = tempfile::tempdir().unwrap();
    let cfg = Config {
        data_dir: dir.path().join("data"),
        web_dir: dir.path().join("web"),
        import_allow_private: allow_private,
        ..Config::default()
    };
    Ctx {
        state: AppState::open(cfg).await.unwrap(),
        _dir: dir,
    }
}

async fn raw(
    ctx: &Ctx,
    method: &str,
    uri: &str,
    token: Option<&str>,
    body: Body,
    ctype: &str,
) -> (StatusCode, Vec<u8>) {
    let mut req = Request::builder().method(method).uri(uri);
    if let Some(t) = token {
        req = req.header(header::AUTHORIZATION, format!("Bearer {t}"));
    }
    let req = req
        .header(header::CONTENT_TYPE, ctype)
        .extension(axum::extract::ConnectInfo(std::net::SocketAddr::from((
            [127, 0, 0, 1],
            9,
        ))))
        .body(body)
        .unwrap();
    let res = app(ctx.state.clone()).oneshot(req).await.unwrap();
    let status = res.status();
    (
        status,
        res.into_body().collect().await.unwrap().to_bytes().to_vec(),
    )
}

async fn call(
    ctx: &Ctx,
    method: &str,
    uri: &str,
    token: Option<&str>,
    body: Option<Value>,
) -> (StatusCode, Value) {
    let body = body.map_or_else(Body::empty, |b| Body::from(b.to_string()));
    let (s, bytes) = raw(ctx, method, uri, token, body, "application/json").await;
    (s, serde_json::from_slice(&bytes).unwrap_or(Value::Null))
}

async fn admin(ctx: &Ctx) -> String {
    let (s, v) = call(
        ctx,
        "POST",
        "/api/v1/system/setup",
        None,
        Some(json!({"username": "Peter", "password": "geheim123"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v["access_token"].as_str().unwrap().to_owned()
}

async fn user(ctx: &Ctx, admin: &str, name: &str, can_edit: bool) -> String {
    let (s, _) = call(
        ctx,
        "POST",
        "/api/v1/users",
        Some(admin),
        Some(json!({"username": name, "password": "passwort1", "can_edit": can_edit})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (_, v) = call(
        ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": name, "password": "passwort1"})),
    )
    .await;
    v["access_token"].as_str().unwrap().to_owned()
}

fn soup() -> Value {
    json!({
        "name": "Kürbissuppe mit Ingwer",
        "description": "Cremig und wärmend",
        "category": "Suppen",
        "servings": 4,
        "servings_unit": "Portionen",
        "prep_minutes": 15,
        "cook_minutes": 20,
        "nutrition": {"kcal": 210, "protein": 4.5, "fat": 9, "carbs": 27},
        "tags": ["vegan", "Herbst"],
        "ingredients": [
            {"amount": 1, "unit": "kg", "food": "Hokkaido-Kürbis"},
            {"amount": 30, "unit": "g", "food": "Ingwer", "note": "frisch"},
            {"amount": 1, "food": "Zwiebel"},
            {"amount": 200, "unit": "ml", "food": "Kokosmilch"},
            {"food": "Salz"}
        ],
        "steps": [
            {"text": "Zwiebel und Ingwer in Öl glasig dünsten."},
            {"text": "Kürbis dazugeben und 20 Minuten köcheln.", "timer_seconds": 1200}
        ]
    })
}

#[tokio::test]
async fn setup_login_and_rights() {
    let ctx = ctx_with(false).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    assert_eq!(v["setup_required"], true);
    assert_eq!(v["name"], "Codex Culinarium Server");
    let a = admin(&ctx).await;
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/system/setup",
        None,
        Some(json!({"username": "x", "password": "geheim123"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("already_set_up"))
    );
    let (s, _) = call(&ctx, "GET", "/api/v1/recipes", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // Leser ohne Bearbeitungsrecht: sieht alles, darf nichts ändern
    let reader = user(&ctx, &a, "oma", false).await;
    let (s, _) = call(&ctx, "POST", "/api/v1/recipes", Some(&reader), Some(soup())).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, r) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(soup())).await;
    assert_eq!(s, StatusCode::CREATED);
    let id = r["id"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/recipes/{id}"),
        Some(&reader),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/recipes/{id}"),
        Some(&reader),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    // Nur Admins verwalten Benutzer
    let (s, _) = call(&ctx, "GET", "/api/v1/users", Some(&reader), None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);

    // Falsches Passwort: Fehler, nach zehn Versuchen Sperre
    for _ in 0..10 {
        let (s, _) = call(
            &ctx,
            "POST",
            "/api/v1/auth/login",
            None,
            Some(json!({"username": "oma", "password": "falsch!!"})),
        )
        .await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/auth/login",
        None,
        Some(json!({"username": "oma", "password": "passwort1"})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("too_many_attempts"))
    );
}

#[tokio::test]
async fn recipes_search_and_personal_marks() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let (_, r) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(soup())).await;
    let id = r["id"].as_i64().unwrap();
    assert_eq!(r["category"], "Suppen");
    assert_eq!(r["ingredients"][1]["note"], "frisch");
    assert_eq!(r["ingredients"][4]["amount"], Value::Null);
    assert_eq!(r["steps"][1]["timer_seconds"], 1200);
    assert_eq!(r["tags"], json!(["Herbst", "vegan"]));
    assert_eq!(r["created_by"], "Peter");

    let mut dal = soup();
    dal["name"] = json!("Linsen-Dal");
    dal["category"] = json!("Indisch");
    dal["tags"] = json!(["vegan"]);
    dal["ingredients"] = json!([{"amount": 250, "unit": "g", "food": "rote Linsen"}]);
    let (s, d) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(dal)).await;
    assert_eq!(s, StatusCode::CREATED);
    let dal_id = d["id"].as_i64().unwrap();

    // Suche über Namen, Zutaten (mit Präfix und ohne Umlaut) und Schlagwörter
    for (q, n) in [
        ("kürbis", 1),
        ("ingw", 1),
        ("linsen", 1),
        ("vegan", 2),
        ("kurbis", 1),
        ("suppe ingwer", 1),
        ("gibtsnicht", 0),
        ("\"", 0),
        ("da", 1),
        ("%", 0),
    ] {
        let (s, v) = call(
            &ctx,
            "GET",
            &format!("/api/v1/recipes?q={}", urlencode(q)),
            Some(&a),
            None,
        )
        .await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(v.as_array().unwrap().len(), n, "Suche „{q}“");
    }
    let (_, v) = call(&ctx, "GET", "/api/v1/recipes?tag=Herbst", Some(&a), None).await;
    assert_eq!(v.as_array().unwrap().len(), 1);

    // Favorit, Will-ich-kochen, Bewertung, gekocht
    let (s, v) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/recipes/{id}/mine"),
        Some(&a),
        Some(json!({"favorite": true, "want_to_cook": true, "rating": 4})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        (v["favorite"].clone(), v["rating"].clone()),
        (json!(true), json!(4))
    );
    let (_, v) = call(&ctx, "GET", "/api/v1/recipes?filter=want", Some(&a), None).await;
    assert_eq!(v.as_array().unwrap().len(), 1);
    let (_, v) = call(
        &ctx,
        "POST",
        &format!("/api/v1/recipes/{id}/cooked"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(
        (v["cooked_count"].clone(), v["want_to_cook"].clone()),
        (json!(1), json!(false))
    );
    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/recipes/{id}/mine"),
        Some(&a),
        Some(json!({"rating": 9})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);

    // Ändern ersetzt Zutaten; Suche folgt
    let mut changed = soup();
    changed["ingredients"] = json!([{"amount": 2, "food": "Karotten"}]);
    let (s, _) = call(
        &ctx,
        "PUT",
        &format!("/api/v1/recipes/{id}"),
        Some(&a),
        Some(changed),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = call(&ctx, "GET", "/api/v1/recipes?q=karotte", Some(&a), None).await;
    assert_eq!(v.as_array().unwrap().len(), 1);
    let (_, v) = call(&ctx, "GET", "/api/v1/recipes?q=hokkaido", Some(&a), None).await;
    assert_eq!(v.as_array().unwrap().len(), 0);

    // Schlagwort umbenennen führt zusammen; Kategorien
    let (_, tags) = call(&ctx, "GET", "/api/v1/tags", Some(&a), None).await;
    let herbst = tags
        .as_array()
        .unwrap()
        .iter()
        .find(|t| t["name"] == "Herbst")
        .unwrap()["id"]
        .as_i64()
        .unwrap();
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/tags/{herbst}"),
        Some(&a),
        Some(json!({"name": "VEGAN"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, tags) = call(&ctx, "GET", "/api/v1/tags", Some(&a), None).await;
    assert_eq!(tags.as_array().unwrap().len(), 1);
    let (_, cats) = call(&ctx, "GET", "/api/v1/categories", Some(&a), None).await;
    let indisch = cats
        .as_array()
        .unwrap()
        .iter()
        .find(|c| c["name"] == "Indisch")
        .unwrap();
    assert_eq!(indisch["recipes"], 1);
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/categories/{}", indisch["id"]),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, d) = call(
        &ctx,
        "GET",
        &format!("/api/v1/recipes/{dal_id}"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(d["category"], Value::Null);

    // Ungültiges wird abgelehnt
    for bad in [
        json!({"name": ""}),
        json!({"name": "x", "servings": 0}),
        json!({"name": "x", "source_url": "javascript:x"}),
        json!({"name": "x", "image": "../../etc/passwd"}),
        json!({"name": "x", "ingredients": [{"food": ""}]}),
    ] {
        let (s, _) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(bad.clone())).await;
        assert_eq!(s, StatusCode::BAD_REQUEST, "{bad}");
    }
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/recipes/{id}"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "GET",
        &format!("/api/v1/recipes/{id}"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (_, v) = call(&ctx, "GET", "/api/v1/recipes?q=karotte", Some(&a), None).await;
    assert_eq!(v.as_array().unwrap().len(), 0);
}

fn urlencode(s: &str) -> String {
    url::form_urlencoded::byte_serialize(s.as_bytes()).collect()
}

fn jpeg() -> Vec<u8> {
    let mut out = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(800, 600, image::Rgb([224, 122, 95]))
        .write_to(&mut out, image::ImageFormat::Jpeg)
        .unwrap();
    out.into_inner()
}

#[tokio::test]
async fn images_mealplan_and_transfer() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let (s, bytes) = raw(
        &ctx,
        "POST",
        "/api/v1/images",
        Some(&a),
        Body::from(jpeg()),
        "image/jpeg",
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let image = serde_json::from_slice::<Value>(&bytes).unwrap()["image"]
        .as_str()
        .unwrap()
        .to_owned();
    let (s, _) = raw(
        &ctx,
        "POST",
        "/api/v1/images",
        Some(&a),
        Body::from("kein Bild"),
        "image/jpeg",
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    // Fotos gibt es ohne Anmeldung, nur unter ihrem zufälligen Namen
    let (s, body) = raw(
        &ctx,
        "GET",
        &format!("/images/{image}_t.jpg"),
        None,
        Body::empty(),
        "",
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(&body[..2], &[0xFF, 0xD8]);
    let (s, _) = raw(
        &ctx,
        "GET",
        "/images/../data/culinarium.db",
        None,
        Body::empty(),
        "",
    )
    .await;
    assert_ne!(s, StatusCode::OK);

    let (_, bytes) = raw(
        &ctx,
        "POST",
        "/api/v1/images",
        Some(&a),
        Body::from(jpeg()),
        "image/jpeg",
    )
    .await;
    let extra = serde_json::from_slice::<Value>(&bytes).unwrap()["image"]
        .as_str()
        .unwrap()
        .to_owned();
    // Weitere Fotos: nur vorhandene, nicht das Titelbild doppelt
    let mut r = soup();
    r["image"] = json!(image);
    r["photos"] = json!([image]);
    let (s, _) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(r.clone())).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    r["photos"] = json!(["AAAAAAAAAAAAAAAAAAAAAA"]);
    let (s, _) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(r.clone())).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    r["photos"] = json!([extra]);
    let (_, soup_r) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(r)).await;
    let id = soup_r["id"].as_i64().unwrap();
    assert_eq!(soup_r["image"], json!(image));
    assert_eq!(soup_r["photos"], json!([extra]));

    // Wochenplan: Rezept für 2 statt 4 Portionen plus Notiz
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/mealplan",
        Some(&a),
        Some(json!({"day": "2026-12-21", "meal": "dinner", "recipe_id": id, "servings": 2})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, note) = call(
        &ctx,
        "POST",
        "/api/v1/mealplan",
        Some(&a),
        Some(json!({"day": "2026-12-22", "meal": "dinner", "note": "Reste"})),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/mealplan",
        Some(&a),
        Some(json!({"day": "2026-12-22", "meal": "dinner", "recipe_id": 999})),
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/mealplan",
        Some(&a),
        Some(json!({"day": "morgen", "meal": "dinner", "note": "x"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    let (_, plan) = call(
        &ctx,
        "GET",
        "/api/v1/mealplan?from=2026-12-21&to=2026-12-27",
        Some(&a),
        None,
    )
    .await;
    assert_eq!(plan.as_array().unwrap().len(), 2);
    assert_eq!(plan[0]["recipe_name"], "Kürbissuppe mit Ingwer");
    let (_, need) = call(
        &ctx,
        "GET",
        "/api/v1/mealplan/ingredients?from=2026-12-21&to=2026-12-27",
        Some(&a),
        None,
    )
    .await;
    let kuerbis = need
        .as_array()
        .unwrap()
        .iter()
        .find(|n| n["food"] == "Hokkaido-Kürbis")
        .unwrap();
    assert_eq!(kuerbis["amount"], 0.5);
    let (s, _) = call(
        &ctx,
        "PATCH",
        &format!("/api/v1/mealplan/{}", note["id"]),
        Some(&a),
        Some(json!({"day": "2026-12-23"})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = call(
        &ctx,
        "DELETE",
        &format!("/api/v1/mealplan/{}", note["id"]),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    // Sicherung mit Foto auf einen zweiten Server übertragen
    let (s, export) = raw(
        &ctx,
        "GET",
        "/api/v1/export?images=true",
        Some(&a),
        Body::empty(),
        "",
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let other = ctx_with(false).await;
    let b = admin(&other).await;
    let (s, bytes) = raw(
        &other,
        "POST",
        "/api/v1/import/file",
        Some(&b),
        Body::from(export.clone()),
        "application/json",
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        serde_json::from_slice::<Value>(&bytes).unwrap()["imported"],
        1
    );
    let (_, list) = call(&other, "GET", "/api/v1/recipes", Some(&b), None).await;
    assert!(list[0]["image"].is_string());
    assert_ne!(list[0]["image"], json!(image));
    let other_id = list[0]["id"].as_i64().unwrap();
    let (_, copy) = call(
        &other,
        "GET",
        &format!("/api/v1/recipes/{other_id}"),
        Some(&b),
        None,
    )
    .await;
    assert_eq!(copy["photos"].as_array().unwrap().len(), 1);
    assert_ne!(copy["photos"][0], json!(extra));
    // Zweites Mal: nichts doppelt
    let (_, bytes) = raw(
        &other,
        "POST",
        "/api/v1/import/file",
        Some(&b),
        Body::from(export),
        "application/json",
    )
    .await;
    assert_eq!(
        serde_json::from_slice::<Value>(&bytes).unwrap()["skipped"],
        1
    );

    // Sicherung der Datenbank
    let (s, _) = call(&ctx, "POST", "/api/v1/backups", Some(&a), None).await;
    assert_eq!(s, StatusCode::CREATED);
    let (_, v) = call(&ctx, "GET", "/api/v1/backups", Some(&a), None).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);
}

/// Kleiner GoodsList-Nachbau: merkt sich empfangene Einträge.
async fn fake_goodslist() -> (String, Arc<Mutex<Vec<Value>>>) {
    use axum::routing::{get, post};
    let seen: Arc<Mutex<Vec<Value>>> = Arc::default();
    let s2 = seen.clone();
    let router = axum::Router::new()
        .route(
            "/info",
            get(|| async { axum::Json(json!({"name": "GoodsList", "version": "1.5.6"})) }),
        )
        .route(
            "/list",
            get(|h: axum::http::HeaderMap| async move {
                if h.get("x-goodslist-list").and_then(|v| v.to_str().ok()) == Some("wocheneinkauf")
                {
                    (StatusCode::OK, axum::Json(json!({"name": "Wocheneinkauf"})))
                } else {
                    (
                        StatusCode::NOT_FOUND,
                        axum::Json(json!({"detail": "list not found"})),
                    )
                }
            }),
        )
        .route(
            "/items",
            post(move |axum::Json(v): axum::Json<Value>| {
                let seen = s2.clone();
                async move {
                    seen.lock().unwrap().push(v);
                    axum::Json(json!({"created": [{"id": 1}], "skipped": 0, "revision": 1}))
                }
            }),
        );
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move { axum::serve(listener, router).await.ok() });
    (format!("http://{addr}"), seen)
}

#[tokio::test]
async fn goodslist_forwarding() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/shopping", Some(&a), None).await;
    assert_eq!(v["configured"], false);
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/shopping",
        Some(&a),
        Some(json!({"items": [{"text": "Mehl"}]})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("goodslist_not_configured"))
    );

    let (url, seen) = fake_goodslist().await;
    // Nur die Adresse reicht nicht
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&a),
        Some(json!({"goodslist_url": url})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = call(&ctx, "GET", "/api/v1/shopping", Some(&a), None).await;
    assert_eq!(v["configured"], false);
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&a),
        Some(json!({"goodslist_code": "falsch"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (s, v) = call(&ctx, "GET", "/api/v1/shopping", Some(&a), None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_GATEWAY, Some("goodslist_list_not_found"))
    );
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&a),
        Some(json!({"goodslist_code": "wocheneinkauf"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = call(&ctx, "GET", "/api/v1/shopping", Some(&a), None).await;
    assert_eq!(v["list_name"].as_str(), Some("Wocheneinkauf"));
    // Die Verwaltung der Servereinstellungen gibt es nicht mehr
    let (s, _) = call(&ctx, "GET", "/api/v1/settings", Some(&a), None).await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let (s, v) = call(&ctx, "POST", "/api/v1/shopping", Some(&a), Some(json!({"items": [{"text": "Hokkaido-Kürbis", "amount": "1 kg"}, {"text": "Salz"}, {"text": "  "}]}))).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["added"], 2);
    let got = seen.lock().unwrap().clone();
    assert_eq!(got.len(), 2);
    assert_eq!(
        got[0],
        json!({"text": "Hokkaido-Kürbis", "amount": "1 kg", "single": true, "author": "Codex Culinarium"})
    );
    // Eigener Name in der Liste
    let (s, v) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&a),
        Some(json!({"goodslist_author": "Küche"})),
    )
    .await;
    assert_eq!(
        (s, v["goodslist_author"].as_str()),
        (StatusCode::OK, Some("Küche"))
    );
    call(
        &ctx,
        "POST",
        "/api/v1/shopping",
        Some(&a),
        Some(json!({"items": [{"text": "Mehl"}]})),
    )
    .await;
    assert_eq!(seen.lock().unwrap().last().unwrap()["author"], "Küche");
    // Eigene Adresse als IP:Port (http:// ergänzt der Server)
    let bare = url.trim_start_matches("http://").to_owned();
    let (s, v) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&a),
        Some(json!({"goodslist_url": bare})),
    )
    .await;
    assert_eq!(
        (s, v["goodslist_url"].as_str()),
        (StatusCode::OK, Some(url.as_str()))
    );
    assert_eq!(got[1].get("amount"), None);
    // Nur http(s)-Adressen
    let (s, _) = call(
        &ctx,
        "PATCH",
        "/api/v1/me",
        Some(&a),
        Some(json!({"goodslist_url": "ftp://x"})),
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
}

/// Unter der GoodsList-Adresse läuft etwas anderes: nichts speichern, nichts dorthin schicken.
#[tokio::test]
async fn goodslist_wrong_server() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let seen: Arc<Mutex<Vec<String>>> = Arc::default();
    let start = |status: StatusCode, body: &'static str| {
        let seen = seen.clone();
        async move {
            let router = axum::Router::new().fallback(move |r: axum::extract::Request| {
                let code = r.headers().contains_key("x-goodslist-list");
                seen.lock()
                    .unwrap()
                    .push(format!("{} {} {code}", r.method(), r.uri()));
                async move { (status, body) }
            });
            let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
            let addr = listener.local_addr().unwrap();
            tokio::spawn(async move { axum::serve(listener, router).await.ok() });
            addr.to_string()
        }
    };
    let save = |url: String| {
        let (ctx, a) = (&ctx, &a);
        async move {
            let body = json!({"goodslist_url": url, "goodslist_code": "geheim"});
            let (s, v) = call(ctx, "PATCH", "/api/v1/me", Some(a), Some(body)).await;
            (s, v["code"].as_str().unwrap_or_default().to_owned())
        }
    };
    let wrong = (StatusCode::BAD_REQUEST, "wrong_goodslist".to_owned());
    for (status, body) in [
        (StatusCode::OK, r#"{"name":"Cartarium Server"}"#),
        (StatusCode::OK, "<html></html>"),
        (StatusCode::OK, "[]"),
        (StatusCode::NOT_FOUND, "{}"),
        (StatusCode::FOUND, ""),
    ] {
        let addr = start(status, body).await;
        assert_eq!(save(addr.clone()).await, wrong, "{status} {body}");
        assert_eq!(save(format!("http://{addr}")).await, wrong);
    }
    let (_, v) = call(&ctx, "GET", "/api/v1/me", Some(&a), None).await;
    assert!(v["goodslist_url"].is_null());

    // Gerade nicht erreichbar: speichern, aber nichts schicken
    let busy = start(StatusCode::SERVICE_UNAVAILABLE, "").await;
    assert_eq!(save(busy).await.0, StatusCode::OK);
    let items = json!({"items": [{"text": "Mehl"}]});
    let (_, v) = call(
        &ctx,
        "POST",
        "/api/v1/shopping",
        Some(&a),
        Some(items.clone()),
    )
    .await;
    assert_eq!(v["code"], "goodslist_unreachable");

    // Falsche Adresse aus einer älteren Version
    let old = start(StatusCode::OK, "{}").await;
    sqlx::query("UPDATE users SET goodslist_url = ?")
        .bind(format!("http://{old}"))
        .execute(&ctx.state.db)
        .await
        .unwrap();
    for (method, body) in [("GET", None), ("POST", Some(items))] {
        let (s, v) = call(&ctx, method, "/api/v1/shopping", Some(&a), body).await;
        assert_eq!((s, v["code"].as_str().unwrap().to_owned()), wrong);
    }
    let seen = seen.lock().unwrap();
    assert!(seen.iter().all(|r| r == "GET /info false"), "{seen:?}");
}

#[tokio::test]
async fn import_from_page() {
    use axum::routing::get;
    let page = r#"<html><head><script type="application/ld+json">
{"@context":"https://schema.org","@type":"Recipe","name":"Käsespätzle","image":"/foto.jpg","recipeYield":"3",
"totalTime":"PT45M","recipeIngredient":["500 g Spätzle","200 g Bergkäse","3 Zwiebeln"],
"recipeInstructions":"Zwiebeln 10 Minuten bräunen.<br>Spätzle und Käse schichten."}</script></head></html>"#;
    let img = jpeg();
    let router = axum::Router::new()
        .route(
            "/rezept",
            get(move || async move { ([(header::CONTENT_TYPE, "text/html")], page) }),
        )
        .route(
            "/umleitung",
            get(|| async { axum::response::Redirect::temporary("/rezept") }),
        )
        .route(
            "/foto.jpg",
            get(move || async move { ([(header::CONTENT_TYPE, "image/jpeg")], img) }),
        );
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move { axum::serve(listener, router).await.ok() });

    // Im Normalbetrieb ist das Heimnetz tabu
    let strict = ctx_with(false).await;
    let a = admin(&strict).await;
    let (s, v) = call(
        &strict,
        "POST",
        "/api/v1/import/url",
        Some(&a),
        Some(json!({"url": format!("http://{addr}/rezept")})),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            Some("address_not_allowed")
        )
    );

    let ctx = ctx_with(true).await;
    let a = admin(&ctx).await;
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/import/url",
        Some(&a),
        Some(json!({"url": format!("http://{addr}/umleitung")})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["name"], "Käsespätzle");
    assert_eq!(v["complete"], true);
    assert_eq!(v["servings"], 3.0);
    assert_eq!(v["cook_minutes"], 45);
    assert_eq!(v["steps"].as_array().unwrap().len(), 2);
    assert_eq!(v["steps"][0]["timer_seconds"], 600);
    assert!(v["image"].is_string(), "Foto übernommen");
    // Entwurf lässt sich direkt speichern
    let (s, _) = call(&ctx, "POST", "/api/v1/recipes", Some(&a), Some(v)).await;
    assert_eq!(s, StatusCode::CREATED);

    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/parse/ingredients",
        Some(&a),
        Some(json!({"text": "Teig:\n250 g Mehl\n1 Prise Salz"})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v[0]["section"], "Teig");
    assert_eq!(v[1]["unit"], "Prise");
}

/// Zwei Geräte gleichen über den Server ab: neu, geändert, Konflikt, gelöscht, Plan und Favoriten.
#[tokio::test]
async fn sync_between_devices() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let mut r = soup();
    r["category"] = json!("Suppen");
    // Gerät 1 legt offline an
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(json!({"uid": "geraet1-rezept-1", "base_version": 0, "recipe": r})),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["version"], 1);
    // Gerät 2 holt alles
    let (_, all) = call(&ctx, "GET", "/api/v1/sync?since=0", Some(&a), None).await;
    let seq0 = all["seq"].as_i64().unwrap();
    assert_eq!(all["recipes"][0]["uid"], "geraet1-rezept-1");
    assert!(
        all["categories"]
            .as_array()
            .unwrap()
            .iter()
            .any(|c| c["name"] == "Suppen")
    );
    // Beide ändern auf Grundlage von Version 1: der zweite bekommt einen Konflikt
    let mut r1 = soup();
    r1["name"] = json!("Suppe von Gerät 1");
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(json!({"uid": "geraet1-rezept-1", "base_version": 1, "recipe": r1})),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let mut r2 = soup();
    r2["name"] = json!("Suppe von Gerät 2");
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(json!({"uid": "geraet1-rezept-1", "base_version": 1, "recipe": r2.clone()})),
    )
    .await;
    assert_eq!(s, StatusCode::CONFLICT);
    assert_eq!(v["server"]["name"], "Suppe von Gerät 1");
    assert_eq!(v["server"]["version"], 2);
    // Nach Rückfrage: Gerät 2 setzt sich durch
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(json!({"uid": "geraet1-rezept-1", "base_version": 2, "recipe": r2})),
    )
    .await;
    assert_eq!((s, v["version"].as_i64()), (StatusCode::OK, Some(3)));
    // Nur das Neue seit dem letzten Abholen
    let (_, ch) = call(
        &ctx,
        "GET",
        &format!("/api/v1/sync?since={seq0}"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(ch["recipes"].as_array().unwrap().len(), 1);
    assert_eq!(ch["recipes"][0]["name"], "Suppe von Gerät 2");

    // Plan und Persönliches: neuere Fassung gilt
    let (s, _) = call(&ctx, "POST", "/api/v1/sync/plan", Some(&a), Some(json!({"uid": "plan-eintrag-1", "entry": {"day": "2026-12-21", "meal": "dinner", "recipe_uid": "geraet1-rezept-1", "updated_at": 100}}))).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    call(&ctx, "POST", "/api/v1/sync/plan", Some(&a), Some(json!({"uid": "plan-eintrag-1", "entry": {"day": "2026-12-25", "meal": "dinner", "recipe_uid": "geraet1-rezept-1", "updated_at": 50}}))).await;
    let (_, plan) = call(
        &ctx,
        "GET",
        "/api/v1/mealplan?from=2026-12-20&to=2026-12-31",
        Some(&a),
        None,
    )
    .await;
    assert_eq!(
        plan[0]["day"], "2026-12-21",
        "ältere Änderung darf nicht gewinnen"
    );
    let (s, _) = call(&ctx, "POST", "/api/v1/sync/mark", Some(&a), Some(json!({"recipe_uid": "geraet1-rezept-1", "favorite": true, "want_to_cook": false, "rating": 5, "cooked_count": 2, "last_cooked": 1000, "updated_at": 200}))).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, ch) = call(&ctx, "GET", "/api/v1/sync?since=0", Some(&a), None).await;
    assert_eq!(ch["marks"][0]["rating"], 5);
    assert_eq!(ch["plan"][0]["recipe_uid"], "geraet1-rezept-1");

    // Foto mit eigenem Namen vom Gerät
    let name = "AbCdEfGhIjKlMnOpQrStUv";
    let (s, _) = raw(
        &ctx,
        "PUT",
        &format!("/api/v1/images/{name}"),
        Some(&a),
        Body::from(jpeg()),
        "image/jpeg",
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = raw(
        &ctx,
        "PUT",
        "/api/v1/images/..%2F..%2Fx",
        Some(&a),
        Body::from(jpeg()),
        "image/jpeg",
    )
    .await;
    assert_eq!(s, StatusCode::BAD_REQUEST);

    // Löschen: Löschmarke für Rezept und Plan; altes Gerät mit Änderung bekommt Konflikt (null)
    let (_, before) = call(&ctx, "GET", "/api/v1/sync?since=0", Some(&a), None).await;
    let seq1 = before["seq"].as_i64().unwrap();
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(json!({"uid": "geraet1-rezept-1", "base_version": 3})),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, ch) = call(
        &ctx,
        "GET",
        &format!("/api/v1/sync?since={seq1}"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(ch["deleted_recipes"], json!(["geraet1-rezept-1"]));
    assert_eq!(ch["deleted_plan"], json!(["plan-eintrag-1"]));
    let (s, v) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(json!({"uid": "geraet1-rezept-1", "base_version": 3, "recipe": soup()})),
    )
    .await;
    assert_eq!(
        (s, v["server"].clone()),
        (StatusCode::CONFLICT, Value::Null)
    );
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&a),
        Some(
            json!({"uid": "geraet1-rezept-1", "base_version": 3, "recipe": soup(), "force": true}),
        ),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "Wiederherstellen nach Rückfrage");

    // Änderungen über die Weboberfläche erscheinen ebenfalls
    let (_, list) = call(&ctx, "GET", "/api/v1/recipes", Some(&a), None).await;
    let id = list[0]["id"].as_i64().unwrap();
    let (_, before) = call(&ctx, "GET", "/api/v1/sync?since=0", Some(&a), None).await;
    let seq2 = before["seq"].as_i64().unwrap();
    call(
        &ctx,
        "PUT",
        &format!("/api/v1/recipes/{id}"),
        Some(&a),
        Some(soup()),
    )
    .await;
    let (_, ch) = call(
        &ctx,
        "GET",
        &format!("/api/v1/sync?since={seq2}"),
        Some(&a),
        None,
    )
    .await;
    assert_eq!(ch["recipes"].as_array().unwrap().len(), 1);
    // Leser dürfen nichts hochladen
    let reader = user(&ctx, &a, "leser", false).await;
    let (s, _) = call(
        &ctx,
        "POST",
        "/api/v1/sync/recipe",
        Some(&reader),
        Some(json!({"uid": "leser-rezept-1", "recipe": soup()})),
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

/// Apps vor 1.0.9 schicken keine Nährwerte mit; gespeicherte dürfen dabei nicht verschwinden.
#[tokio::test]
async fn nutrition_survives_older_apps() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let push = |version: i64, recipe: Value| json!({"uid": "naehrwerte-1", "base_version": version, "recipe": recipe});
    let path = "/api/v1/sync/recipe";
    let mut r = soup();
    let (s, v) = call(&ctx, "POST", path, Some(&a), Some(push(0, r.clone()))).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let stored = async || {
        let (_, all) = call(&ctx, "GET", "/api/v1/sync?since=0", Some(&a), None).await;
        all["recipes"][0].clone()
    };
    assert_eq!(stored().await["nutrition"]["kcal"], 210.0);

    // Ältere App ändert den Namen und kennt das Feld nicht
    let mut old = r.clone();
    old.as_object_mut().unwrap().remove("nutrition");
    old["name"] = json!("Umbenannt");
    let (s, _) = call(&ctx, "POST", path, Some(&a), Some(push(1, old))).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(stored().await["name"], "Umbenannt");
    assert_eq!(stored().await["nutrition"]["protein"], 4.5);

    // Unsinn wird abgelehnt
    r["nutrition"] = json!({"kcal": -5});
    let (s, v) = call(&ctx, "POST", path, Some(&a), Some(push(2, r.clone()))).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::BAD_REQUEST, Some("invalid_nutrition"))
    );

    // Ausdrücklich geleert: weg, das Feld bleibt aber in der Antwort
    r["nutrition"] = json!({"kcal": null});
    let (s, _) = call(&ctx, "POST", path, Some(&a), Some(push(2, r))).await;
    assert_eq!(s, StatusCode::OK);
    let last = stored().await;
    assert_eq!(last.get("nutrition"), Some(&Value::Null));
}
