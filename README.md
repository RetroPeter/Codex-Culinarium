<p align="center">
  <img src="docs/codex-culinarium-logo.png" width="320" alt="Codex Culinarium">
</p>

<h1 align="center">Codex Culinarium</h1>

<p align="center">🇩🇪 <b>Deutsch</b> | 🇬🇧 <a href="README.en.md">English</a></p>

<p align="center"><b>Deine Rezepte auf dem Handy, auch ohne Netz. Mit eigenem Server zum Abgleichen, wenn du willst. Kostenlos, ohne Werbung, ohne Tracking.</b></p>

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

**Codex Culinarium** besteht aus zwei Teilen:

- **Codex-Culinarium-App** (`app/`): App für Android, iPhone und iPad, geschrieben in Flutter.
  Alle Rezepte, Fotos, der Wochenplan und die Einkaufsliste liegen auf dem Gerät. Die App
  braucht keinen Server und kein Internet.
- **Codex Culinarium Server** (`server/`): läuft auf deiner NAS oder deinem Server und gleicht
  die Geräte ab, sobald sie ihn erreichen, zum Beispiel wieder im Heimnetz. Dazu kommen
  Benutzer, Sicherungen und eine **Weboberfläche** im Browser. Geschrieben in Rust, ein
  einziges Programm mit SQLite.

> Die App ist noch in der Testphase.

<p align="center"><img src="docs/screenshots/app-de.png" width="760" alt="App: Wochenplan, Rezept und Kochmodus"></p>

<p align="center"><img src="docs/screenshots/web-de.png" width="760" alt="Weboberfläche des Servers"><br><sub>Oben die App (Wochenplan, Rezept, Kochmodus), unten die Weboberfläche des Servers.</sub></p>

## Funktionen

- **Ohne Server nutzbar:** Rezepte anlegen, suchen, kochen, planen und einkaufen geht
  komplett auf dem Gerät. Einen Server kann man später verbinden; was schon auf dem
  Gerät liegt, wird dann hochgeladen
- **Abgleich:** Änderungen merkt sich die App und schickt sie, sobald der Server
  erreichbar ist (beim Öffnen der App, alle zwei Minuten und auf Knopfdruck). Die Wolke
  oben zeigt den Stand: grün abgeglichen, marineblau läuft, grau nicht erreichbar, rot
  Fehler; ohne Server bleibt sie ausgeblendet. Wurde ein
  Rezept auf zwei Geräten gleichzeitig geändert, zeigt die App beide Fassungen
  nebeneinander, und du entscheidest. Gelöschte Rezepte und Plan-Einträge verschwinden
  auf allen Geräten
- **Rezepte:** Titelbild und bis zu 12 weitere Fotos, Kategorie, Schlagwörter, Portionen, Vorbereitungs- und Kochzeit,
  Zutaten mit Menge und Einheit, Schritte, Notizen und Quelle. Zutaten lassen sich als
  Text einfügen („200 g Mehl“, „1 ½ TL Salz“) und werden zerlegt
- **Import per Link:** Rezeptseiten mit Rezeptangaben (schema.org/Recipe) werden mit Foto,
  Zutaten, Schritten und Zeiten übernommen. In der App lädt das Gerät die Seite selbst.
  Aus anderen Apps geht es über „Teilen“ → Codex Culinarium: Auf Android, iPhone und iPad
  zeigt das Teilen-Fenster Titel und Foto, „Speichern“ legt das Rezept in eine Warteliste
  ohne Obergrenze, und die App übernimmt beim nächsten Öffnen alle wartenden Rezepte.
  Gibt es ein Rezept von derselben Seite schon, fragt die App nach (vorhandenes öffnen,
  trotzdem neu anlegen oder abbrechen); aus der Warteliste wird es übersprungen und gemeldet
- **Rezept aus einem Foto:** Kochbuchseite, Zeitschrift oder Zettel abfotografieren, auch
  mehrere Seiten. Der Text wird auf dem Gerät gelesen (Android: Tesseract, iPhone und iPad:
  Texterkennung von iOS), nichts verlässt das Handy. Gedruckter Text klappt gut,
  Handschrift nur teilweise. Unsichere Stellen sind vor dem Speichern markiert
- **Rezept aus einem Text:** Nachricht, E-Mail oder PDF-Text einfügen oder über „Teilen“
  schicken. Titel, Zutaten und Schritte trennt die App selbst; vor dem Speichern lässt sich
  jede Zeile umstellen
- **Nährwerte:** Kalorien, Eiweiß, Fett und Kohlenhydrate je Portion. Sie kommen beim Import
  mit, wenn die Quelle sie angibt, oder werden eingetragen
- **Verschicken:** Rezept als Text oder PDF an Freunde, mit den gerade eingestellten Mengen.
  Den Text kann Codex Culinarium wieder einlesen
- **Suche** über Namen, Zutaten, Schlagwörter und Schritte; Umlaute sind egal
  („kurbis“ findet „Kürbis“)
- **Persönliches:** Favoriten, „Will ich kochen“, eigene Bewertung und „Zuletzt gekocht“,
  je Benutzer getrennt
- **Merken:** Favoriten (Herz) und „Will ich kochen“ (Lesezeichen) direkt auf der Rezeptseite
- **Drucken:** Rezeptblatt über den Druckdialog des Geräts, dort auch als PDF
- **Liste oder Raster**, gruppiert nach Kategorien; Kategorien und Schlagwörter
  umbenennen, ordnen und löschen
- **Rezeptansicht:** Portionen umrechnen, Mengen in den Schritten hervorgehoben
- **Kochmodus:** ein Schritt pro Seite, großer Text, Bildschirm bleibt an, Timer direkt
  aus dem Schritt („15 Minuten köcheln“)
- **Wochenplan:** Rezepte auf Tage und Mahlzeiten legen, Zutaten der Woche
  zusammenrechnen. In den Einstellungen komplett abschaltbar
- **Einkaufsliste:** Die Zutaten der Woche oder aller „Will ich kochen“-Rezepte, zusammengezählt
  zum Abhaken. Die Haken bleiben für die Woche gespeichert
- **Einkaufen mit GoodsList:** Zutaten per Tipp in eine
  [GoodsList](https://www.goodslist.de)-Liste schreiben. Die App spricht deinen
  GoodsList-Server direkt an (IP und Port reichen, z. B. `192.168.178.30:8080`).
  Ist er gerade nicht erreichbar, merkt sich die App die Zutaten und schickt sie nach.
  Der Name, unter dem die Einträge erscheinen, ist einstellbar (Standard „Codex Culinarium“)
- **Export und Import** aller Rezepte als JSON-Datei, in der App auch ohne Server
- **Darstellung:** hell (Standard), dunkel oder wie das System; Deutsch und Englisch.
  Mit Server gelten Darstellung, Sprache und Reiter auf allen Geräten gleich
- **Server:** Benutzer mit Rechten (Administrator, Bearbeiten; ohne „Bearbeiten“ lassen sich
  Rezepte und Wochenplan nur ansehen), Anmeldeschutz, Verwaltungsprotokoll, nächtliche
  Sicherung der Datenbank

## Installieren

Der Server wird als Docker-Image bereitgestellt:
`ghcr.io/retropeter/codex-culinarium:latest`. Es gibt das Image für Intel/AMD (amd64) und für
ARM mit 64 Bit (arm64, z. B. Raspberry Pi mit 64-Bit-System); Docker wählt die passende
Fassung selbst.

### Synology NAS (Container Manager)

Voraussetzung: DSM 7.2 oder neuer mit **Container Manager**.

1. **Ordner anlegen:** In der File Station unter `docker` einen Ordner `codex-culinarium`
   und darin einen Ordner `data` anlegen.
2. **Benutzer-ID ermitteln:** [`docker-compose.yml`](docker-compose.yml) enthält
   `user: "1026:100"`. Das ist meist der erste angelegte Benutzer; prüfen lässt es sich
   per SSH mit `id <Benutzername>`. Dieser Benutzer braucht Lese- und Schreibrechte auf
   `docker/codex-culinarium/data`.
3. **Projekt anlegen:** Container Manager → Projekt → Erstellen. Als Pfad
   `docker/codex-culinarium` wählen, als Quelle „docker-compose.yml erstellen“ und den Inhalt
   von [`docker-compose.yml`](docker-compose.yml) einfügen.
4. **Starten:** Danach zeigt `http://<NAS-IP>:4040/api/v1/system` die Version an.
5. **Einrichten:** Im Browser `http://<NAS-IP>:4040` öffnen oder in der App unter
   Einstellungen → „Mit Server verbinden“ diese Adresse eingeben und den ersten Benutzer
   (Administrator) anlegen.

### Andere Systeme mit Docker

Neben `docker-compose.yml` einen Ordner `data` anlegen, `user` (UID:GID) anpassen, dann
`docker compose up -d`.

### GoodsList

In der App unter Einstellungen → GoodsList die Adresse des GoodsList-Servers und die Listen-ID
eintragen. Mit Server gelten die Angaben für das Konto: Sie werden mit allen Geräten
abgeglichen, und die Weboberfläche schickt die Zutaten damit über den Codex-Culinarium-Server.
Jeder Benutzer trägt seine eigene Liste ein. Listen-ID und Zutaten gehen nur an Adressen, unter
denen sich wirklich GoodsList meldet.

### Sicherheit und Sicherung

- Den Port 4040 **nicht direkt ins Internet** freigeben. Für unterwegs ein VPN nutzen
  oder einen Reverse-Proxy mit HTTPS.
- **http nur lokal:** Ihren Server und GoodsList erreicht die App unverschlüsselt per http
  nur im lokalen Netz und per VPN (private IP-Adressen, `nas.local`, `nas.lan` …). Alle
  anderen Adressen brauchen https. Ohne Angabe probiert sie zuerst https, dann http.
- Der Container läuft ohne Root-Rechte, mit schreibgeschütztem Dateisystem und ohne
  Sonderrechte.
- **Anmeldeschutz:** Nach 10 Fehlversuchen in 15 Minuten ist der Absender 15 Minuten
  gesperrt; ein Konto selbst erst nach 50 Fehlversuchen in einer Stunde.
- **Hinter einem Reverse-Proxy** in der `docker-compose.yml`
  `CULINARIUM_TRUSTED_PROXIES=172.16.0.0/12` aktivieren.
- **Nur Heimnetz:** Mit `CULINARIUM_NETWORK=lan` bedient der Server nur Geräte aus
  privaten Netzen (Heimnetz, VPN).
- Der Import per Link ruft vom Server aus nur öffentliche Adressen ab, keine Geräte im
  eigenen Netz.
- Der Ordner `data` enthält Datenbank und Fotos und gehört in die Datensicherung. Der
  Server sichert die Datenbank zusätzlich jede Nacht unter `data/backups`; Zurückspielen
  über Einstellungen → Server → Sicherungen. Danach gilt der Stand der Sicherung auf allen
  Geräten: Die Apps übernehmen ihn beim nächsten Abgleich ganz. Was seit der Sicherung
  dazukam oder noch nicht abgeglichen war, entfällt auch dort.

## Datenschutz

**Die App** speichert Rezepte, Fotos, Plan und Einstellungen auf dem Gerät. Sie spricht
nur mit deinem eigenen Server, deinem GoodsList-Server und mit Rezeptseiten, deren Link
du zum Import eingibst. Fotos für „Aus einem Foto“ liest das Gerät selbst; sie werden
weder ins Rezept übernommen noch übertragen. Keine Werbung, keine Nutzungsanalyse, keine Absturzberichte.

**Der Server** sammelt keine Daten für Dritte. Nach außen geht nur der Abruf einer
Rezeptseite, wenn jemand in der Weboberfläche einen Link importiert, und die Weitergabe
an GoodsList. Bei jeder Anmeldung und jedem Fehlversuch schreibt der Server Benutzername
und IP-Adresse in sein Protokoll; die Einträge bleiben so lange, wie Docker das
Container-Protokoll aufbewahrt.

Vollständig: [Datenschutzerklärung](https://www.codexculinarium.de/datenschutz.html) und
[Impressum](https://www.codexculinarium.de/impressum.html).

## Build (GitHub Actions)

Alle Builds starten nur mit einer neuen Version: Ein veröffentlichtes Release legt den Tag
`vX.Y.Z` an und löst sie gemeinsam aus.

`.github/workflows/docker.yml` baut das Server-Image. Vorher laufen `cargo clippy`
(Warnungen gelten als Fehler) und `cargo test`. Das Image wird unter `ghcr.io/retropeter/codex-culinarium` mit `latest` und
der Versionsnummer veröffentlicht.

`android-release.yml` baut die signierte APK und hängt sie mit Prüfsumme an das Release.

Für iPhone und iPad gibt es zwei Läufe:

- `ios.yml`: unsignierte IPA zum Testen
- `ios-store.yml`: signierte IPA für den App Store, geht direkt zu TestFlight

Schlüssel und Zertifikate liegen als Repository-Secrets bei GitHub, nie im Repo.

## Selbst bauen

Voraussetzung sind [Rust](https://rustup.rs) (stable) und [Flutter](https://flutter.dev) (stable).

```
cd app
flutter build web --release --no-web-resources-cdn
cd ../server
cargo test
CULINARIUM_WEB=../app/build/web cargo run --release
```

Der Server läuft dann auf `http://localhost:4040`, die Daten liegen in `server/data`.
Einstellbar über Umgebungsvariablen: `CULINARIUM_DATA` (Datenordner),
`CULINARIUM_BIND` (Adresse und Port, Standard `0.0.0.0:4040`),
`CULINARIUM_TRUSTED_PROXIES`, `CULINARIUM_NETWORK` (siehe Sicherheit) und
`CULINARIUM_WEB` (Ordner der Weboberfläche, Standard `web`).

Android-App (APK): `cd app && flutter build apk --release`.

Tests der App, einschließlich Abgleich zweier Geräte über einen frisch gestarteten Server:

```
TZ=Europe/Berlin CULINARIUM_TEST_URL=http://127.0.0.1:4040 flutter test
```

## Projektaufbau

```
server/src/lib.rs        alle Routen der API
server/src/sync.rs       Abgleich: Änderungsnummern, Konflikte, gelöschte Einträge
server/src/recipes.rs    Rezepte prüfen, laden und schreiben
server/src/import.rs     Import per Link (geschützt gegen Zugriffe ins eigene Netz)
server/src/parse.rs      Zutaten, Zeiten und Timer aus Text
server/src/routes/       Benutzer, Kategorien, GoodsList, Verwaltung
server/migrations/       Datenbankstruktur
server/tests/            Tests der API
app/lib/data/kitchen.dart  Bestand auf dem Gerät und Abgleich
app/lib/data/            Ablage, Rezept-Import
app/lib/pages/           Seiten der App
docs/                    Logo
```

## Zweckbestimmung

Codex Culinarium ist ein kostenloses, nicht-kommerzielles Open-Source-Projekt. Die Apps (iOS
im App Store, Android als APK am Release) sind ebenfalls kostenlos, ohne Werbung und ohne In-App-Käufe.
Fehler bitte über die [Issues](https://github.com/RetroPeter/Codex-Culinarium/issues) melden.

## Unterstützen

Codex Culinarium ist kostenlos und frei. Wenn du das Projekt unterstützen willst, freue ich
mich über einen Kaffee.

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

## Lizenz

© 2026 Peter Schäfer (RetroPeter) · [www.RetroPeter.de](https://www.RetroPeter.de)

Codex Culinarium ist freie Software unter der
[GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0). Einzelheiten stehen in
[`NOTICE.md`](NOTICE.md).

**Name und Logo** „Codex Culinarium“, das R-Logo mit Löffel und das App-Symbol sind davon
ausgenommen (AGPL-3.0, Abschnitt 7 c und e): Wer Codex Culinarium weitergibt, muss einen
eigenen Namen und ein eigenes Logo verwenden und darf seine Fassung nicht als das
Original ausgeben.

Enthaltene Bestandteile Dritter behalten ihre eigenen Lizenzen (Übersicht in
[`NOTICE.md`](NOTICE.md)).
