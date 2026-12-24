//! Rezepte: prüfen, laden, schreiben, löschen. Die Apps ändern sie nur über den Abgleich (`sync`).

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::parse::{self, Ingredient};
use crate::state::AppState;
use crate::sync::Pushed;
use axum::Json;
use axum::extract::State;
use serde::{Deserialize, Serialize};
use sqlx::{SqliteConnection, SqlitePool};

#[derive(Debug, Clone, Default, Serialize, Deserialize, sqlx::FromRow)]
pub struct StepInput {
    pub text: String,
    #[serde(default)]
    pub timer_seconds: Option<i64>,
}

impl StepInput {
    /// Schritt mit erkanntem Timer („15 Minuten köcheln“ → 900 s)
    pub fn new(text: String) -> Self {
        Self {
            timer_seconds: parse::step_timer(&text),
            text,
        }
    }
}

/// Nährwerte je Portion; fehlende Angaben sind `None`
#[derive(Debug, Clone, Copy, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Nutrition {
    pub kcal: Option<f64>,
    /// Gramm
    pub protein: Option<f64>,
    pub fat: Option<f64>,
    pub carbs: Option<f64>,
}

impl Nutrition {
    fn values(&self) -> impl Iterator<Item = f64> {
        [self.kcal, self.protein, self.fat, self.carbs]
            .into_iter()
            .flatten()
    }

    /// `None`, wenn gar nichts angegeben ist
    pub fn some(self) -> Option<Self> {
        (self.values().count() > 0).then_some(self)
    }
}

/// Unterscheidet „Feld fehlt“ (äußeres `None`) von „ausdrücklich leer“ (`Some(None)`).
fn present<'de, D: serde::Deserializer<'de>>(d: D) -> Result<Option<Option<Nutrition>>, D::Error> {
    Option::deserialize(d).map(Some)
}

/// Was die App zum Speichern schickt (und der Import als Entwurf liefert).
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct RecipeInput {
    pub name: String,
    pub description: String,
    /// Name der Kategorie; neue werden angelegt
    pub category: Option<String>,
    pub servings: f64,
    pub servings_unit: String,
    pub prep_minutes: Option<i64>,
    pub cook_minutes: Option<i64>,
    /// Äußeres `None`: Apps vor 1.0.9 kennen das Feld nicht; gespeicherte Werte bleiben dann stehen
    #[serde(deserialize_with = "present")]
    pub nutrition: Option<Option<Nutrition>>,
    pub source_url: Option<String>,
    pub source_name: Option<String>,
    /// Name eines Fotos von `POST /images` bzw. aus dem Import
    pub image: Option<String>,
    /// Weitere Fotos (Namen wie bei `image`)
    pub photos: Vec<String>,
    /// Nur beim Import intern: Adresse des Fotos auf der Seite
    #[serde(skip)]
    pub image_url: Option<String>,
    pub notes: String,
    pub tags: Vec<String>,
    pub ingredients: Vec<Ingredient>,
    pub steps: Vec<StepInput>,
}

impl Default for RecipeInput {
    fn default() -> Self {
        Self {
            name: String::new(),
            description: String::new(),
            category: None,
            servings: 4.0,
            servings_unit: String::new(),
            prep_minutes: None,
            cook_minutes: None,
            nutrition: None,
            source_url: None,
            source_name: None,
            image: None,
            photos: Vec::new(),
            image_url: None,
            notes: String::new(),
            tags: Vec::new(),
            ingredients: Vec::new(),
            steps: Vec::new(),
        }
    }
}

fn too_long(s: &str, max: usize) -> bool {
    s.chars().count() > max
}

/// Einzeiliger Text: zu lang oder mit Steuerzeichen?
pub fn one_line(s: &str, max: usize) -> bool {
    too_long(s, max) || s.chars().any(char::is_control)
}

/// Mehrzeiliger Text: Zeilenumbrüche und Tabs ja, andere Steuerzeichen nein
fn multi_line(s: &str, max: usize) -> bool {
    too_long(s, max)
        || s.chars()
            .any(|c| c.is_control() && c != '\n' && c != '\t' && c != '\r')
}

impl RecipeInput {
    /// Bereinigt und prüft; liefert den ersten Fehlercode.
    pub fn validate(mut self, images: &std::path::Path) -> ApiResult<Self> {
        let bad = |code| Err(ApiError::bad_request(code));
        self.name = self.name.trim().to_owned();
        if self.name.is_empty() || one_line(&self.name, 200) {
            return bad("invalid_name");
        }
        self.description = self.description.trim().to_owned();
        self.notes = self.notes.trim().to_owned();
        if multi_line(&self.description, 5000) || multi_line(&self.notes, 20_000) {
            return bad("invalid_text");
        }
        self.category = self
            .category
            .map(|c| c.trim().to_owned())
            .filter(|c| !c.is_empty());
        if self.category.as_deref().is_some_and(|c| one_line(c, 60)) {
            return bad("invalid_category");
        }
        if !(self.servings > 0.0 && self.servings <= 1000.0) {
            return bad("invalid_servings");
        }
        self.servings_unit = self.servings_unit.trim().to_owned();
        if one_line(&self.servings_unit, 30) {
            return bad("invalid_servings");
        }
        for m in [self.prep_minutes, self.cook_minutes].into_iter().flatten() {
            if !(0..=100_000).contains(&m) {
                return bad("invalid_time");
            }
        }
        if let Some(n) = self.nutrition.flatten() {
            if !n.values().all(|v| (0.0..=100_000.0).contains(&v)) {
                return bad("invalid_nutrition");
            }
            self.nutrition = Some(n.some());
        }
        self.source_url = self
            .source_url
            .map(|u| u.trim().to_owned())
            .filter(|u| !u.is_empty());
        if let Some(u) = &self.source_url
            && (one_line(u, 2000) || !(u.starts_with("https://") || u.starts_with("http://")))
        {
            return bad("invalid_url");
        }
        self.source_name = self
            .source_name
            .map(|u| u.trim().to_owned())
            .filter(|u| !u.is_empty());
        if self
            .source_name
            .as_deref()
            .is_some_and(|s| one_line(s, 120))
        {
            return bad("invalid_text");
        }
        if let Some(img) = &self.image
            && !crate::images::exists(images, img)
        {
            return bad("invalid_image");
        }
        let mut seen = std::collections::HashSet::new();
        self.photos.retain(|p| seen.insert(p.clone()));
        if self.photos.len() > MAX_PHOTOS
            || self
                .photos
                .iter()
                .any(|p| !crate::images::exists(images, p) || Some(p) == self.image.as_ref())
        {
            return bad("invalid_image");
        }
        let mut tags: Vec<String> = Vec::new();
        for t in &self.tags {
            let t = t.trim();
            if t.is_empty() {
                continue;
            }
            if one_line(t, 40) {
                return bad("invalid_tag");
            }
            if !tags.iter().any(|x| x.eq_ignore_ascii_case(t)) {
                tags.push(t.to_owned());
            }
        }
        if tags.len() > 30 {
            return bad("invalid_tag");
        }
        self.tags = tags;
        if self.ingredients.len() > 300 || self.steps.len() > 300 {
            return bad("too_many_rows");
        }
        for i in &mut self.ingredients {
            i.food = i.food.trim().to_owned();
            i.unit = i.unit.trim().to_owned();
            i.note = i.note.trim().to_owned();
            i.section = i.section.trim().to_owned();
            let amount_ok =
                |a: Option<f64>| a.is_none_or(|a| a.is_finite() && (0.0..1_000_000.0).contains(&a));
            if i.food.is_empty()
                || one_line(&i.food, 200)
                || one_line(&i.unit, 30)
                || one_line(&i.note, 300)
                || one_line(&i.section, 100)
                || !amount_ok(i.amount)
                || !amount_ok(i.amount_max)
            {
                return bad("invalid_ingredient");
            }
            if i.amount.is_none() {
                i.amount_max = None;
            }
        }
        self.steps.retain(|s| !s.text.trim().is_empty());
        for s in &mut self.steps {
            s.text = s.text.trim().to_owned();
            if multi_line(&s.text, 5000)
                || s.timer_seconds
                    .is_some_and(|t| !(1..=48 * 3600).contains(&t))
            {
                return bad("invalid_step");
            }
        }
        Ok(self)
    }
}

/// Höchstzahl weiterer Fotos je Rezept
pub const MAX_PHOTOS: usize = 12;

#[derive(Serialize, sqlx::FromRow)]
pub struct Detail {
    uid: String,
    version: i64,
    name: String,
    description: String,
    category: Option<String>,
    servings: f64,
    servings_unit: String,
    prep_minutes: Option<i64>,
    cook_minutes: Option<i64>,
    /// Immer im JSON (auch `null`), damit Apps einen älteren Server erkennen
    #[sqlx(json(nullable))]
    nutrition: Option<Nutrition>,
    source_url: Option<String>,
    source_name: Option<String>,
    image: Option<String>,
    #[sqlx(json)]
    photos: Vec<String>,
    notes: String,
    created_by: Option<String>,
    created_at: i64,
    updated_at: i64,
    // Persönliches des angemeldeten Benutzers
    favorite: bool,
    want_to_cook: bool,
    rating: Option<i64>,
    cooked_count: i64,
    last_cooked: Option<i64>,
    #[sqlx(skip)]
    tags: Vec<String>,
    #[sqlx(skip)]
    ingredients: Vec<Ingredient>,
    #[sqlx(skip)]
    steps: Vec<StepInput>,
}

pub async fn load(db: &SqlitePool, user: i64, id: i64) -> ApiResult<Detail> {
    let mut detail: Detail = sqlx::query_as(
        "SELECT r.uid, r.version, r.name, r.description, c.name AS category, r.servings, r.servings_unit,
           r.prep_minutes, r.cook_minutes, r.nutrition, r.source_url, r.source_name, r.image, r.photos, r.notes,
           us.display_name AS created_by, r.created_at, r.updated_at,
           COALESCE(u.favorite, 0) AS favorite, COALESCE(u.want_to_cook, 0) AS want_to_cook, u.rating,
           COALESCE(u.cooked_count, 0) AS cooked_count, u.last_cooked
         FROM recipes r LEFT JOIN user_recipes u ON u.recipe_id = r.id AND u.user_id = ?
           LEFT JOIN categories c ON c.id = r.category_id LEFT JOIN users us ON us.id = r.created_by
         WHERE r.id = ?",
    )
    .bind(user)
    .bind(id)
    .fetch_optional(db)
    .await?
    .ok_or(ApiError::not_found("recipe_not_found"))?;
    detail.tags = sqlx::query_scalar(
        "SELECT t.name FROM recipe_tags rt JOIN tags t ON t.id = rt.tag_id WHERE rt.recipe_id = ? ORDER BY t.name COLLATE NOCASE",
    )
    .bind(id)
    .fetch_all(db)
    .await?;
    detail.ingredients = sqlx::query_as(
        "SELECT section, amount, amount_max, unit, food, note FROM ingredients WHERE recipe_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(db)
    .await?;
    detail.steps = sqlx::query_as(
        "SELECT text, timer_seconds FROM steps WHERE recipe_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(db)
    .await?;
    Ok(detail)
}

pub async fn category_id(
    tx: &mut SqliteConnection,
    name: Option<&str>,
) -> sqlx::Result<Option<i64>> {
    let Some(name) = name else { return Ok(None) };
    if let Some(id) = sqlx::query_scalar("SELECT id FROM categories WHERE name = ?")
        .bind(name)
        .fetch_optional(&mut *tx)
        .await?
    {
        return Ok(Some(id));
    }
    sqlx::query_scalar(
        "INSERT INTO categories (name, position) VALUES (?, (SELECT COALESCE(MAX(position), 0) + 1 FROM categories)) RETURNING id",
    )
    .bind(name)
    .fetch_one(&mut *tx)
    .await
    .map(Some)
}

/// Schreibt Zutaten, Schritte und Schlagwörter neu.
async fn write_parts(tx: &mut SqliteConnection, id: i64, r: &RecipeInput) -> sqlx::Result<()> {
    for clear in [
        "DELETE FROM ingredients WHERE recipe_id = ?",
        "DELETE FROM steps WHERE recipe_id = ?",
        "DELETE FROM recipe_tags WHERE recipe_id = ?",
    ] {
        sqlx::query(clear).bind(id).execute(&mut *tx).await?;
    }
    for (pos, i) in r.ingredients.iter().enumerate() {
        sqlx::query(
            "INSERT INTO ingredients (recipe_id, position, section, amount, amount_max, unit, food, note) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(id)
        .bind(pos as i64)
        .bind(&i.section)
        .bind(i.amount)
        .bind(i.amount_max)
        .bind(&i.unit)
        .bind(&i.food)
        .bind(&i.note)
        .execute(&mut *tx)
        .await?;
    }
    for (pos, s) in r.steps.iter().enumerate() {
        sqlx::query(
            "INSERT INTO steps (recipe_id, position, text, timer_seconds) VALUES (?, ?, ?, ?)",
        )
        .bind(id)
        .bind(pos as i64)
        .bind(&s.text)
        .bind(s.timer_seconds)
        .execute(&mut *tx)
        .await?;
    }
    for t in &r.tags {
        sqlx::query("INSERT INTO tags (name) VALUES (?) ON CONFLICT(name) DO NOTHING")
            .bind(t)
            .execute(&mut *tx)
            .await?;
        sqlx::query("INSERT OR IGNORE INTO recipe_tags (recipe_id, tag_id) SELECT ?, id FROM tags WHERE name = ?")
            .bind(id)
            .bind(t)
            .execute(&mut *tx)
            .await?;
    }
    // Schlagwörter, die niemand mehr benutzt, verschwinden
    sqlx::query("DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM recipe_tags)")
        .execute(&mut *tx)
        .await?;
    Ok(())
}

fn photos_json(r: &RecipeInput) -> String {
    serde_json::to_string(&r.photos).unwrap_or_else(|_| "[]".into())
}

fn nutrition_json(r: &RecipeInput) -> Option<String> {
    r.nutrition
        .flatten()
        .and_then(|n| serde_json::to_string(&n).ok())
}

/// Legt ein Rezept mit der Kennung `uid` an.
pub async fn insert(
    tx: &mut SqliteConnection,
    user: i64,
    r: &RecipeInput,
    uid: &str,
) -> ApiResult<Pushed> {
    let cat = category_id(tx, r.category.as_deref()).await?;
    let t = now();
    let seq = crate::sync::next_seq(tx).await?;
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO recipes (uid, version, seq, name, description, category_id, servings, servings_unit, prep_minutes, cook_minutes,
           source_url, source_name, image, photos, nutrition, notes, created_by, created_at, updated_at)
         VALUES (?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id",
    )
    .bind(uid)
    .bind(seq)
    .bind(&r.name)
    .bind(&r.description)
    .bind(cat)
    .bind(r.servings)
    .bind(&r.servings_unit)
    .bind(r.prep_minutes)
    .bind(r.cook_minutes)
    .bind(&r.source_url)
    .bind(&r.source_name)
    .bind(&r.image)
    .bind(photos_json(r))
    .bind(nutrition_json(r))
    .bind(&r.notes)
    .bind(user)
    .bind(t)
    .bind(t)
    .fetch_one(&mut *tx)
    .await?;
    write_parts(tx, id, r).await?;
    Ok(Pushed { version: 1, seq })
}

/// Inhalt eines Rezepts ersetzen; neue Version und Änderungsnummer.
pub async fn replace(tx: &mut SqliteConnection, id: i64, r: &RecipeInput) -> ApiResult<Pushed> {
    let cat = category_id(tx, r.category.as_deref()).await?;
    let seq = crate::sync::next_seq(tx).await?;
    let version = sqlx::query_scalar(
        "UPDATE recipes SET name = ?, description = ?, category_id = ?, servings = ?, servings_unit = ?,
           prep_minutes = ?, cook_minutes = ?, source_url = ?, source_name = ?, image = ?, photos = ?,
           nutrition = CASE WHEN ? THEN ? ELSE nutrition END, notes = ?, updated_at = ?,
           version = version + 1, seq = ?
         WHERE id = ? RETURNING version",
    )
    .bind(&r.name)
    .bind(&r.description)
    .bind(cat)
    .bind(r.servings)
    .bind(&r.servings_unit)
    .bind(r.prep_minutes)
    .bind(r.cook_minutes)
    .bind(&r.source_url)
    .bind(&r.source_name)
    .bind(&r.image)
    .bind(photos_json(r))
    .bind(r.nutrition.is_some())
    .bind(nutrition_json(r))
    .bind(&r.notes)
    .bind(now())
    .bind(seq)
    .bind(id)
    .fetch_one(&mut *tx)
    .await?;
    write_parts(tx, id, r).await?;
    Ok(Pushed { version, seq })
}

/// Rezept löschen und für die Geräte eine Löschmarke setzen (auch für seine Plan-Einträge).
pub async fn remove(tx: &mut SqliteConnection, id: i64) -> sqlx::Result<String> {
    let plan: Vec<String> = sqlx::query_scalar("SELECT uid FROM meal_plan WHERE recipe_id = ?")
        .bind(id)
        .fetch_all(&mut *tx)
        .await?;
    let (name, uid): (String, String) =
        sqlx::query_as("DELETE FROM recipes WHERE id = ? RETURNING name, uid")
            .bind(id)
            .fetch_one(&mut *tx)
            .await?;
    sqlx::query("DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM recipe_tags)")
        .execute(&mut *tx)
        .await?;
    crate::sync::tombstone(tx, "recipe", &uid).await?;
    for p in plan {
        crate::sync::tombstone(tx, "plan", &p).await?;
    }
    Ok(name)
}

#[derive(Deserialize)]
pub struct ImportUrl {
    url: String,
}

pub async fn import_url(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(req): Json<ImportUrl>,
) -> ApiResult<Json<crate::import::Draft>> {
    user.editor()?;
    if req.url.len() > 2000 {
        return Err(ApiError::bad_request("invalid_url"));
    }
    Ok(Json(crate::import::from_url(&state, &req.url).await?))
}

#[derive(Serialize)]
pub struct Uploaded {
    image: String,
}

/// Foto hochladen (rohe Bilddaten im Rumpf); der Name kommt dann ins Rezept.
pub async fn upload_image(
    State(state): State<AppState>,
    user: CurrentUser,
    body: axum::body::Bytes,
) -> ApiResult<Json<Uploaded>> {
    user.editor()?;
    let image = crate::images::store(&state.cfg.images_dir(), body.to_vec()).await?;
    Ok(Json(Uploaded { image }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validation() {
        let dir = tempfile::tempdir().unwrap();
        let ok = RecipeInput {
            name: "  Suppe ".into(),
            tags: vec!["vegan".into(), "Vegan".into(), " ".into()],
            ingredients: vec![Ingredient {
                food: "Kürbis".into(),
                amount: Some(1.0),
                ..Ingredient::default()
            }],
            steps: vec![StepInput::new("Kochen".into()), StepInput::new(" ".into())],
            ..RecipeInput::default()
        }
        .validate(dir.path())
        .unwrap();
        assert_eq!(ok.name, "Suppe");
        assert_eq!(ok.tags, vec!["vegan"]);
        assert_eq!(ok.steps.len(), 1);
        let bad = RecipeInput {
            name: "x".into(),
            image: Some("../../etc/passwd".into()),
            ..RecipeInput::default()
        };
        assert!(bad.validate(dir.path()).is_err());
        let bad = RecipeInput {
            name: "x".into(),
            source_url: Some("javascript:alert(1)".into()),
            ..RecipeInput::default()
        };
        assert!(bad.validate(dir.path()).is_err());
        assert!(RecipeInput::default().validate(dir.path()).is_err());
    }
}
