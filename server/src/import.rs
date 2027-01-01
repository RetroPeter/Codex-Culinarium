//! Rezept-Import aus einer Webseite: lädt die Seite sicher (keine internen Adressen) und liest
//! die schema.org-Angaben (JSON-LD), die fast alle Rezeptseiten für Suchmaschinen mitliefern.

use crate::error::{ApiError, ApiResult};
use crate::netguard::Net;
use crate::parse::{self, Ingredient};
use crate::recipes::{Nutrition, RecipeInput, StepInput};
use crate::state::AppState;
use axum::http::StatusCode;
use futures_util::StreamExt;
use serde_json::Value;
use std::net::{IpAddr, SocketAddr};
use std::time::Duration;

const MAX_PAGE: usize = 6 * 1024 * 1024;
const MAX_REDIRECTS: usize = 5;

/// Adressen, die der Import nie abrufen darf: Heimnetz, eigener Rechner, Sonderbereiche.
fn blocked_nets() -> Vec<Net> {
    let mut v = crate::netguard::private_nets();
    v.extend(
        [
            "0.0.0.0/8",
            "192.0.0.0/24",
            "192.0.2.0/24",
            "198.18.0.0/15",
            "198.51.100.0/24",
            "203.0.113.0/24",
            "224.0.0.0/4",
            "240.0.0.0/4",
            "::/128",
            // NAT64 und 6to4: IPv6-Hüllen um IPv4-Adressen, auch solche im Heimnetz
            "64:ff9b::/96",
            "64:ff9b:1::/48",
            "2002::/16",
            "2001:db8::/32",
            "ff00::/8",
        ]
        .into_iter()
        .filter_map(Net::parse),
    );
    v
}

pub fn is_public(ip: IpAddr) -> bool {
    !blocked_nets().iter().any(|n| n.contains(ip))
}

fn fail(code: &'static str) -> ApiError {
    ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, code)
}

/// Prüft eine Adresse und löst sie zu öffentlichen IPs auf.
async fn resolve(url: &url::Url, allow_private: bool) -> ApiResult<Vec<SocketAddr>> {
    if !matches!(url.scheme(), "http" | "https")
        || !url.username().is_empty()
        || url.password().is_some()
    {
        return Err(fail("invalid_url"));
    }
    let host = url.host_str().ok_or_else(|| fail("invalid_url"))?;
    let port = url
        .port_or_known_default()
        .ok_or_else(|| fail("invalid_url"))?;
    let addrs: Vec<SocketAddr> = tokio::time::timeout(
        Duration::from_secs(5),
        tokio::net::lookup_host((host.trim_start_matches('[').trim_end_matches(']'), port)),
    )
    .await
    .map_err(|_| fail("unreachable"))?
    .map_err(|_| fail("unreachable"))?
    .collect();
    if addrs.is_empty() {
        return Err(fail("unreachable"));
    }
    // Alle müssen öffentlich sein, sonst könnte eine zweite Auflösung ins Heimnetz zeigen
    if !allow_private && addrs.iter().any(|a| !is_public(a.ip())) {
        return Err(fail("address_not_allowed"));
    }
    Ok(addrs)
}

/// Lädt eine Adresse mit Größengrenze. Weiterleitungen werden einzeln geprüft, und jede
/// Verbindung geht genau an die vorher geprüfte IP (kein Umweg über eine neue DNS-Antwort).
pub async fn fetch(
    state: &AppState,
    raw: &str,
    max: usize,
    accept: &str,
    referer: Option<&str>,
) -> ApiResult<(url::Url, Vec<u8>, String)> {
    let mut url = url::Url::parse(raw.trim()).map_err(|_| fail("invalid_url"))?;
    for _ in 0..=MAX_REDIRECTS {
        let addrs = resolve(&url, state.cfg.import_allow_private).await?;
        let host = url.host_str().unwrap_or_default().to_owned();
        let client = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(20))
            .connect_timeout(Duration::from_secs(8))
            .resolve_to_addrs(&host, &addrs)
            .user_agent(BROWSER_AGENT)
            .build()
            .map_err(|_| ApiError::INTERNAL)?;
        let mut req = client
            .get(url.clone())
            .header("Accept", accept)
            .header("Accept-Language", "de,en;q=0.8");
        if let Some(r) = referer {
            req = req.header("Referer", r);
        }
        let res = req.send().await.map_err(|_| fail("unreachable"))?;
        if res.status().is_redirection() {
            let next = res
                .headers()
                .get(reqwest::header::LOCATION)
                .and_then(|v| v.to_str().ok())
                .and_then(|l| url.join(l).ok())
                .ok_or_else(|| fail("unreachable"))?;
            url = next;
            continue;
        }
        if !res.status().is_success() {
            return Err(fail("page_error"));
        }
        if res.content_length().is_some_and(|l| l > max as u64) {
            return Err(fail("too_large"));
        }
        let ctype = res
            .headers()
            .get(reqwest::header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_ascii_lowercase();
        let mut body = Vec::new();
        let mut stream = res.bytes_stream();
        while let Some(chunk) = stream.next().await {
            let chunk = chunk.map_err(|_| fail("unreachable"))?;
            if body.len() + chunk.len() > max {
                return Err(fail("too_large"));
            }
            body.extend_from_slice(&chunk);
        }
        return Ok((url, body, ctype));
    }
    Err(fail("unreachable"))
}

/// Entwurf aus dem Import; wird erst mit „Speichern“ zum Rezept.
#[derive(serde::Serialize)]
pub struct Draft {
    #[serde(flatten)]
    pub recipe: RecipeInput,
    /// Fehlen Zutaten oder Schritte, war die Seite kein vollständiges Rezept
    pub complete: bool,
}

/// Manche Seiten liefern Bilder nur an Browser aus.
const BROWSER_AGENT: &str = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36";
const ACCEPT_PAGE: &str = "text/html,application/xhtml+xml;q=0.9,*/*;q=0.8";
/// Ohne AVIF: das kann der Server nicht lesen, und Bildserver liefern es sonst bevorzugt.
const ACCEPT_IMAGE: &str = "image/jpeg,image/png,image/webp,image/gif;q=0.9,*/*;q=0.5";

pub async fn from_url(state: &AppState, raw: &str) -> ApiResult<Draft> {
    let (url, body, ctype) = fetch(state, raw, MAX_PAGE, ACCEPT_PAGE, None).await?;
    if !(ctype.is_empty() || ctype.contains("html") || ctype.contains("xml")) {
        return Err(fail("not_a_page"));
    }
    let html = String::from_utf8_lossy(&body);
    let mut recipe = parse_html(&html, &url).ok_or_else(|| fail("no_recipe_found"))?;
    // Foto übernehmen: erst das Rezeptbild, dann das Vorschaubild der Seite.
    // Klappt keins, bleibt das Rezept eben ohne.
    let mut candidates: Vec<String> = recipe.image_url.take().into_iter().collect();
    candidates.extend(meta(&html, "og:image").filter(|o| !candidates.contains(o)));
    for img in candidates {
        let Ok(abs) = url.join(&img) else { continue };
        let bytes = match fetch(
            state,
            abs.as_str(),
            crate::images::MAX_UPLOAD,
            ACCEPT_IMAGE,
            Some(url.as_str()),
        )
        .await
        {
            Ok((_, bytes, _)) => bytes,
            Err(e) => {
                tracing::info!("Import: Foto nicht ladbar ({})", e.code);
                continue;
            }
        };
        match crate::images::store(&state.cfg.images_dir(), bytes).await {
            Ok(name) => {
                recipe.image = Some(name);
                break;
            }
            Err(e) => tracing::info!("Import: Foto nicht lesbar ({})", e.code),
        }
    }
    let complete = !recipe.ingredients.is_empty() && !recipe.steps.is_empty();
    Ok(Draft { recipe, complete })
}

/// Sucht in einer Seite das Rezept (JSON-LD). Ohne Rezeptangaben: nur Titel und Bild der Seite.
pub fn parse_html(html: &str, url: &url::Url) -> Option<RecipeInput> {
    let site = url
        .host_str()
        .map(|h| h.trim_start_matches("www.").to_owned());
    for block in ld_json_blocks(html) {
        let Ok(value) = serde_json::from_str::<Value>(block.trim()) else {
            continue;
        };
        if let Some(r) = find_recipe(&value) {
            let mut input = from_schema(r);
            input.source_url = Some(url.to_string());
            input.source_name = publisher(&value).or(site.clone());
            return Some(input);
        }
    }
    // Rückfall: Seitentitel und Vorschaubild
    let title = meta(html, "og:title").or_else(|| title_tag(html))?;
    Some(RecipeInput {
        name: parse::clean(&title),
        description: meta(html, "og:description")
            .map(|d| parse::clean(&d))
            .unwrap_or_default(),
        image_url: meta(html, "og:image"),
        source_url: Some(url.to_string()),
        source_name: site,
        ..RecipeInput::default()
    })
}

/// Inhalte aller `<script type="application/ld+json">`-Blöcke
fn ld_json_blocks(html: &str) -> Vec<&str> {
    let lower = html.to_ascii_lowercase();
    let mut out = Vec::new();
    let mut pos = 0;
    while let Some(start) = lower[pos..].find("<script") {
        let start = pos + start;
        let Some(tag_end) = lower[start..].find('>').map(|e| start + e) else {
            break;
        };
        let tag = &lower[start..tag_end];
        let Some(close) = lower[tag_end..].find("</script").map(|e| tag_end + e) else {
            break;
        };
        if tag.contains("ld+json") {
            out.push(&html[tag_end + 1..close]);
        }
        pos = close + 8;
    }
    out
}

/// Ein schema.org-Rezept aus beliebigem JSON-LD (für den Datei-Import)
pub fn schema_recipe(v: &Value) -> Option<RecipeInput> {
    find_recipe(v).map(from_schema)
}

fn is_recipe(v: &Value) -> bool {
    match v.get("@type") {
        Some(Value::String(t)) => t.eq_ignore_ascii_case("recipe"),
        Some(Value::Array(a)) => a
            .iter()
            .any(|t| t.as_str().is_some_and(|t| t.eq_ignore_ascii_case("recipe"))),
        _ => false,
    }
}

fn find_recipe(v: &Value) -> Option<&Value> {
    match v {
        Value::Object(map) => {
            if is_recipe(v) {
                return Some(v);
            }
            for key in [
                "@graph",
                "mainEntity",
                "mainEntityOfPage",
                "itemListElement",
                "item",
            ] {
                if let Some(found) = map.get(key).and_then(find_recipe) {
                    return Some(found);
                }
            }
            None
        }
        Value::Array(items) => items.iter().find_map(find_recipe),
        _ => None,
    }
}

fn publisher(v: &Value) -> Option<String> {
    let mut stack = vec![v];
    while let Some(v) = stack.pop() {
        match v {
            Value::Object(map) => {
                if let Some(name) = map
                    .get("publisher")
                    .and_then(|p| p.get("name"))
                    .and_then(Value::as_str)
                {
                    return Some(parse::clean(name));
                }
                stack.extend(map.values());
            }
            Value::Array(a) => stack.extend(a),
            _ => {}
        }
    }
    None
}

fn text(v: Option<&Value>) -> String {
    match v {
        Some(Value::String(s)) => parse::clean(s),
        Some(Value::Number(n)) => n.to_string(),
        Some(Value::Array(a)) => a.first().map(|f| text(Some(f))).unwrap_or_default(),
        Some(Value::Object(o)) => text(o.get("name").or_else(|| o.get("text"))),
        _ => String::new(),
    }
}

fn strings(v: Option<&Value>) -> Vec<String> {
    match v {
        Some(Value::String(s)) => s
            .split(',')
            .map(parse::clean)
            .filter(|s| !s.is_empty())
            .collect(),
        Some(Value::Array(a)) => a
            .iter()
            .map(|x| text(Some(x)))
            .filter(|s| !s.is_empty())
            .collect(),
        _ => Vec::new(),
    }
}

fn image_of(v: Option<&Value>) -> Option<String> {
    match v? {
        Value::String(s) => Some(s.clone()),
        Value::Array(a) => a.iter().find_map(|x| image_of(Some(x))),
        Value::Object(o) => image_of(o.get("url").or_else(|| o.get("contentUrl"))),
        _ => None,
    }
}

/// „4 Portionen“, „4“, ["4", "4 servings"] → (4, „Portionen“)
fn yield_of(v: Option<&Value>) -> (Option<f64>, String) {
    let candidates: Vec<String> = match v {
        Some(Value::Array(a)) => a.iter().map(|x| text(Some(x))).collect(),
        Some(other) => vec![text(Some(other))],
        None => Vec::new(),
    };
    // Zahl aus dem ersten Eintrag mit Zahl, Einheit aus dem ersten mit Einheit („4“, „4 Portionen“)
    let mut amount = None;
    let mut unit = String::new();
    for c in &candidates {
        let ing = parse::ingredient(c);
        let Some(n) = ing.amount.filter(|n| *n > 0.0 && *n < 1000.0) else {
            continue;
        };
        amount.get_or_insert(n);
        if unit.is_empty() {
            unit = [ing.unit, ing.food]
                .into_iter()
                .filter(|s| !s.is_empty() && s.parse::<f64>().is_err())
                .collect::<Vec<_>>()
                .join(" ");
        }
    }
    (amount, unit)
}

fn steps_of(v: Option<&Value>, out: &mut Vec<StepInput>) {
    match v {
        Some(Value::String(s)) => {
            // Ein langer Text: in Absätze bzw. Zeilen teilen
            let cleaned = crate::import::decode_entities(s)
                .replace("<br", "\n<br")
                .replace("</p>", "\n");
            for line in cleaned.lines().map(parse::clean).filter(|l| !l.is_empty()) {
                out.push(StepInput::new(line));
            }
        }
        Some(Value::Array(items)) => {
            for item in items {
                steps_of(Some(item), out);
            }
        }
        Some(Value::Object(o)) => {
            let is_section = o
                .get("@type")
                .and_then(Value::as_str)
                .is_some_and(|t| t.eq_ignore_ascii_case("HowToSection"));
            if is_section || o.contains_key("itemListElement") {
                steps_of(o.get("itemListElement"), out);
            } else {
                let t = text(
                    o.get("text")
                        .or_else(|| o.get("name"))
                        .or_else(|| o.get("description")),
                );
                if !t.is_empty() {
                    out.push(StepInput::new(t));
                }
            }
        }
        _ => {}
    }
}

/// Erste Zahl eines Textes: „18,5 g“ → 18.5, „1.234 kcal“ → 1234
fn first_number(s: &str) -> Option<f64> {
    let start = s.find(|c: char| c.is_ascii_digit())?;
    let num: String = s[start..]
        .chars()
        .take_while(|c| c.is_ascii_digit() || matches!(c, '.' | ','))
        .collect();
    let num = num.trim_end_matches(['.', ',']);
    let thousands = num
        .split_once(['.', ','])
        .is_some_and(|(a, b)| !a.starts_with('0') && b.len() == 3);
    if thousands {
        num.replace(['.', ','], "").parse().ok()
    } else {
        num.replace(',', ".").parse().ok()
    }
}

/// Nährwerte je Portion (schema.org `NutritionInformation`). Angaben je 100 g passen nicht dazu
/// und werden ausgelassen.
fn nutrition_of(v: Option<&Value>) -> Option<Nutrition> {
    let n = match v? {
        Value::Array(a) => a.first()?,
        other => other,
    };
    let serving = text(n.get("servingSize")).to_lowercase().replace(' ', "");
    if serving.starts_with("100g") || serving.starts_with("100ml") {
        return None;
    }
    let value = |k: &str| first_number(&text(n.get(k))).filter(|v| *v <= 100_000.0);
    let energy = text(n.get("calories")).to_lowercase();
    // „1736 kJ (415 kcal)“: die Zahl vor „kcal“; nur Kilojoule: umrechnen
    let kcal = match energy.find("kcal") {
        Some(end) => energy[..end]
            .trim_end()
            .rsplit(|c: char| !(c.is_ascii_digit() || matches!(c, '.' | ',')))
            .next()
            .and_then(first_number)
            .or_else(|| first_number(&energy[end..])),
        None if energy.contains("kj") => first_number(&energy).map(|v| (v / 4.184).round()),
        None => first_number(&energy),
    };
    let found = Nutrition {
        kcal: kcal.filter(|v| *v > 0.0 && *v <= 100_000.0),
        protein: value("proteinContent"),
        fat: value("fatContent"),
        carbs: value("carbohydrateContent"),
    };
    // Manche Seiten liefern lauter Nullen statt „keine Angabe“
    let empty = [found.kcal, found.protein, found.fat, found.carbs]
        .into_iter()
        .flatten()
        .all(|v| v == 0.0);
    (!empty).then_some(found)
}

fn from_schema(r: &Value) -> RecipeInput {
    let (servings, servings_unit) = yield_of(r.get("recipeYield").or_else(|| r.get("yield")));
    let ingredients: Vec<Ingredient> =
        strings(r.get("recipeIngredient").or_else(|| r.get("ingredients")))
            .iter()
            .map(|l| parse::ingredient(l))
            .filter(|i| !i.food.is_empty())
            .collect();
    let mut steps = Vec::new();
    steps_of(r.get("recipeInstructions"), &mut steps);
    let minutes = |k: &str| {
        r.get(k)
            .and_then(Value::as_str)
            .and_then(parse::iso_minutes)
    };
    let (prep, cook) = (minutes("prepTime"), minutes("cookTime"));
    let cook = cook.or_else(|| {
        let total = minutes("totalTime")?;
        Some(total - prep.unwrap_or(0)).filter(|m| *m > 0)
    });
    let mut tags = strings(r.get("keywords"));
    tags.extend(strings(r.get("recipeCuisine")));
    tags.retain(|t| t.chars().count() <= 40);
    tags.dedup_by(|a, b| a.eq_ignore_ascii_case(b));
    tags.truncate(12);
    RecipeInput {
        name: text(r.get("name")),
        description: text(r.get("description")),
        category: strings(r.get("recipeCategory")).into_iter().next(),
        servings: servings.unwrap_or(4.0),
        servings_unit,
        prep_minutes: prep,
        cook_minutes: cook,
        nutrition: Some(nutrition_of(r.get("nutrition"))),
        image_url: image_of(r.get("image")),
        ingredients,
        steps,
        tags,
        ..RecipeInput::default()
    }
}

fn meta(html: &str, property: &str) -> Option<String> {
    let lower = html.to_ascii_lowercase();
    let needle = format!("property=\"{property}\"");
    let at = lower
        .find(&needle)
        .or_else(|| lower.find(&format!("property='{property}'")))?;
    let start = lower[..at].rfind("<meta")?;
    let end = start + lower[start..].find('>')?;
    let tag = &html[start..end];
    let c = tag.to_ascii_lowercase().find("content=")? + 8;
    // Nur echte Anführungszeichen: Dahinter beginnt sicher ein neues Zeichen
    let quote = tag[c..]
        .chars()
        .next()
        .filter(|q| matches!(q, '"' | '\''))?;
    let rest = &tag[c + 1..];
    let value = &rest[..rest.find(quote)?];
    Some(decode_entities(value))
}

fn title_tag(html: &str) -> Option<String> {
    let lower = html.to_ascii_lowercase();
    let s = lower.find("<title")?;
    let s = s + lower[s..].find('>')? + 1;
    let e = s + lower[s..].find("</title")?;
    Some(decode_entities(&html[s..e]))
}

/// Die häufigsten HTML-Entitäten, numerische eingeschlossen.
pub fn decode_entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(i) = rest.find('&') {
        out.push_str(&rest[..i]);
        rest = &rest[i..];
        // Nach Bytes suchen: Ein Schnitt an fester Stelle läge sonst mitten in einem Umlaut
        let Some(end) = rest.bytes().take(12).position(|b| b == b';') else {
            out.push('&');
            rest = &rest[1..];
            continue;
        };
        let name = &rest[1..end];
        let ch = match name {
            "amp" => Some('&'),
            "lt" => Some('<'),
            "gt" => Some('>'),
            "quot" => Some('"'),
            "apos" => Some('\''),
            "nbsp" => Some(' '),
            "frac12" => Some('½'),
            "frac14" => Some('¼'),
            "frac34" => Some('¾'),
            "deg" => Some('°'),
            "auml" => Some('ä'),
            "ouml" => Some('ö'),
            "uuml" => Some('ü'),
            "Auml" => Some('Ä'),
            "Ouml" => Some('Ö'),
            "Uuml" => Some('Ü'),
            "szlig" => Some('ß'),
            "ndash" => Some('–'),
            "mdash" => Some('—'),
            "hellip" => Some('…'),
            _ => name
                .strip_prefix("#x")
                .or_else(|| name.strip_prefix("#X"))
                .and_then(|h| u32::from_str_radix(h, 16).ok())
                .or_else(|| name.strip_prefix('#').and_then(|d| d.parse().ok()))
                .and_then(char::from_u32),
        };
        match ch {
            Some(c) => {
                out.push(c);
                rest = &rest[end + 1..];
            }
            None => {
                out.push('&');
                rest = &rest[1..];
            }
        }
    }
    out.push_str(rest);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const PAGE: &str = r#"<html><head><title>Linsen-Dal | Kochseite</title>
<script type="application/ld+json">{"@context":"https://schema.org","@graph":[{"@type":"WebSite","name":"X"},
{"@type":["Recipe"],"name":"Linsen-Dal &amp; Reis","description":"Würzig","image":[{"@type":"ImageObject","url":"/img/dal.jpg"}],
"recipeYield":["4","4 Portionen"],"prepTime":"PT10M","totalTime":"PT40M","recipeCategory":"Hauptgericht",
"keywords":"indisch, vegan","recipeIngredient":["250 g rote Linsen","1 Dose Tomaten (400 g)","2 TL Garam Masala"],
"recipeInstructions":[{"@type":"HowToSection","name":"Dal","itemListElement":[{"@type":"HowToStep","text":"Linsen waschen."},
{"@type":"HowToStep","text":"Mit Tomaten 15 Minuten köcheln."}]}],"publisher":{"@type":"Organization","name":"Kochseite"}}]}
</script></head><body></body></html>"#;

    #[test]
    fn reads_schema_org() {
        let url = url::Url::parse("https://www.kochseite.de/dal").unwrap();
        let r = parse_html(PAGE, &url).unwrap();
        assert_eq!(r.name, "Linsen-Dal & Reis");
        assert_eq!(r.servings, 4.0);
        assert_eq!(r.servings_unit, "Portionen");
        assert_eq!(r.prep_minutes, Some(10));
        assert_eq!(r.cook_minutes, Some(30));
        assert_eq!(r.ingredients.len(), 3);
        assert_eq!(r.ingredients[1].note, "400 g");
        assert_eq!(r.steps.len(), 2);
        assert_eq!(r.steps[1].timer_seconds, Some(900));
        assert_eq!(r.tags, vec!["indisch", "vegan"]);
        assert_eq!(r.category.as_deref(), Some("Hauptgericht"));
        assert_eq!(r.image_url.as_deref(), Some("/img/dal.jpg"));
        assert_eq!(r.source_name.as_deref(), Some("Kochseite"));
    }

    #[test]
    fn reads_nutrition() {
        let n = |v: serde_json::Value| nutrition_of(Some(&v));
        let full = n(
            serde_json::json!({"@type": "NutritionInformation", "calories": "415 kcal",
            "proteinContent": "18,5 g", "fatContent": "19g", "carbohydrateContent": 39}),
        )
        .unwrap();
        assert_eq!(full.kcal, Some(415.0));
        assert_eq!(full.protein, Some(18.5));
        assert_eq!(full.fat, Some(19.0));
        assert_eq!(full.carbs, Some(39.0));
        let kcal = |s: &str| n(serde_json::json!({ "calories": s })).and_then(|n| n.kcal);
        assert_eq!(kcal("1736 kJ (415 kcal)"), Some(415.0));
        assert_eq!(kcal("1736 kJ"), Some(415.0));
        assert_eq!(kcal("1.234 kcal"), Some(1234.0));
        assert_eq!(kcal("270 calories"), Some(270.0));
        assert_eq!(kcal("kcal: 300"), Some(300.0));
        assert_eq!(kcal("0 kcal"), None);
        assert_eq!(kcal(""), None);
        assert_eq!(
            n(serde_json::json!({"servingSize": "100 g", "calories": "120 kcal"})),
            None
        );
    }

    #[test]
    fn falls_back_to_page_title() {
        let url = url::Url::parse("https://example.org/x").unwrap();
        let r = parse_html(
            r#"<meta property="og:title" content="Omas Kuchen"><meta property="og:image" content="https://example.org/k.jpg">"#,
            &url,
        )
        .unwrap();
        assert_eq!(r.name, "Omas Kuchen");
        assert!(r.ingredients.is_empty());
    }

    #[test]
    fn entities() {
        assert_eq!(
            decode_entities("a &amp; b &#8211; c &#x2013; &frac12;"),
            "a & b – c – ½"
        );
        assert_eq!(decode_entities("Fish & Chips"), "Fish & Chips");
        // Ein Umlaut genau an der Suchgrenze hinter dem „&“ brachte die Anfrage zum Absturz
        for s in ["Mit Salz & Pfeffer würzen", "&ääääääää", "&€€€€;"] {
            assert_eq!(decode_entities(s), s);
        }
    }

    #[test]
    fn title_without_real_quotes() {
        let url = url::Url::parse("https://example.org/x").unwrap();
        // Typografische Anführungszeichen sind keine: dann gilt der Seitentitel
        let r = parse_html(
            "<meta property=\"og:title\" content=“Kürbissuppe”><title>Suppe</title>",
            &url,
        )
        .unwrap();
        assert_eq!(r.name, "Suppe");
    }

    #[test]
    fn private_addresses_blocked() {
        for ip in [
            "127.0.0.1",
            "192.168.178.30",
            "10.1.2.3",
            "::1",
            "169.254.169.254",
            "::ffff:192.168.1.1",
            "0.0.0.0",
            "64:ff9b::7f00:1",
            "64:ff9b::c0a8:101",
            "2002:c0a8:101::1",
        ] {
            assert!(!is_public(ip.parse().unwrap()), "{ip}");
        }
        assert!(is_public("93.184.216.34".parse().unwrap()));
    }

    #[tokio::test]
    async fn refuses_internal_urls() {
        for u in [
            "http://127.0.0.1:4040/",
            "http://localhost/",
            "file:///etc/passwd",
            "http://user:pw@example.org/",
        ] {
            let url = url::Url::parse(u).unwrap();
            assert!(resolve(&url, false).await.is_err(), "{u}");
        }
    }
}
