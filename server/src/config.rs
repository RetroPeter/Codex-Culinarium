use serde::Deserialize;
use std::path::PathBuf;

#[derive(Debug, Clone, Deserialize)]
#[serde(default)]
pub struct Config {
    /// Adresse und Port, z. B. "0.0.0.0:6070"
    pub bind: String,
    /// Ordner für Datenbank, Rezeptfotos und Sicherungen
    #[serde(skip)]
    pub data_dir: PathBuf,
    /// Ordner mit der Weboberfläche (Web-Build der App); fehlt er, gibt es nur die Schnittstelle.
    pub web_dir: PathBuf,
    /// Eigene Reverse-Proxys, z. B. „private“ oder „172.16.0.0/12“ (siehe netguard)
    pub trusted_proxies: String,
    /// „lan“: nur Absender aus privaten Netzen; leer: alle
    pub network: String,
    /// Nur für Tests im Heimnetz: Rezept-Import darf auch private Adressen abrufen
    pub import_allow_private: bool,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            bind: "0.0.0.0:6070".into(),
            data_dir: PathBuf::from("data"),
            web_dir: PathBuf::from("web"),
            trusted_proxies: String::new(),
            network: String::new(),
            import_allow_private: false,
        }
    }
}

impl Config {
    pub fn images_dir(&self) -> PathBuf {
        self.data_dir.join("images")
    }
}

/// Liest `<Datenordner>/config.toml`, falls vorhanden. Umgebungsvariablen gewinnen.
pub fn load() -> Config {
    let data_dir =
        std::env::var_os("CULINARIUM_DATA").map_or_else(|| PathBuf::from("data"), PathBuf::from);
    let mut cfg = match std::fs::read_to_string(data_dir.join("config.toml")) {
        Ok(text) => toml::from_str(&text).unwrap_or_else(|e| {
            tracing::warn!("config.toml fehlerhaft, nutze Standardwerte: {e}");
            Config::default()
        }),
        Err(_) => Config::default(),
    };
    cfg.data_dir = data_dir;
    if let Ok(bind) = std::env::var("CULINARIUM_BIND") {
        cfg.bind = bind;
    }
    if let Some(web) = std::env::var_os("CULINARIUM_WEB") {
        cfg.web_dir = PathBuf::from(web);
    }
    if let Ok(v) = std::env::var("CULINARIUM_TRUSTED_PROXIES") {
        cfg.trusted_proxies = v;
    }
    if let Ok(v) = std::env::var("CULINARIUM_NETWORK") {
        cfg.network = v;
    }
    cfg
}
