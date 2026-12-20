//! Sicherungen der Datenbank (Rezepte, Benutzer, Wochenplan, Einstellungen) unter `data/backups`.
//! Rezeptfotos liegen in `data/images`; nicht mehr benutzte Fotos bleiben 14 Tage liegen
//! (siehe `images::sweep`), damit auch ältere Sicherungen ihre Fotos wiederfinden.

use crate::config::Config;
use crate::state::AppState;
use serde::Serialize;
use sqlx::SqlitePool;
use std::path::{Path, PathBuf};
use std::time::Duration;

/// So viele Sicherungen bleiben je Art erhalten.
const KEEP: usize = 7;
const CHECK_EVERY: Duration = Duration::from_secs(5 * 60);

#[derive(Serialize, Debug, PartialEq)]
pub struct Backup {
    pub name: String,
    /// `nightly`, `change`, `manual` oder `before-restore`
    pub kind: String,
    pub created_at: i64,
    pub size: u64,
}

pub fn dir(cfg: &Config) -> PathBuf {
    cfg.data_dir.join("backups")
}

/// Liegt diese Datei vor, wird sie beim nächsten Start zur Datenbank.
pub fn pending_restore(cfg: &Config) -> PathBuf {
    cfg.data_dir.join("restore.db")
}

/// Schreibt eine in sich stimmige Kopie der laufenden Datenbank und räumt alte derselben Art weg.
pub async fn create(db: &SqlitePool, cfg: &Config, kind: &str) -> std::io::Result<Backup> {
    let dir = dir(cfg);
    tokio::fs::create_dir_all(&dir).await?;
    let created_at = crate::now();
    let name = format!("culinarium-{created_at}-{kind}.db");
    let part = dir.join(format!("{name}.part"));
    // Reste eines abgebrochenen Laufs, sonst lehnt VACUUM INTO ab
    let _ = tokio::fs::remove_file(&part).await;
    sqlx::query("VACUUM INTO ?")
        .bind(part.to_string_lossy().as_ref())
        .execute(db)
        .await
        .map_err(std::io::Error::other)?;
    tokio::fs::rename(&part, dir.join(&name)).await?;
    let size = tokio::fs::metadata(dir.join(&name)).await?.len();
    prune(&dir, kind)?;
    Ok(Backup {
        name,
        kind: kind.to_owned(),
        created_at,
        size,
    })
}

fn parse(name: &str) -> Option<(i64, &str)> {
    let rest = name.strip_prefix("culinarium-")?.strip_suffix(".db")?;
    let (at, kind) = rest.split_once('-')?;
    let ok = !kind.is_empty() && kind.bytes().all(|b| b.is_ascii_lowercase() || b == b'-');
    ok.then_some((at.parse().ok()?, kind))
}

/// Neueste zuerst.
pub fn list(dir: &Path) -> std::io::Result<Vec<Backup>> {
    let entries = match std::fs::read_dir(dir) {
        Ok(e) => e,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e),
    };
    let mut items = Vec::new();
    for entry in entries {
        let entry = entry?;
        let name = entry.file_name().to_string_lossy().into_owned();
        if let Some((created_at, kind)) = parse(&name) {
            let kind = kind.to_owned();
            items.push(Backup {
                size: entry.metadata()?.len(),
                name,
                kind,
                created_at,
            });
        }
    }
    items.sort_by(|a, b| b.created_at.cmp(&a.created_at).then(b.name.cmp(&a.name)));
    Ok(items)
}

fn prune(dir: &Path, kind: &str) -> std::io::Result<()> {
    for old in list(dir)?.into_iter().filter(|b| b.kind == kind).skip(KEEP) {
        std::fs::remove_file(dir.join(old.name))?;
    }
    Ok(())
}

/// Merkt eine Sicherung zum Zurückspielen vor. Kopie statt Verweis, damit das Aufräumen sie nicht löscht.
pub async fn stage_restore(cfg: &Config, name: &str) -> std::io::Result<bool> {
    if parse(name).is_none() || !list(&dir(cfg))?.iter().any(|b| b.name == name) {
        return Ok(false);
    }
    let target = pending_restore(cfg);
    let part = target.with_extension("db.part");
    tokio::fs::copy(dir(cfg).join(name), &part).await?;
    tokio::fs::rename(&part, &target).await?;
    Ok(true)
}

/// Beim Start: vorgemerkte Sicherung einspielen. Der alte Stand wird vorher selbst gesichert.
/// Gibt true zurück, wenn die Datenbank ersetzt wurde und neu geöffnet werden muss.
pub async fn apply_pending(db: &SqlitePool, cfg: &Config) -> std::io::Result<bool> {
    let restore = pending_restore(cfg);
    if !restore.exists() {
        return Ok(false);
    }
    create(db, cfg, "before-restore").await?;
    db.close().await;
    let main = cfg.data_dir.join("culinarium.db");
    for side in ["culinarium.db-wal", "culinarium.db-shm"] {
        match std::fs::remove_file(cfg.data_dir.join(side)) {
            Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e),
            _ => {}
        }
    }
    std::fs::rename(&restore, &main)?;
    tracing::info!("Sicherung zurückgespielt");
    Ok(true)
}

/// Nächtliche Sicherung und eine Sicherung kurz nach jeder protokollierten Änderung.
pub async fn run(state: AppState) {
    let last_change = |db: SqlitePool| async move {
        sqlx::query_scalar::<_, i64>("SELECT COALESCE(MAX(id), 0) FROM audit_log")
            .fetch_one(&db)
            .await
            .unwrap_or(0)
    };
    let mut seen = last_change(state.db.clone()).await;
    let mut every = tokio::time::interval(CHECK_EVERY);
    loop {
        every.tick().await;
        let latest = last_change(state.db.clone()).await;
        if latest != seen && save(&state, "change").await {
            seen = latest;
        }
        let newest_nightly = list(&dir(&state.cfg))
            .ok()
            .and_then(|l| l.into_iter().find(|b| b.kind == "nightly"))
            .map_or(0, |b| b.created_at);
        if nightly_due(crate::now(), newest_nightly) {
            save(&state, "nightly").await;
        }
    }
}

async fn save(state: &AppState, kind: &str) -> bool {
    match create(&state.db, &state.cfg, kind).await {
        Ok(b) => {
            tracing::info!("Sicherung angelegt: {}", b.name);
            true
        }
        Err(e) => {
            tracing::warn!("Sicherung fehlgeschlagen: {e}");
            false
        }
    }
}

/// Gegen 3 Uhr deutscher Zeit (2 Uhr UTC); war der Server nachts aus, spätestens nach 26 Stunden.
// shortcut: feste UTC-Stunde statt Zeitzone, verschiebt sich mit der Sommerzeit um eine Stunde.
fn nightly_due(now: i64, newest: i64) -> bool {
    let age = now - newest;
    let utc_hour = now.rem_euclid(86_400) / 3600;
    age >= 26 * 3600 || (age >= 20 * 3600 && utc_hour == 2)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_are_strict() {
        assert_eq!(
            parse("culinarium-1700000000-nightly.db"),
            Some((1_700_000_000, "nightly"))
        );
        assert_eq!(
            parse("culinarium-1-before-restore.db"),
            Some((1, "before-restore"))
        );
        assert_eq!(parse("culinarium-1-../x.db"), None);
        assert_eq!(parse("culinarium-1-.db"), None);
        assert_eq!(parse("culinarium-x-change.db"), None);
        assert_eq!(parse("other.db"), None);
    }

    #[test]
    fn nightly_runs_at_night_or_when_overdue() {
        let two_utc = 20_000 * 86_400 + 2 * 3600;
        assert!(nightly_due(two_utc, two_utc - 21 * 3600));
        assert!(!nightly_due(two_utc, two_utc - 3600));
        assert!(!nightly_due(two_utc + 10 * 3600, two_utc));
        assert!(nightly_due(two_utc + 26 * 3600, two_utc));
    }
}
