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

/// Rezept wie eine App hochladen; `Value::Null` löscht es.
async fn push(ctx: &Ctx, token: &str, uid: &str, base: i64, recipe: Value) -> (StatusCode, Value) {
    let body = json!({"uid": uid, "base_version": base, "recipe": recipe});
    call(ctx, "POST", "/api/v1/sync/recipe", Some(token), Some(body)).await
}

/// Alles, was der Server hat
async fn pull(ctx: &Ctx, token: &str) -> Value {
    let (s, v) = call(ctx, "GET", "/api/v1/sync?since=0", Some(token), None).await;
    assert_eq!(s, StatusCode::OK);
    v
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
    let (s, _) = call(&ctx, "GET", "/api/v1/sync?since=0", None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // Leser ohne Bearbeitungsrecht: sieht alles, darf nichts ändern
    let reader = user(&ctx, &a, "oma", false).await;
    let (s, _) = push(&ctx, &reader, "leser-rezept-1", 0, soup()).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = push(&ctx, &a, "peters-suppe", 0, soup()).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        pull(&ctx, &reader).await["recipes"][0]["uid"],
        "peters-suppe"
    );
    let (s, _) = push(&ctx, &reader, "peters-suppe", 1, Value::Null).await;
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
async fn recipe_content_and_validation() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let uid = "suppe-0001";
    push(&ctx, &a, uid, 0, soup()).await;
    let r = pull(&ctx, &a).await["recipes"][0].clone();
    assert_eq!(r["category"], "Suppen");
    assert_eq!(r["ingredients"][1]["note"], "frisch");
    assert_eq!(r["ingredients"][4]["amount"], Value::Null);
    assert_eq!(r["steps"][1]["timer_seconds"], 1200);
    assert_eq!(r["tags"], json!(["Herbst", "vegan"]));
    assert_eq!(r["created_by"], "Peter");
    assert_eq!(
        (&r["favorite"], &r["cooked_count"]),
        (&json!(false), &json!(0))
    );

    // Ändern ersetzt Zutaten
    let mut changed = soup();
    changed["ingredients"] = json!([{"amount": 2, "food": "Karotten"}]);
    let (s, _) = push(&ctx, &a, uid, 1, changed).await;
    assert_eq!(s, StatusCode::OK);
    let r = pull(&ctx, &a).await["recipes"][0].clone();
    assert_eq!(r["ingredients"].as_array().unwrap().len(), 1);

    // Reihenfolge der Kategorien
    let (_, cats) = call(&ctx, "GET", "/api/v1/categories", Some(&a), None).await;
    let mut ids: Vec<i64> = cats
        .as_array()
        .unwrap()
        .iter()
        .map(|c| c["id"].as_i64().unwrap())
        .collect();
    ids.reverse();
    let (s, _) = call(
        &ctx,
        "PUT",
        "/api/v1/categories",
        Some(&a),
        Some(json!(ids)),
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(
        pull(&ctx, &a).await["categories"][0]["name"],
        cats[ids.len() - 1]["name"]
    );

    // Ungültiges wird abgelehnt
    for bad in [
        json!({"name": ""}),
        json!({"name": "x", "servings": 0}),
        json!({"name": "x", "source_url": "javascript:x"}),
        json!({"name": "x", "image": "../../etc/passwd"}),
        json!({"name": "x", "ingredients": [{"food": ""}]}),
    ] {
        let (s, _) = push(&ctx, &a, "schlecht-1", 0, bad.clone()).await;
        assert_eq!(s, StatusCode::BAD_REQUEST, "{bad}");
    }
    let (s, _) = push(&ctx, &a, uid, 2, Value::Null).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(pull(&ctx, &a).await["recipes"], json!([]));
}

/// Kategorien anlegen, umbenennen, zusammenführen und löschen; die Rezepte ziehen mit.
#[tokio::test]
async fn categories_change() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    push(&ctx, &a, "suppe-0001", 0, soup()).await;
    let change = async |token: &str, from: Value, to: Value| {
        let body = json!({"from": from, "to": to});
        call(
            &ctx,
            "POST",
            "/api/v1/sync/category",
            Some(token),
            Some(body),
        )
        .await
        .0
    };
    let state = async || {
        let all = pull(&ctx, &a).await;
        let names: Vec<String> = all["categories"]
            .as_array()
            .unwrap()
            .iter()
            .map(|c| c["name"].as_str().unwrap().to_owned())
            .collect();
        let r = &all["recipes"][0];
        (names, r["category"].clone(), r["version"].as_i64().unwrap())
    };
    let ok = StatusCode::NO_CONTENT;
    let (start, _, _) = state().await;
    let place = start.iter().position(|c| c == "Suppen").unwrap();

    assert_eq!(change(&a, Value::Null, json!("Grillen")).await, ok);
    assert_eq!(change(&a, Value::Null, json!("grillen")).await, ok);
    assert_eq!(state().await.0.len(), start.len() + 1);

    // Umbenennen: gleicher Platz, die anderen Geräte sehen das Rezept als geändert
    assert_eq!(change(&a, json!("Suppen"), json!("Eintöpfe")).await, ok);
    let (names, category, version) = state().await;
    assert_eq!(names[place], "Eintöpfe");
    assert_eq!((category, version), (json!("Eintöpfe"), 2));
    assert_eq!(change(&a, json!("Eintöpfe"), json!("EINTÖPFE")).await, ok);
    assert_eq!(state().await.0[place], "EINTÖPFE");

    // Zusammenführen und löschen; das Rezept bleibt
    assert_eq!(change(&a, json!("EINTÖPFE"), json!("Grillen")).await, ok);
    let (names, category, _) = state().await;
    assert_eq!(names.len(), start.len());
    assert_eq!(names[place], "Grillen");
    assert_eq!(category, "Grillen");
    assert_eq!(change(&a, json!("Grillen"), Value::Null).await, ok);
    let (names, category, _) = state().await;
    assert!(!names.contains(&"Grillen".to_owned()));
    assert_eq!(category, Value::Null);
    // Noch einmal dasselbe (Antwort ging verloren) schadet nicht
    assert_eq!(change(&a, json!("Grillen"), Value::Null).await, ok);

    let bad = StatusCode::BAD_REQUEST;
    assert_eq!(change(&a, Value::Null, Value::Null).await, bad);
    assert_eq!(change(&a, Value::Null, json!(" ")).await, bad);
    assert_eq!(change(&a, Value::Null, json!("x".repeat(61))).await, bad);
    let reader = user(&ctx, &a, "oma", false).await;
    let s = change(&reader, Value::Null, json!("Neu")).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

/// Zwei Geräte schicken im selben Moment eine Änderung auf derselben Grundlage:
/// Genau eins darf durchkommen, das andere muss den Konflikt sehen.
#[tokio::test(flavor = "multi_thread")]
async fn simultaneous_changes_conflict() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    for i in 0..40 {
        let uid = format!("gleichzeitig-{i}");
        push(&ctx, &a, &uid, 0, soup()).await;
        let (x, y) = tokio::join!(
            push(&ctx, &a, &uid, 1, json!({"name": "von X"})),
            push(&ctx, &a, &uid, 1, json!({"name": "von Y"}))
        );
        let mut both = [x.0, y.0];
        both.sort();
        assert_eq!(both, [StatusCode::OK, StatusCode::CONFLICT], "Runde {i}");
    }
}

fn jpeg() -> Vec<u8> {
    let mut out = std::io::Cursor::new(Vec::new());
    image::RgbImage::from_pixel(800, 600, image::Rgb([224, 122, 95]))
        .write_to(&mut out, image::ImageFormat::Jpeg)
        .unwrap();
    out.into_inner()
}

#[tokio::test]
async fn images_and_transfer() {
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
    let (s, _) = push(&ctx, &a, "mit-fotos-1", 0, r.clone()).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    r["photos"] = json!(["AAAAAAAAAAAAAAAAAAAAAA"]);
    let (s, _) = push(&ctx, &a, "mit-fotos-1", 0, r.clone()).await;
    assert_eq!(s, StatusCode::BAD_REQUEST);
    r["photos"] = json!([extra]);
    push(&ctx, &a, "mit-fotos-1", 0, r).await;
    let stored = pull(&ctx, &a).await["recipes"][0].clone();
    assert_eq!(stored["image"], json!(image));
    assert_eq!(stored["photos"], json!([extra]));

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
    let copy = pull(&other, &b).await["recipes"][0].clone();
    assert!(copy["image"].is_string());
    assert_ne!(copy["image"], json!(image));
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
    let (s, _) = push(&ctx, &a, "importiert-1", 0, v).await;
    assert_eq!(s, StatusCode::OK);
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
    assert_eq!(
        pull(&ctx, &a).await["plan"][0]["day"],
        "2026-12-21",
        "ältere Änderung darf nicht gewinnen"
    );
    // Unbekanntes Rezept und kaputter Tag
    for (entry, status) in [
        (
            json!({"day": "2026-12-22", "meal": "dinner", "recipe_uid": "gibtsnicht"}),
            StatusCode::NOT_FOUND,
        ),
        (
            json!({"day": "morgen", "meal": "dinner", "note": "x"}),
            StatusCode::BAD_REQUEST,
        ),
        (
            json!({"day": "2026-12-22", "meal": "dinner"}),
            StatusCode::BAD_REQUEST,
        ),
    ] {
        let body = json!({"uid": "plan-eintrag-2", "entry": entry});
        let (s, _) = call(&ctx, "POST", "/api/v1/sync/plan", Some(&a), Some(body)).await;
        assert_eq!(s, status);
    }
    let (s, _) = call(&ctx, "POST", "/api/v1/sync/mark", Some(&a), Some(json!({"recipe_uid": "geraet1-rezept-1", "favorite": true, "want_to_cook": false, "rating": 5, "cooked_count": 2, "last_cooked": 1000, "updated_at": 200}))).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, ch) = call(&ctx, "GET", "/api/v1/sync?since=0", Some(&a), None).await;
    assert_eq!(ch["marks"][0]["rating"], 5);
    assert_eq!(ch["plan"][0]["recipe_uid"], "geraet1-rezept-1");

    // Ein Gerät mit vorgehender Uhr hält nichts fest: höchstens die Uhr des Servers gilt
    let entry = |note: &str, at: i64| json!({"uid": "plan-uhr-vor-1", "entry": {"day": "2026-12-23", "meal": "lunch", "note": note, "updated_at": at}});
    for (note, at) in [
        ("Uhr geht vor", i64::MAX),
        ("danach geändert", culinarium_server::now()),
    ] {
        let (s, _) = call(
            &ctx,
            "POST",
            "/api/v1/sync/plan",
            Some(&a),
            Some(entry(note, at)),
        )
        .await;
        assert_eq!(s, StatusCode::NO_CONTENT);
    }
    let mark = |rating: i64, at: i64| json!({"recipe_uid": "geraet1-rezept-1", "favorite": true, "want_to_cook": false, "rating": rating, "cooked_count": 2, "updated_at": at});
    for (rating, at) in [(1, i64::MAX), (4, culinarium_server::now())] {
        let (s, _) = call(
            &ctx,
            "POST",
            "/api/v1/sync/mark",
            Some(&a),
            Some(mark(rating, at)),
        )
        .await;
        assert_eq!(s, StatusCode::NO_CONTENT);
    }
    let ch = pull(&ctx, &a).await;
    let ahead = ch["plan"]
        .as_array()
        .unwrap()
        .iter()
        .find(|p| p["uid"] == "plan-uhr-vor-1")
        .unwrap();
    assert_eq!(ahead["note"], "danach geändert");
    assert!(ahead["updated_at"].as_i64().unwrap() <= culinarium_server::now());
    assert_eq!(ch["marks"][0]["rating"], 4);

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
    // Auch der gemeinsame Wochenplan ist für sie gesperrt, anlegen wie löschen
    for entry in [
        json!({"day": "2026-12-24", "meal": "dinner", "note": "vom Leser"}),
        Value::Null,
    ] {
        let body = json!({"uid": "plan-uhr-vor-1", "entry": entry});
        let (s, _) = call(&ctx, "POST", "/api/v1/sync/plan", Some(&reader), Some(body)).await;
        assert_eq!(s, StatusCode::FORBIDDEN);
    }
    assert_eq!(
        pull(&ctx, &reader).await["plan"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|p| p["uid"] == "plan-uhr-vor-1")
            .count(),
        1,
        "der Eintrag steht noch"
    );
    // Persönliches (Favorit, Bewertung) bleibt ihnen
    let own = json!({"recipe_uid": "geraet1-rezept-1", "favorite": true, "want_to_cook": true, "rating": 3, "cooked_count": 0, "updated_at": 5});
    let (s, _) = call(&ctx, "POST", "/api/v1/sync/mark", Some(&reader), Some(own)).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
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

async fn refresh(ctx: &Ctx, token: &Value) -> (StatusCode, Value) {
    let body = json!({"refresh_token": token});
    call(ctx, "POST", "/api/v1/auth/refresh", None, Some(body)).await
}

/// Geht die Antwort auf eine Erneuerung verloren, fragt das Gerät mit dem alten Token noch
/// einmal. Früher war es dann abgemeldet.
#[tokio::test]
async fn refresh_survives_a_lost_answer() {
    let ctx = ctx_with(false).await;
    let body = json!({"username": "Peter", "password": "geheim123"});
    let (_, first) = call(&ctx, "POST", "/api/v1/system/setup", None, Some(body)).await;
    let me = async |tokens: &Value| {
        let access = tokens["access_token"].as_str();
        call(&ctx, "GET", "/api/v1/me", access, None).await.0
    };

    let (s, lost) = refresh(&ctx, &first["refresh_token"]).await;
    assert_eq!(s, StatusCode::OK);
    let (s, second) = refresh(&ctx, &first["refresh_token"]).await;
    assert_eq!(s, StatusCode::OK, "altes Token gilt weiter");
    assert_eq!(me(&second).await, StatusCode::OK);
    // Was nie ankam, gilt nicht mehr
    assert_eq!(me(&lost).await, StatusCode::UNAUTHORIZED);
    let (s, _) = refresh(&ctx, &lost["refresh_token"]).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    // Sobald die neuen Tokens in Gebrauch sind (oben: `me`), ist das alte wertlos
    let (s, _) = refresh(&ctx, &first["refresh_token"]).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, third) = refresh(&ctx, &second["refresh_token"]).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(me(&third).await, StatusCode::OK);
}

/// Nach dem Zurückspielen einer Sicherung meldet der Server eine neue Kennung; daran merken die
/// Apps, dass sein Stand ganz gilt. Die Nummer der Datenbank bleibt dabei dieselbe: Eine neu
/// aufgesetzte Datenbank hat eine andere, und die Apps laden dort alles wieder hoch.
#[tokio::test]
async fn restore_changes_the_sync_epoch() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    // (Nummer der Datenbank, Kennung des Datenstands)
    let epoch = async |ctx: &Ctx| {
        let (_, v) = call(ctx, "GET", "/api/v1/system", None, None).await;
        let text = |key: &str| v[key].as_str().unwrap().to_owned();
        (text("id"), text("sync_epoch"))
    };
    let before = epoch(&ctx).await;
    assert!(!before.0.is_empty() && !before.1.is_empty());
    assert_ne!(epoch(&ctx_with(false).await).await.0, before.0);

    push(&ctx, &a, "vor-sicherung", 0, soup()).await;
    call(&ctx, "POST", "/api/v1/backups", Some(&a), None).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/backups", Some(&a), None).await;
    let name = v["items"][0]["name"].as_str().unwrap().to_owned();
    let mut later = soup();
    later["name"] = json!("Nach der Sicherung");
    push(&ctx, &a, "nach-sicherung", 0, later).await;
    let uri = format!("/api/v1/backups/{name}/restore");
    let (s, _) = call(&ctx, "POST", &uri, Some(&a), None).await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    // Neustart ohne vorgemerkte Sicherung: gleiche Kennung. Mit: eine neue, und der alte Stand.
    let reopen = async |ctx: Ctx| {
        ctx.state.db.close().await;
        Ctx {
            state: AppState::open(Config::clone(&ctx.state.cfg)).await.unwrap(),
            _dir: ctx._dir,
        }
    };
    let ctx = reopen(ctx).await;
    let restored = epoch(&ctx).await;
    assert_eq!(restored.0, before.0);
    assert_ne!(restored.1, before.1);
    let recipes = pull(&ctx, &a).await["recipes"].clone();
    assert_eq!(recipes.as_array().unwrap().len(), 1);
    assert_eq!(recipes[0]["uid"], "vor-sicherung");
    let ctx = reopen(ctx).await;
    assert_eq!(epoch(&ctx).await, restored);
}

/// Eine Sicherung von vor 1.6.0 kennt weder Nummer noch Kennung. Zurückgespielt behält der Server
/// seine Nummer, sonst lüden die Geräte alles wieder hoch, statt die Sicherung zu übernehmen.
#[tokio::test]
async fn restore_of_an_older_backup_keeps_the_server_id() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let (_, before) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    call(&ctx, "POST", "/api/v1/backups", Some(&a), None).await;
    let (_, v) = call(&ctx, "GET", "/api/v1/backups", Some(&a), None).await;
    let name = v["items"][0]["name"].as_str().unwrap();

    let file = ctx.state.cfg.data_dir.join("backups").join(name);
    let old =
        sqlx::SqlitePool::connect_with(sqlx::sqlite::SqliteConnectOptions::new().filename(file))
            .await
            .unwrap();
    for sql in [
        "ALTER TABLE sync_counter DROP COLUMN server_id",
        "ALTER TABLE sync_counter DROP COLUMN epoch",
        "ALTER TABLE sessions DROP COLUMN previous_refresh_hash",
        "DELETE FROM _sqlx_migrations WHERE version = 5",
    ] {
        sqlx::query(sql).execute(&old).await.unwrap();
    }
    old.close().await;

    let uri = format!("/api/v1/backups/{name}/restore");
    call(&ctx, "POST", &uri, Some(&a), None).await;
    ctx.state.db.close().await;
    let ctx = Ctx {
        state: AppState::open(Config::clone(&ctx.state.cfg)).await.unwrap(),
        _dir: ctx._dir,
    };
    let (_, after) = call(&ctx, "GET", "/api/v1/system", None, None).await;
    assert_eq!(after["id"], before["id"]);
    assert_ne!(after["sync_epoch"], before["sync_epoch"]);
}

/// Zwei Rezepte gleichen Namens in einer Datei: nur das erste kommt an
#[tokio::test]
async fn import_skips_doubles_within_the_file() {
    let ctx = ctx_with(false).await;
    let a = admin(&ctx).await;
    let file = json!({
        "format": "codex-culinarium",
        "version": 1,
        "exported_at": 0,
        "recipes": [soup(), soup()]
    });
    let (s, v) = call(&ctx, "POST", "/api/v1/import/file", Some(&a), Some(file)).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        (v["imported"].clone(), v["skipped"].clone()),
        (json!(1), json!(1))
    );
    assert_eq!(pull(&ctx, &a).await["recipes"].as_array().unwrap().len(), 1);
}
