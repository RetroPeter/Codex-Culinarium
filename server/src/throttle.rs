//! Bremse für Passwortprüfungen: zählt Fehlversuche in einem Zeitfenster.
//!
//! Zwei Stufen nutzen sie: je Absender (IP-Adresse bzw. IPv6-Anschluss) mit niedriger Grenze,
//! und je Konto mit hoher Grenze gegen verteilte Angriffe. So kann ein Fremder ein Konto
//! nicht mit ein paar Fehlversuchen für seinen Besitzer sperren.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

/// Obergrenze der gemerkten Absender; bei einem großen verteilten Angriff wird neu gezählt
const MAX_KEYS: usize = 100_000;

pub struct Limiter {
    max: usize,
    window: i64,
    entries: Mutex<HashMap<String, Entry>>,
}

#[derive(Default)]
struct Entry {
    fails: Vec<i64>,
    /// Prüfungen, die gerade laufen: zählen mit, sonst kämen viele gleichzeitige Versuche durch
    inflight: usize,
}

impl Limiter {
    pub fn new(max: usize, window_secs: i64) -> Self {
        Self {
            max,
            window: window_secs,
            entries: Mutex::default(),
        }
    }

    fn lock(&self) -> std::sync::MutexGuard<'_, HashMap<String, Entry>> {
        self.entries.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Sekunden bis zum nächsten erlaubten Versuch, 0 = frei
    fn wait(&self, entry: &mut Entry, now: i64) -> i64 {
        entry.fails.retain(|t| now - t < self.window);
        if entry.fails.len() + entry.inflight < self.max {
            return 0;
        }
        entry
            .fails
            .first()
            .map_or(1, |first| (first + self.window - now).max(1))
    }

    /// Reserviert eine Prüfung; `Err(Sekunden)`, wenn gewartet werden muss.
    /// Der Platz wird frei, wenn der zurückgegebene Wert fällt.
    pub fn begin(self: &Arc<Self>, key: &str, now: i64) -> Result<Slot, i64> {
        let mut map = self.lock();
        let entry = map.entry(key.to_owned()).or_default();
        match self.wait(entry, now) {
            0 => {
                entry.inflight += 1;
                Ok(Slot {
                    limiter: Arc::clone(self),
                    key: key.to_owned(),
                })
            }
            wait => Err(wait),
        }
    }

    /// Prüft nur, ohne einen Platz zu belegen (zweite Stufe je Konto)
    pub fn check(&self, key: &str, now: i64) -> Result<(), i64> {
        let mut map = self.lock();
        let Some(entry) = map.get_mut(key) else {
            return Ok(());
        };
        match self.wait(entry, now) {
            0 => Ok(()),
            wait => Err(wait),
        }
    }

    pub fn fail(&self, key: &str, now: i64) {
        let mut map = self.lock();
        if map.len() > MAX_KEYS {
            map.retain(|_, e| e.inflight > 0);
        }
        map.entry(key.to_owned()).or_default().fails.push(now);
    }
}

/// Belegte Prüfung; gibt ihren Platz beim Fallenlassen frei
pub struct Slot {
    limiter: Arc<Limiter>,
    key: String,
}

impl Drop for Slot {
    fn drop(&mut self) {
        let mut map = self.limiter.lock();
        if let Some(entry) = map.get_mut(&self.key) {
            entry.inflight = entry.inflight.saturating_sub(1);
            if entry.inflight == 0 && entry.fails.is_empty() {
                map.remove(&self.key);
            }
        }
    }
}

/// Die beiden Stufen, wie sie der Server nutzt
pub struct LoginLimits {
    /// 10 Fehlversuche je Absender in 15 Minuten
    pub client: Arc<Limiter>,
    /// 50 Fehlversuche je Konto in einer Stunde
    pub account: Arc<Limiter>,
}

impl Default for LoginLimits {
    fn default() -> Self {
        Self {
            client: Arc::new(Limiter::new(10, 15 * 60)),
            account: Arc::new(Limiter::new(50, 60 * 60)),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_failures_and_running_checks() {
        let l = Arc::new(Limiter::new(3, 100));
        let a = l.begin("ip", 0).unwrap();
        let b = l.begin("ip", 0).unwrap();
        let c = l.begin("ip", 0).unwrap();
        // Drei laufen gleichzeitig: der vierte muss warten, auch ohne Fehlversuch
        assert!(l.begin("ip", 0).is_err());
        assert!(l.begin("andere", 0).is_ok());
        l.fail("ip", 0);
        drop((a, b, c));
        assert!(l.begin("ip", 0).is_ok());
        l.fail("ip", 10);
        l.fail("ip", 20);
        assert_eq!(l.begin("ip", 30).err(), Some(70));
        assert!(l.check("ip", 30).is_err());
        // Das Zeitfenster läuft ab
        assert!(l.begin("ip", 100).is_ok());
    }
}
