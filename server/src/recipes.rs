//! Rezepte: Liste mit Suche, Einzelansicht, Anlegen/Ändern/Löschen und Persönliches
//! (Favorit, „Will ich kochen“, Bewertung, gekocht).

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::parse::{self, Ingredient};
use crate::routes::admin::audit;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::{SqliteConnection, SqlitePool};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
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

fn one_line(s: &str, max: usize) -> bool {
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
        self.photos.dedup();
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

#[derive(Serialize, sqlx::FromRow)]
pub struct Summary {
    id: i64,
    uid: String,
    version: i64,
    name: String,
    category_id: Option<i64>,
    image: Option<String>,
    servings: f64,
    servings_unit: String,
    prep_minutes: Option<i64>,
    cook_minutes: Option<i64>,
    favorite: bool,
    want_to_cook: bool,
    rating: Option<i64>,
    cooked_count: i64,
    last_cooked: Option<i64>,
    created_at: i64,
    updated_at: i64,
    #[sqlx(skip)]
    tags: Vec<String>,
}

/// Höchstzahl weiterer Fotos je Rezept
pub const MAX_PHOTOS: usize = 12;

#[derive(Serialize)]
pub struct Detail {
    #[serde(flatten)]
    summary: Summary,
    photos: Vec<String>,
    /// Immer im JSON (auch `null`), damit Apps einen älteren Server erkennen
    nutrition: Option<Nutrition>,
    category: Option<String>,
    description: String,
    source_url: Option<String>,
    source_name: Option<String>,
    notes: String,
    created_by: Option<String>,
    ingredients: Vec<Ingredient>,
    steps: Vec<StepInput>,
}

#[derive(Deserialize)]
pub struct ListQuery {
    q: Option<String>,
    category: Option<i64>,
    tag: Option<String>,
    /// favorites | want
    filter: Option<String>,
}

const SUMMARY_SELECT: &str =
    "SELECT r.id, r.uid, r.version, r.name, r.category_id, r.image, r.servings, r.servings_unit,
    r.prep_minutes, r.cook_minutes,
    COALESCE(u.favorite, 0) AS favorite, COALESCE(u.want_to_cook, 0) AS want_to_cook, u.rating,
    COALESCE(u.cooked_count, 0) AS cooked_count, u.last_cooked, r.created_at, r.updated_at
    FROM recipes r LEFT JOIN user_recipes u ON u.recipe_id = r.id AND u.user_id = ?";

/// Suchbegriff für FTS5 (Trigramme): jedes Wort muss irgendwo vorkommen, auch mitten im Wort.
/// Wörter unter drei Zeichen kann ein Trigramm-Index nicht finden; sie fallen weg.
fn fts_query(q: &str) -> Option<String> {
    let terms: Vec<String> = q
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| w.chars().count() >= 3)
        .take(10)
        .map(|w| format!("\"{w}\""))
        .collect();
    (!terms.is_empty()).then(|| terms.join(" AND "))
}

async fn tags_of(db: &SqlitePool, id: i64) -> sqlx::Result<Vec<String>> {
    sqlx::query_scalar(
        "SELECT t.name FROM recipe_tags rt JOIN tags t ON t.id = rt.tag_id WHERE rt.recipe_id = ? ORDER BY t.name COLLATE NOCASE",
    )
    .bind(id)
    .fetch_all(db)
    .await
}

pub async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Query(q): Query<ListQuery>,
) -> ApiResult<Json<Vec<Summary>>> {
    let mut sql = format!("{SUMMARY_SELECT} WHERE 1 = 1");
    let typed = q.q.as_deref().map(str::trim).filter(|t| !t.is_empty());
    let search = typed.and_then(fts_query);
    // Nur kurze Wörter („Ei“): einfache Suche im Namen
    let short = typed.filter(|_| search.is_none()).map(|t| {
        format!(
            "%{}%",
            t.replace('\\', "\\\\")
                .replace('%', "\\%")
                .replace('_', "\\_")
        )
    });
    if search.is_some() {
        sql.push_str(" AND r.id IN (SELECT rowid FROM recipe_search WHERE recipe_search MATCH ?)");
    }
    if short.is_some() {
        sql.push_str(" AND r.name LIKE ? ESCAPE '\\'");
    }
    if q.category.is_some() {
        sql.push_str(" AND r.category_id = ?");
    }
    if q.tag.is_some() {
        sql.push_str(" AND r.id IN (SELECT rt.recipe_id FROM recipe_tags rt JOIN tags t ON t.id = rt.tag_id WHERE t.name = ?)");
    }
    match q.filter.as_deref() {
        Some("favorites") => sql.push_str(" AND u.favorite = 1"),
        Some("want") => sql.push_str(" AND u.want_to_cook = 1"),
        _ => {}
    }
    sql.push_str(" ORDER BY r.name COLLATE NOCASE");
    // Nur feste Bausteine von oben; alle Eingaben gehen als Parameter hinein
    let mut query = sqlx::query_as::<_, Summary>(sqlx::AssertSqlSafe(sql)).bind(user.id);
    if let Some(s) = &search {
        query = query.bind(s);
    }
    if let Some(s) = &short {
        query = query.bind(s);
    }
    if let Some(c) = q.category {
        query = query.bind(c);
    }
    if let Some(t) = &q.tag {
        query = query.bind(t.trim());
    }
    let mut items = query.fetch_all(&state.db).await?;
    // Schlagwörter aller Rezepte in einem Rutsch
    let rows: Vec<(i64, String)> = sqlx::query_as(
        "SELECT rt.recipe_id, t.name FROM recipe_tags rt JOIN tags t ON t.id = rt.tag_id ORDER BY t.name COLLATE NOCASE",
    )
    .fetch_all(&state.db)
    .await?;
    let mut by_recipe: std::collections::HashMap<i64, Vec<String>> =
        std::collections::HashMap::new();
    for (id, name) in rows {
        by_recipe.entry(id).or_default().push(name);
    }
    for item in &mut items {
        item.tags = by_recipe.remove(&item.id).unwrap_or_default();
    }
    Ok(Json(items))
}

/// Kategorie, Beschreibung, Quelle, Notizen, angelegt von, weitere Fotos (JSON), Nährwerte (JSON)
type DetailRow = (
    Option<String>,
    String,
    Option<String>,
    Option<String>,
    String,
    Option<String>,
    String,
    Option<String>,
);

pub async fn load(db: &SqlitePool, user: i64, id: i64) -> ApiResult<Detail> {
    let mut summary: Summary = sqlx::query_as(sqlx::AssertSqlSafe(format!(
        "{SUMMARY_SELECT} WHERE r.id = ?"
    )))
    .bind(user)
    .bind(id)
    .fetch_optional(db)
    .await?
    .ok_or(ApiError::not_found("recipe_not_found"))?;
    summary.tags = tags_of(db, id).await?;
    let (category, description, source_url, source_name, notes, created_by, photos, nutrition): DetailRow =
        sqlx::query_as(
        "SELECT c.name, r.description, r.source_url, r.source_name, r.notes, us.display_name, r.photos, r.nutrition
         FROM recipes r LEFT JOIN categories c ON c.id = r.category_id LEFT JOIN users us ON us.id = r.created_by
         WHERE r.id = ?",
    )
    .bind(id)
    .fetch_one(db)
    .await?;
    let ingredients = sqlx::query_as::<_, (String, Option<f64>, Option<f64>, String, String, String)>(
        "SELECT section, amount, amount_max, unit, food, note FROM ingredients WHERE recipe_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(db)
    .await?
    .into_iter()
    .map(|(section, amount, amount_max, unit, food, note)| Ingredient {
        section,
        amount,
        amount_max,
        unit,
        food,
        note,
    })
    .collect();
    let steps = sqlx::query_as::<_, (String, Option<i64>)>(
        "SELECT text, timer_seconds FROM steps WHERE recipe_id = ? ORDER BY position",
    )
    .bind(id)
    .fetch_all(db)
    .await?
    .into_iter()
    .map(|(text, timer_seconds)| StepInput {
        text,
        timer_seconds,
    })
    .collect();
    Ok(Detail {
        summary,
        photos: serde_json::from_str(&photos).unwrap_or_default(),
        nutrition: nutrition.and_then(|n| serde_json::from_str(&n).ok()),
        category,
        description,
        source_url,
        source_name,
        notes,
        created_by,
        ingredients,
        steps,
    })
}

pub async fn get_one(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Json<Detail>> {
    Ok(Json(load(&state.db, user.id, id).await?))
}

async fn category_id(tx: &mut SqliteConnection, name: Option<&str>) -> sqlx::Result<Option<i64>> {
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

/// Schreibt Zutaten, Schritte, Schlagwörter und den Suchindex neu.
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
    index(tx, id).await
}

/// Suchindex eines Rezepts aus der Datenbank neu aufbauen.
pub async fn index(tx: &mut SqliteConnection, id: i64) -> sqlx::Result<()> {
    sqlx::query("DELETE FROM recipe_search WHERE rowid = ?")
        .bind(id)
        .execute(&mut *tx)
        .await?;
    sqlx::query(
        "INSERT INTO recipe_search (rowid, name, description, ingredients, tags)
         SELECT r.id, r.name, r.description,
           COALESCE((SELECT group_concat(food, ' ') FROM ingredients WHERE recipe_id = r.id), ''),
           COALESCE((SELECT group_concat(t.name, ' ') FROM recipe_tags rt JOIN tags t ON t.id = rt.tag_id WHERE rt.recipe_id = r.id), '')
         FROM recipes r WHERE r.id = ?",
    )
    .bind(id)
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

/// Legt ein Rezept mit der Kennung `uid` an (auch vom Abgleich und vom Datei-Import genutzt).
pub async fn insert(
    db: &SqlitePool,
    user: Option<i64>,
    r: &RecipeInput,
    uid: &str,
) -> ApiResult<i64> {
    let mut tx = db.begin().await?;
    let cat = category_id(&mut tx, r.category.as_deref()).await?;
    let t = now();
    let seq = crate::sync::next_seq(&mut tx).await?;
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
    write_parts(&mut tx, id, r).await?;
    tx.commit().await?;
    Ok(id)
}

pub async fn create(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(input): Json<RecipeInput>,
) -> ApiResult<(StatusCode, Json<Detail>)> {
    user.editor()?;
    let r = input.validate(&state.cfg.images_dir())?;
    let id = insert(&state.db, Some(user.id), &r, &crate::sync::new_uid()).await?;
    audit(&state.db, user.id, "recipe_created", &r.name).await;
    Ok((
        StatusCode::CREATED,
        Json(load(&state.db, user.id, id).await?),
    ))
}

pub async fn update(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(input): Json<RecipeInput>,
) -> ApiResult<Json<Detail>> {
    user.editor()?;
    let r = input.validate(&state.cfg.images_dir())?;
    replace(&state.db, id, &r).await?;
    audit(&state.db, user.id, "recipe_changed", &r.name).await;
    Ok(Json(load(&state.db, user.id, id).await?))
}

/// Inhalt eines Rezepts ersetzen; neue Version und Änderungsnummer.
pub async fn replace(db: &SqlitePool, id: i64, r: &RecipeInput) -> ApiResult<()> {
    let mut tx = db.begin().await?;
    let cat = category_id(&mut tx, r.category.as_deref()).await?;
    let seq = crate::sync::next_seq(&mut tx).await?;
    let updated = sqlx::query(
        "UPDATE recipes SET name = ?, description = ?, category_id = ?, servings = ?, servings_unit = ?,
           prep_minutes = ?, cook_minutes = ?, source_url = ?, source_name = ?, image = ?, photos = ?,
           nutrition = CASE WHEN ? THEN ? ELSE nutrition END, notes = ?, updated_at = ?,
           version = version + 1, seq = ?
         WHERE id = ?",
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
    .execute(&mut *tx)
    .await?
    .rows_affected();
    if updated == 0 {
        return Err(ApiError::not_found("recipe_not_found"));
    }
    write_parts(&mut tx, id, r).await?;
    tx.commit().await?;
    Ok(())
}

pub async fn delete(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    user.editor()?;
    let name = remove(&state.db, id).await?;
    audit(&state.db, user.id, "recipe_deleted", name).await;
    Ok(StatusCode::NO_CONTENT)
}

/// Rezept löschen und für die Geräte eine Löschmarke setzen (auch für seine Plan-Einträge).
pub async fn remove(db: &SqlitePool, id: i64) -> ApiResult<String> {
    let mut tx = db.begin().await?;
    let plan: Vec<String> = sqlx::query_scalar("SELECT uid FROM meal_plan WHERE recipe_id = ?")
        .bind(id)
        .fetch_all(&mut *tx)
        .await?;
    let (name, uid): (String, String) =
        sqlx::query_as("DELETE FROM recipes WHERE id = ? RETURNING name, uid")
            .bind(id)
            .fetch_optional(&mut *tx)
            .await?
            .ok_or(ApiError::not_found("recipe_not_found"))?;
    sqlx::query("DELETE FROM recipe_search WHERE rowid = ?")
        .bind(id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM recipe_tags)")
        .execute(&mut *tx)
        .await?;
    crate::sync::tombstone(&mut tx, "recipe", &uid).await?;
    for p in plan {
        crate::sync::tombstone(&mut tx, "plan", &p).await?;
    }
    tx.commit().await?;
    Ok(name)
}

#[derive(Deserialize)]
pub struct Mine {
    favorite: Option<bool>,
    want_to_cook: Option<bool>,
    /// 0 löscht die Bewertung
    rating: Option<i64>,
}

/// Favorit, „Will ich kochen“ und Bewertung des angemeldeten Benutzers
pub async fn put_mine(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(m): Json<Mine>,
) -> ApiResult<Json<Detail>> {
    if m.rating.is_some_and(|r| !(0..=5).contains(&r)) {
        return Err(ApiError::bad_request("invalid_rating"));
    }
    exists(&state.db, id).await?;
    sqlx::query(
        "INSERT INTO user_recipes (user_id, recipe_id) VALUES (?, ?) ON CONFLICT DO NOTHING",
    )
    .bind(user.id)
    .bind(id)
    .execute(&state.db)
    .await?;
    let mut tx = state.db.begin().await?;
    let seq = crate::sync::next_seq(&mut tx).await?;
    sqlx::query(
        "UPDATE user_recipes SET
           favorite = COALESCE(?, favorite),
           want_to_cook = COALESCE(?, want_to_cook),
           rating = CASE WHEN ? THEN NULLIF(?, 0) ELSE rating END,
           updated_at = ?, seq = ?
         WHERE user_id = ? AND recipe_id = ?",
    )
    .bind(m.favorite)
    .bind(m.want_to_cook)
    .bind(m.rating.is_some())
    .bind(m.rating)
    .bind(now())
    .bind(seq)
    .bind(user.id)
    .bind(id)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(Json(load(&state.db, user.id, id).await?))
}

async fn exists(db: &SqlitePool, id: i64) -> ApiResult<()> {
    sqlx::query_scalar::<_, i64>("SELECT id FROM recipes WHERE id = ?")
        .bind(id)
        .fetch_optional(db)
        .await?
        .map(|_| ())
        .ok_or(ApiError::not_found("recipe_not_found"))
}

/// „Gekocht“: zählt mit und nimmt das Rezept von „Will ich kochen“.
pub async fn cooked(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<Json<Detail>> {
    exists(&state.db, id).await?;
    let mut tx = state.db.begin().await?;
    let seq = crate::sync::next_seq(&mut tx).await?;
    sqlx::query(
        "INSERT INTO user_recipes (user_id, recipe_id, cooked_count, last_cooked, updated_at, seq) VALUES (?, ?, 1, ?, ?, ?)
         ON CONFLICT(user_id, recipe_id) DO UPDATE SET cooked_count = cooked_count + 1, last_cooked = excluded.last_cooked,
           want_to_cook = 0, updated_at = excluded.updated_at, seq = excluded.seq",
    )
    .bind(user.id)
    .bind(id)
    .bind(now())
    .bind(now())
    .bind(seq)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(Json(load(&state.db, user.id, id).await?))
}

#[derive(Deserialize)]
pub struct Lines {
    text: String,
}

/// Zutaten als Text („250 g Mehl“ je Zeile) in Felder zerlegen; für den Editor.
pub async fn parse_ingredients(
    _: CurrentUser,
    Json(l): Json<Lines>,
) -> ApiResult<Json<Vec<Ingredient>>> {
    if l.text.len() > 50_000 {
        return Err(ApiError::bad_request("too_large"));
    }
    Ok(Json(parse::ingredient_lines(&l.text)))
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
    fn search_terms() {
        assert_eq!(
            fts_query("Kürbis Sup").as_deref(),
            Some("\"Kürbis\" AND \"Sup\"")
        );
        assert_eq!(fts_query("\"; DROP"), Some("\"DROP\"".to_owned()));
        assert_eq!(fts_query("  a b"), None);
    }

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
