//! Zerlegt Zutatenzeilen („250 g rote Linsen, gewaschen“) in Menge, Einheit, Zutat und Hinweis,
//! erkennt Zeiten in Arbeitsschritten („15 Minuten köcheln“) und liest ISO-Dauern („PT1H30M“).

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct Ingredient {
    #[serde(default)]
    pub section: String,
    pub amount: Option<f64>,
    pub amount_max: Option<f64>,
    #[serde(default)]
    pub unit: String,
    pub food: String,
    #[serde(default)]
    pub note: String,
}

/// Bekannte Einheiten (klein geschrieben) mit der Schreibweise, in der sie gespeichert werden.
const UNITS: &[(&str, &str)] = &[
    ("g", "g"),
    ("gr", "g"),
    ("gr.", "g"),
    ("gramm", "g"),
    ("kg", "kg"),
    ("kilo", "kg"),
    ("mg", "mg"),
    ("ml", "ml"),
    ("cl", "cl"),
    ("dl", "dl"),
    ("l", "l"),
    ("liter", "l"),
    ("el", "EL"),
    ("el.", "EL"),
    ("essl.", "EL"),
    ("esslöffel", "EL"),
    ("tl", "TL"),
    ("tl.", "TL"),
    ("teel.", "TL"),
    ("teelöffel", "TL"),
    ("msp", "Msp."),
    ("msp.", "Msp."),
    ("messerspitze", "Msp."),
    ("prise", "Prise"),
    ("prisen", "Prisen"),
    ("pr.", "Prise"),
    ("stück", "Stück"),
    ("stk", "Stück"),
    ("stk.", "Stück"),
    ("st.", "Stück"),
    ("scheibe", "Scheibe"),
    ("scheiben", "Scheiben"),
    ("bund", "Bund"),
    ("bd.", "Bund"),
    ("dose", "Dose"),
    ("dosen", "Dosen"),
    ("ds.", "Dose"),
    ("becher", "Becher"),
    ("packung", "Packung"),
    ("packungen", "Packungen"),
    ("pck.", "Packung"),
    ("pkg.", "Packung"),
    ("päckchen", "Päckchen"),
    ("pk.", "Packung"),
    ("tasse", "Tasse"),
    ("tassen", "Tassen"),
    ("glas", "Glas"),
    ("gläser", "Gläser"),
    ("zehe", "Zehe"),
    ("zehen", "Zehen"),
    ("knolle", "Knolle"),
    ("würfel", "Würfel"),
    ("blatt", "Blatt"),
    ("blätter", "Blätter"),
    ("zweig", "Zweig"),
    ("zweige", "Zweige"),
    ("handvoll", "Handvoll"),
    ("schuss", "Schuss"),
    ("spritzer", "Spritzer"),
    ("tropfen", "Tropfen"),
    ("stange", "Stange"),
    ("stangen", "Stangen"),
    ("kopf", "Kopf"),
    ("tube", "Tube"),
    ("flasche", "Flasche"),
    ("cup", "cup"),
    ("cups", "cups"),
    ("tbsp", "tbsp"),
    ("tbsp.", "tbsp"),
    ("tablespoon", "tbsp"),
    ("tablespoons", "tbsp"),
    ("tsp", "tsp"),
    ("tsp.", "tsp"),
    ("teaspoon", "tsp"),
    ("teaspoons", "tsp"),
    ("oz", "oz"),
    ("ounce", "oz"),
    ("ounces", "oz"),
    ("lb", "lb"),
    ("lbs", "lb"),
    ("pound", "lb"),
    ("pounds", "lb"),
    ("pinch", "pinch"),
    ("clove", "clove"),
    ("cloves", "cloves"),
    ("can", "can"),
    ("cans", "cans"),
    ("slice", "slice"),
    ("slices", "slices"),
    ("bunch", "bunch"),
];

/// Einheit zu einem Wort; versteht Chefkoch-Schreibweisen wie „Dose/n“, „Prise(n)“, „Zehe/n“.
fn unit_of(word: &str) -> Option<&'static str> {
    let w = word.to_lowercase();
    let find = |w: &str| UNITS.iter().find(|(k, _)| *k == w).map(|(_, v)| *v);
    find(&w).or_else(|| {
        ["/n", "/s", "/e", "/en", "(n)", "(s)", "(e)", "(en)"]
            .iter()
            .find_map(|suffix| w.strip_suffix(suffix))
            .and_then(find)
    })
}

fn vulgar(c: char) -> Option<f64> {
    Some(match c {
        '½' => 0.5,
        '⅓' => 1.0 / 3.0,
        '⅔' => 2.0 / 3.0,
        '¼' => 0.25,
        '¾' => 0.75,
        '⅕' => 0.2,
        '⅛' => 0.125,
        _ => return None,
    })
}

/// Eine einzelne Zahl: „2“, „2,5“, „1.5“, „1/2“, „½“, „1½“
fn number(tok: &str) -> Option<f64> {
    let tok = tok.trim();
    if tok.is_empty() {
        return None;
    }
    let mut chars = tok.chars();
    let last = tok.chars().last()?;
    if let Some(frac) = vulgar(last) {
        let head: String = {
            chars.next_back();
            chars.collect()
        };
        return if head.is_empty() {
            Some(frac)
        } else {
            head.parse::<f64>().ok().map(|w| w + frac)
        };
    }
    if let Some((a, b)) = tok.split_once('/') {
        let (a, b) = (a.parse::<f64>().ok()?, b.parse::<f64>().ok()?);
        return (b != 0.0).then(|| a / b);
    }
    let v = tok.replace(',', ".").parse::<f64>().ok()?;
    v.is_finite().then_some(v)
}

/// Menge am Zeilenanfang: Zahl, gemischter Bruch („1 1/2“) oder Spanne („1-2“, „1 bis 2“).
/// Liefert (von, bis, Rest).
fn leading_amount(line: &str) -> (Option<f64>, Option<f64>, &str) {
    let words: Vec<&str> = line.split_whitespace().collect();
    // „1-2“ in einem Wort
    let split_dash = |w: &str| -> Option<(f64, f64)> {
        let (a, b) = w.split_once(['-', '–'])?;
        Some((number(a)?, number(b)?))
    };
    if words.is_empty() {
        return (None, None, line);
    }
    let rest_after = |n: usize, words: &[&str]| -> usize {
        // Position im Originaltext hinter n Wörtern
        let mut idx = 0;
        for w in words.iter().take(n) {
            idx = line[idx..].find(w).map_or(idx, |p| idx + p + w.len());
        }
        idx
    };
    // Zahl direkt vor der Einheit, z. B. „250g“
    let first = words[0];
    let split_at = first
        .char_indices()
        .find(|(_, c)| c.is_alphabetic() && vulgar(*c).is_none())
        .map(|(i, _)| i);
    if let Some(i) = split_at
        && i > 0
        && let Some(v) = number(&first[..i])
        && unit_of(&first[i..]).is_some()
    {
        let rest = line.trim_start()[i..].trim_start();
        return (Some(v), None, rest);
    }
    if let Some((a, b)) = split_dash(first) {
        let i = rest_after(1, &words);
        return (Some(a), Some(b), line[i..].trim_start());
    }
    let Some(mut from) = number(first) else {
        return (None, None, line);
    };
    let mut used = 1;
    // gemischter Bruch
    if words.len() > 1
        && words[1].contains('/')
        && let Some(f) = number(words[1])
        && f < 1.0
    {
        from += f;
        used = 2;
    }
    let mut to = None;
    if words.len() > used + 1
        && matches!(words[used], "-" | "–" | "bis" | "to")
        && let Some(v) = number(words[used + 1])
    {
        to = Some(v);
        used += 2;
    }
    let i = rest_after(used, &line.split_whitespace().collect::<Vec<_>>());
    (Some(from), to, line[i..].trim_start())
}

/// Zerlegt eine Zutatenzeile. Klammern und Text nach einem Komma werden zum Hinweis.
pub fn ingredient(raw: &str) -> Ingredient {
    let line = clean(raw);
    let line = line.trim_start_matches(['-', '•', '*', '·', '–']).trim();
    let (amount, amount_max, rest) = leading_amount(line);
    let mut rest = rest.trim();
    let mut unit = String::new();
    if amount.is_some()
        && let Some((word, after)) = rest.split_once(char::is_whitespace).or(Some((rest, "")))
        && let Some(u) = unit_of(word)
        && !after.trim().is_empty()
    {
        unit = u.to_owned();
        rest = after.trim();
    }
    let rest = drop_plural_marks(rest);
    // Hinweise: „(400 g)“, „, gewaschen“
    let mut note = Vec::new();
    let mut food = String::new();
    let mut depth = 0;
    let mut paren = String::new();
    for c in rest.chars() {
        match c {
            '(' => {
                depth += 1;
                if depth == 1 {
                    continue;
                }
            }
            ')' if depth > 0 => {
                depth -= 1;
                if depth == 0 {
                    note.push(paren.trim().to_owned());
                    paren.clear();
                    continue;
                }
            }
            _ => {}
        }
        if depth > 0 {
            paren.push(c);
        } else {
            food.push(c);
        }
    }
    let food = food.split_whitespace().collect::<Vec<_>>().join(" ");
    let food = food.trim_start_matches(',').trim().to_owned();
    let (food, after_comma) = match food.split_once(',') {
        Some((f, n)) => (f.trim().to_owned(), n.trim().to_owned()),
        None => (food, String::new()),
    };
    if !after_comma.is_empty() {
        note.push(after_comma);
    }
    let note = note
        .into_iter()
        .filter(|n| !n.is_empty())
        .collect::<Vec<_>>()
        .join(", ");
    let food = if food.is_empty() {
        line.to_owned()
    } else {
        food
    };
    Ingredient {
        section: String::new(),
        amount,
        amount_max,
        unit,
        food,
        note,
    }
}

/// Entfernt Pluralzeichen direkt am Wort: „Tomate(n)“ → „Tomate“, „Filet(s)“ → „Filet“.
fn drop_plural_marks(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(i) = rest.find('(') {
        let after = &rest[i..];
        let mark = ["(n)", "(s)", "(e)", "(en)", "(er)"]
            .iter()
            .find(|m| after.starts_with(**m));
        let glued = rest[..i].chars().last().is_some_and(char::is_alphabetic);
        out.push_str(&rest[..i]);
        match mark {
            Some(m) if glued => rest = &after[m.len()..],
            _ => {
                out.push('(');
                rest = &after[1..];
            }
        }
    }
    out.push_str(rest);
    out
}

/// Mehrere Zeilen; Zeilen, die mit „:“ enden („Für den Teig:“), werden zur Gruppe.
pub fn ingredient_lines(text: &str) -> Vec<Ingredient> {
    let mut section = String::new();
    let mut out = Vec::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        if let Some(head) = line.strip_suffix(':')
            && leading_amount(head).0.is_none()
        {
            section = head.trim().to_owned();
            continue;
        }
        let mut ing = ingredient(line);
        ing.section.clone_from(&section);
        out.push(ing);
    }
    out
}

/// Entfernt Steuerzeichen, HTML-Reste und doppelte Leerzeichen.
pub fn clean(s: &str) -> String {
    let s = crate::import::decode_entities(s);
    let mut out = String::with_capacity(s.len());
    let mut in_tag = false;
    for c in s.chars() {
        match c {
            '<' => in_tag = true,
            '>' if in_tag => {
                in_tag = false;
                out.push(' ');
            }
            _ if in_tag => {}
            c if c.is_control() => out.push(' '),
            '\u{a0}' => out.push(' '),
            c => out.push(c),
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// ISO-8601-Dauer wie „PT1H30M“ oder „P0DT0H45M“ in Minuten.
pub fn iso_minutes(s: &str) -> Option<i64> {
    let s = s.trim();
    let rest = s.strip_prefix('P').or_else(|| s.strip_prefix('p'))?;
    let mut total = 0.0f64;
    let mut num = String::new();
    let mut in_time = false;
    for c in rest.chars() {
        match c.to_ascii_uppercase() {
            'T' => in_time = true,
            d if d.is_ascii_digit() || d == '.' || d == ',' => {
                num.push(if d == ',' { '.' } else { d })
            }
            unit => {
                let v: f64 = num.parse().ok()?;
                num.clear();
                total += match (unit, in_time) {
                    ('D', _) => v * 1440.0,
                    ('H', true) => v * 60.0,
                    ('M', true) => v,
                    ('S', true) => v / 60.0,
                    ('W', false) => v * 10080.0,
                    _ => return None,
                };
            }
        }
    }
    let m = total.round() as i64;
    (m > 0 && m < 100_000).then_some(m)
}

/// Erste Zeitangabe in einem Arbeitsschritt als Sekunden („15 Minuten“, „1 Std.“, „10-12 Min.“).
/// Bei Spannen gilt der größere Wert.
pub fn step_timer(text: &str) -> Option<i64> {
    let lower = text.to_lowercase();
    let words: Vec<&str> = lower
        .split(|c: char| c.is_whitespace() || c == '(' || c == ')')
        .filter(|w| !w.is_empty())
        .collect();
    for (i, w) in words.iter().enumerate().skip(1) {
        let w = w.trim_end_matches([',', ';', '.', '!']);
        let factor = if w.starts_with("min") {
            60.0
        } else if w.starts_with("std")
            || w.starts_with("stunde")
            || w.starts_with("hour")
            || w == "h"
        {
            3600.0
        } else if w.starts_with("sek") || w.starts_with("sec") {
            1.0
        } else {
            continue;
        };
        let prev = words[i - 1];
        let value = prev
            .split(['-', '–'])
            .filter_map(number)
            .fold(None, |m: Option<f64>, v| Some(m.map_or(v, |m| m.max(v))));
        if let Some(v) = value
            && v > 0.0
        {
            let secs = (v * factor).round() as i64;
            if (1..=48 * 3600).contains(&secs) {
                return Some(secs);
            }
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    fn i(line: &str) -> (Option<f64>, Option<f64>, String, String, String) {
        let r = ingredient(line);
        (r.amount, r.amount_max, r.unit, r.food, r.note)
    }

    #[test]
    fn ingredients() {
        assert_eq!(
            i("250 g rote Linsen"),
            (
                Some(250.0),
                None,
                "g".into(),
                "rote Linsen".into(),
                "".into()
            )
        );
        assert_eq!(
            i("1 Dose Tomaten (400 g)"),
            (
                Some(1.0),
                None,
                "Dose".into(),
                "Tomaten".into(),
                "400 g".into()
            )
        );
        assert_eq!(
            i("½ Bund Schnittlauch, fein gehackt"),
            (
                Some(0.5),
                None,
                "Bund".into(),
                "Schnittlauch".into(),
                "fein gehackt".into()
            )
        );
        assert_eq!(
            i("1-2 Zwiebeln"),
            (
                Some(1.0),
                Some(2.0),
                "".into(),
                "Zwiebeln".into(),
                "".into()
            )
        );
        assert_eq!(
            i("1 1/2 cups flour"),
            (Some(1.5), None, "cups".into(), "flour".into(), "".into())
        );
        // Chefkoch-Schreibweise
        assert_eq!(
            i("1,00 Dose/n Tomaten , stückige"),
            (
                Some(1.0),
                None,
                "Dose".into(),
                "Tomaten".into(),
                "stückige".into()
            )
        );
        assert_eq!(
            i("3,00 Zehe/n Knoblauch "),
            (
                Some(3.0),
                None,
                "Zehe".into(),
                "Knoblauch".into(),
                "".into()
            )
        );
        assert_eq!(
            i("1,00 Knoblauchzehe(n) , zerdrückt"),
            (
                Some(1.0),
                None,
                "".into(),
                "Knoblauchzehe".into(),
                "zerdrückt".into()
            )
        );
        assert_eq!(
            i("Salz und Pfeffer"),
            (None, None, "".into(), "Salz und Pfeffer".into(), "".into())
        );
        assert_eq!(
            i("2,5 EL Öl"),
            (Some(2.5), None, "EL".into(), "Öl".into(), "".into())
        );
        assert_eq!(
            i("500g Mehl"),
            (Some(500.0), None, "g".into(), "Mehl".into(), "".into())
        );
        assert_eq!(
            i("3 Eier"),
            (Some(3.0), None, "".into(), "Eier".into(), "".into())
        );
        assert_eq!(
            i("1 bis 2 TL Zucker"),
            (
                Some(1.0),
                Some(2.0),
                "TL".into(),
                "Zucker".into(),
                "".into()
            )
        );
        assert_eq!(i("&frac12; TL Salz").3, "Salz".to_string());
        // Nur eine Einheit ohne Zutat bleibt Zutat
        assert_eq!(i("1 Prise").3, "Prise");
    }

    #[test]
    fn sections() {
        let v = ingredient_lines("Für den Teig:\n250 g Mehl\n\nBelag:\n1 kg Zwiebeln");
        assert_eq!(v.len(), 2);
        assert_eq!(v[0].section, "Für den Teig");
        assert_eq!(v[1].section, "Belag");
    }

    #[test]
    fn durations() {
        assert_eq!(iso_minutes("PT1H30M"), Some(90));
        assert_eq!(iso_minutes("PT45M"), Some(45));
        assert_eq!(iso_minutes("P0DT0H20M"), Some(20));
        assert_eq!(iso_minutes("PT0S"), None);
        assert_eq!(iso_minutes("30 Minuten"), None);
    }

    #[test]
    fn timers() {
        assert_eq!(step_timer("15 Minuten sanft köcheln lassen."), Some(900));
        assert_eq!(step_timer("Bei 180 °C etwa 10-12 Min. backen"), Some(720));
        assert_eq!(step_timer("1 Stunde gehen lassen"), Some(3600));
        assert_eq!(step_timer("Zwiebeln schneiden"), None);
        assert_eq!(step_timer("simmer for 20 minutes"), Some(1200));
    }
}
