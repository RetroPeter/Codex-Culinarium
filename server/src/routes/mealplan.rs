//! Wochenplan des Haushalts und die daraus summierten Zutaten.

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult};
use crate::now;
use crate::routes::admin::audit;
use crate::state::AppState;
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};

const MEALS: &[&str] = &["breakfast", "lunch", "dinner", "snack"];

/// „JJJJ-MM-TT“ mit plausiblen Werten
fn valid_day(d: &str) -> bool {
    let b = d.as_bytes();
    if b.len() != 10 || b[4] != b'-' || b[7] != b'-' {
        return false;
    }
    let num = |s: &str| s.parse::<u32>().ok();
    match (num(&d[0..4]), num(&d[5..7]), num(&d[8..10])) {
        (Some(y), Some(m), Some(day)) => {
            (2000..=2200).contains(&y) && (1..=12).contains(&m) && (1..=31).contains(&day)
        }
        _ => false,
    }
}

#[derive(Deserialize)]
pub struct Range {
    from: String,
    to: String,
}

impl Range {
    fn check(&self) -> ApiResult<()> {
        if valid_day(&self.from) && valid_day(&self.to) && self.from <= self.to {
            Ok(())
        } else {
            Err(ApiError::bad_request("invalid_range"))
        }
    }
}

#[derive(Serialize, sqlx::FromRow)]
pub struct Entry {
    id: i64,
    day: String,
    meal: String,
    recipe_id: Option<i64>,
    recipe_name: Option<String>,
    image: Option<String>,
    note: String,
    servings: Option<f64>,
    recipe_servings: Option<f64>,
    prep_minutes: Option<i64>,
    cook_minutes: Option<i64>,
    position: i64,
}

pub async fn list(
    State(state): State<AppState>,
    _: CurrentUser,
    Query(r): Query<Range>,
) -> ApiResult<Json<Vec<Entry>>> {
    r.check()?;
    Ok(Json(
        sqlx::query_as(
            "SELECT m.id, m.day, m.meal, m.recipe_id, r.name AS recipe_name, r.image, m.note, m.servings,
               r.servings AS recipe_servings, r.prep_minutes, r.cook_minutes, m.position
             FROM meal_plan m LEFT JOIN recipes r ON r.id = m.recipe_id
             WHERE m.day BETWEEN ? AND ?
             ORDER BY m.day, CASE m.meal WHEN 'breakfast' THEN 0 WHEN 'lunch' THEN 1 WHEN 'dinner' THEN 2 ELSE 3 END, m.position, m.id",
        )
        .bind(&r.from)
        .bind(&r.to)
        .fetch_all(&state.db)
        .await?,
    ))
}

#[derive(Deserialize)]
pub struct EntryInput {
    day: Option<String>,
    meal: Option<String>,
    recipe_id: Option<i64>,
    note: Option<String>,
    servings: Option<f64>,
    position: Option<i64>,
}

/// Prüfung für Einträge vom Gerät (Abgleich)
pub fn check_fields(day: &str, meal: &str, note: &str, servings: Option<f64>) -> ApiResult<()> {
    check(&EntryInput {
        day: Some(day.to_owned()),
        meal: Some(meal.to_owned()),
        recipe_id: None,
        note: Some(note.to_owned()),
        servings,
        position: None,
    })
}

fn check(e: &EntryInput) -> ApiResult<()> {
    if e.day.as_deref().is_some_and(|d| !valid_day(d))
        || e.meal.as_deref().is_some_and(|m| !MEALS.contains(&m))
        || e.note
            .as_deref()
            .is_some_and(|n| n.chars().count() > 300 || n.chars().any(char::is_control))
        || e.servings.is_some_and(|s| !(s > 0.0 && s <= 1000.0))
    {
        return Err(ApiError::bad_request("invalid_entry"));
    }
    Ok(())
}

pub async fn create(
    State(state): State<AppState>,
    user: CurrentUser,
    Json(e): Json<EntryInput>,
) -> ApiResult<(StatusCode, Json<serde_json::Value>)> {
    check(&e)?;
    let (Some(day), Some(meal)) = (&e.day, &e.meal) else {
        return Err(ApiError::bad_request("invalid_entry"));
    };
    let note = e.note.as_deref().unwrap_or_default().trim();
    if e.recipe_id.is_none() && note.is_empty() {
        return Err(ApiError::bad_request("invalid_entry"));
    }
    let mut tx = state.db.begin().await?;
    let seq = crate::sync::next_seq(&mut tx).await?;
    let id: i64 = sqlx::query_scalar(
        "INSERT INTO meal_plan (uid, seq, updated_at, day, meal, recipe_id, note, servings, position, created_by, created_at)
         SELECT ?, ?, ?, ?, ?, ?, ?, ?, (SELECT COALESCE(MAX(position), 0) + 1 FROM meal_plan WHERE day = ? AND meal = ?), ?, ?
         WHERE ? IS NULL OR EXISTS (SELECT 1 FROM recipes WHERE id = ?) RETURNING id",
    )
    .bind(crate::sync::new_uid())
    .bind(seq)
    .bind(now())
    .bind(day)
    .bind(meal)
    .bind(e.recipe_id)
    .bind(note)
    .bind(e.servings)
    .bind(day)
    .bind(meal)
    .bind(user.id)
    .bind(now())
    .bind(e.recipe_id)
    .bind(e.recipe_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or(ApiError::not_found("recipe_not_found"))?;
    tx.commit().await?;
    audit(&state.db, user.id, "mealplan_added", day).await;
    Ok((StatusCode::CREATED, Json(serde_json::json!({ "id": id }))))
}

/// Verschieben (Tag, Mahlzeit, Position) und Portionen oder Notiz ändern
pub async fn update(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
    Json(e): Json<EntryInput>,
) -> ApiResult<StatusCode> {
    check(&e)?;
    let mut tx = state.db.begin().await?;
    let seq = crate::sync::next_seq(&mut tx).await?;
    let done = sqlx::query(
        "UPDATE meal_plan SET day = COALESCE(?, day), meal = COALESCE(?, meal), note = COALESCE(?, note),
           servings = CASE WHEN ? THEN ? ELSE servings END, position = COALESCE(?, position),
           seq = ?, updated_at = ? WHERE id = ?",
    )
    .bind(&e.day)
    .bind(&e.meal)
    .bind(e.note.as_deref().map(str::trim))
    .bind(e.servings.is_some())
    .bind(e.servings)
    .bind(e.position)
    .bind(seq)
    .bind(now())
    .bind(id)
    .execute(&mut *tx)
    .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found("entry_not_found"));
    }
    tx.commit().await?;
    audit(&state.db, user.id, "mealplan_changed", id.to_string()).await;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete(
    State(state): State<AppState>,
    user: CurrentUser,
    Path(id): Path<i64>,
) -> ApiResult<StatusCode> {
    let mut tx = state.db.begin().await?;
    let uid: String = sqlx::query_scalar("DELETE FROM meal_plan WHERE id = ? RETURNING uid")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(ApiError::not_found("entry_not_found"))?;
    crate::sync::tombstone(&mut tx, "plan", &uid).await?;
    tx.commit().await?;
    audit(&state.db, user.id, "mealplan_removed", id.to_string()).await;
    Ok(StatusCode::NO_CONTENT)
}

/// Zutat, Einheit, Menge, Portionen des Rezepts, geplante Portionen, Rezeptname
type PlannedRow = (String, String, Option<f64>, f64, Option<f64>, String);

#[derive(Serialize, Debug, PartialEq)]
pub struct Needed {
    food: String,
    unit: String,
    /// Summe; fehlt, wenn ein Rezept die Zutat ohne Menge nennt („Salz“)
    amount: Option<f64>,
    recipes: Vec<String>,
}

/// Alle Zutaten der geplanten Rezepte im Zeitraum, nach Portionen umgerechnet und
/// gleiche Zutat mit gleicher Einheit zusammengezählt.
pub async fn ingredients(
    State(state): State<AppState>,
    _: CurrentUser,
    Query(r): Query<Range>,
) -> ApiResult<Json<Vec<Needed>>> {
    r.check()?;
    let rows: Vec<PlannedRow> = sqlx::query_as(
        "SELECT i.food, i.unit, i.amount, r.servings, m.servings, r.name
         FROM meal_plan m JOIN recipes r ON r.id = m.recipe_id JOIN ingredients i ON i.recipe_id = r.id
         WHERE m.day BETWEEN ? AND ? ORDER BY m.day, i.position",
    )
    .bind(&r.from)
    .bind(&r.to)
    .fetch_all(&state.db)
    .await?;
    Ok(Json(sum_up(rows)))
}

fn sum_up(rows: Vec<PlannedRow>) -> Vec<Needed> {
    let mut out: Vec<Needed> = Vec::new();
    for (food, unit, amount, base, planned, recipe) in rows {
        let factor = planned.map_or(1.0, |p| p / base.max(0.001));
        let scaled = amount.map(|a| a * factor);
        match out
            .iter_mut()
            .find(|n| n.food.to_lowercase() == food.to_lowercase() && n.unit == unit)
        {
            Some(n) => {
                n.amount = match (n.amount, scaled) {
                    (Some(a), Some(b)) => Some(a + b),
                    _ => None,
                };
                if !n.recipes.contains(&recipe) {
                    n.recipes.push(recipe);
                }
            }
            None => out.push(Needed {
                food,
                unit,
                amount: scaled,
                recipes: vec![recipe],
            }),
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn days() {
        assert!(valid_day("2026-12-20"));
        assert!(!valid_day("2026-13-01"));
        assert!(!valid_day("20-12-2026"));
        assert!(!valid_day("2026-12-2x"));
    }

    #[test]
    fn sums_and_scales() {
        let rows = vec![
            (
                "Zwiebeln".into(),
                "".into(),
                Some(2.0),
                4.0,
                Some(2.0),
                "Suppe".into(),
            ),
            (
                "zwiebeln".into(),
                "".into(),
                Some(1.0),
                2.0,
                None,
                "Spätzle".into(),
            ),
            ("Salz".into(), "".into(), None, 4.0, None, "Suppe".into()),
            (
                "Salz".into(),
                "".into(),
                Some(1.0),
                4.0,
                None,
                "Spätzle".into(),
            ),
        ];
        let s = sum_up(rows);
        assert_eq!(s.len(), 2);
        assert_eq!(s[0].amount, Some(2.0));
        assert_eq!(s[0].recipes, vec!["Suppe", "Spätzle"]);
        assert_eq!(s[1].amount, None);
    }
}
