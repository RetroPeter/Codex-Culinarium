use crate::config::Config;
use crate::netguard::{NetGuard, parse_list};
use crate::throttle::LoginLimits;
use sqlx::SqlitePool;
use sqlx::sqlite::{SqliteConnectOptions, SqliteJournalMode, SqliteSynchronous};
use std::sync::Arc;
use std::time::Duration;

#[derive(Clone)]
pub struct AppState {
    pub db: SqlitePool,
    pub cfg: Arc<Config>,
    pub limits: Arc<LoginLimits>,
    pub guard: Arc<NetGuard>,
    /// Für Rezept-Import und GoodsList; folgt keinen Weiterleitungen von selbst (siehe fetch)
    pub http: reqwest::Client,
}

impl AppState {
    pub async fn open(cfg: Config) -> Result<Self, Box<dyn std::error::Error>> {
        // Falsche Einstellungen sollen auffallen, nicht stillschweigend offen lassen
        let guard = NetGuard {
            trusted_proxies: parse_list(&cfg.trusted_proxies)
                .map_err(|e| format!("CULINARIUM_TRUSTED_PROXIES: {e}"))?,
            lan_only: match cfg.network.trim() {
                "" | "all" => false,
                "lan" => true,
                other => {
                    return Err(format!("CULINARIUM_NETWORK: „{other}“ (erlaubt: lan, all)").into());
                }
            },
        };
        std::fs::create_dir_all(cfg.images_dir())?;
        // Datenbank und Fotos gehen nur den Server etwas an.
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            if let Err(e) =
                std::fs::set_permissions(&cfg.data_dir, std::fs::Permissions::from_mode(0o700))
            {
                tracing::warn!("Rechte des Datenordners nicht einschränkbar: {e}");
            }
        }
        let opts = SqliteConnectOptions::new()
            .filename(cfg.data_dir.join("culinarium.db"))
            .create_if_missing(true)
            .journal_mode(SqliteJournalMode::Wal)
            // Im WAL-Modus sicher und deutlich schneller als FULL
            .synchronous(SqliteSynchronous::Normal)
            .foreign_keys(true)
            // Zwischendaten im Speicher: im Container ist das Dateisystem schreibgeschützt
            .pragma("temp_store", "memory")
            .busy_timeout(Duration::from_secs(5));
        let mut db = SqlitePool::connect_with(opts.clone()).await?;
        // Sicherungen von vor 1.6.0 haben noch keine Nummer: Sie bekommen die bisherige, sonst hielten
        // die Apps den Server nach dem Zurückspielen für neu aufgesetzt
        let id: Option<String> = sqlx::query_scalar("SELECT server_id FROM sync_counter")
            .fetch_one(&db)
            .await
            .ok()
            .filter(|id: &String| !id.is_empty());
        let restored = crate::backup::apply_pending(&db, &cfg).await?;
        if restored {
            db = SqlitePool::connect_with(opts).await?;
        }
        sqlx::migrate!().run(&db).await?;
        // Die Nummer der Datenbank bleibt, auch in ihren Sicherungen
        sqlx::query("UPDATE sync_counter SET server_id = ? WHERE server_id = ''")
            .bind(id.unwrap_or_else(crate::sync::new_uid))
            .execute(&db)
            .await?;
        // Nach dem Zurückspielen eine neue Kennung: Die Apps übernehmen dann den Stand des Servers ganz
        sqlx::query("UPDATE sync_counter SET epoch = ? WHERE ? OR epoch = ''")
            .bind(crate::sync::new_uid())
            .bind(restored)
            .execute(&db)
            .await?;
        let http = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(20))
            .connect_timeout(Duration::from_secs(8))
            .user_agent(concat!(
                "Mozilla/5.0 (compatible; Codex Culinarium/",
                env!("CARGO_PKG_VERSION"),
                ")"
            ))
            .build()?;
        Ok(Self {
            db,
            cfg: Arc::new(cfg),
            limits: Arc::default(),
            guard: Arc::new(guard),
            http,
        })
    }
}
