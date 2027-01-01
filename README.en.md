<p align="center">
  <img src="docs/codex-culinarium-logo.png" width="320" alt="Codex Culinarium">
</p>

<h1 align="center">Codex Culinarium</h1>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> | 🇬🇧 <b>English</b></p>

<p align="center"><b>Your recipes on your phone, even without a connection. With your own server for syncing if you want one. Free, no ads, no tracking.</b></p>

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

**Codex Culinarium** has two parts:

- **Codex Culinarium app** (`app/`): app for Android, iPhone and iPad, written in Flutter.
  Recipes, photos, the meal plan and the shopping list live on the device. The app needs
  neither a server nor the internet.
- **Codex Culinarium Server** (`server/`): runs on your NAS or server and syncs your devices
  whenever they reach it, for example back on your home network. It also adds users,
  backups and a **web interface**. Written in Rust, a single program with SQLite.

> The app is still in testing.

<p align="center"><img src="docs/screenshots/app-en.png" width="760" alt="App: meal plan, recipe and cooking mode"></p>

<p align="center"><img src="docs/screenshots/web-en.png" width="760" alt="The server's web interface"><br><sub>Top: the app (meal plan, recipe, cooking mode). Bottom: the server's web interface.</sub></p>

## Features

- **Works without a server:** creating, searching, cooking, planning and shopping all
  happen on the device. You can connect a server later; whatever is already on the
  device gets uploaded
- **Sync:** the app keeps track of changes and sends them once the server is reachable
  (when the app opens, every two minutes and on demand). The cloud at the top shows the
  state: green in sync, navy syncing, grey unreachable, red error; without a server it
  stays hidden. If a recipe was changed on two
  devices at the same time, the app shows both versions side by side and you decide.
  Deleted recipes and plan entries disappear on every device
- **Recipes:** cover photo and up to 12 more photos, category, tags, servings, prep and cooking time, ingredients with
  amount and unit, steps, notes and source. Ingredients can be pasted as text
  ("200 g flour", "1 ½ tsp salt") and are split up
- **Import from a link:** pages with recipe data (schema.org/Recipe) come in with photo,
  ingredients, steps and times. In the app the device fetches the page itself. From other
  apps use "Share" → Codex Culinarium: on Android, iPhone and iPad the share sheet shows
  title and photo, "Save" adds the recipe to a queue with no limit, and the app imports
  everything waiting the next time it opens. If a recipe from the same page already
  exists, the app asks first (open existing, add anyway or cancel); from the queue it is
  skipped and reported
- **Recipe from a photo:** photograph a cookbook page, magazine or note, several pages if
  needed. The text is read on the device (Android: Tesseract, iPhone and iPad: iOS text
  recognition), nothing leaves the phone. Printed text works well, handwriting only
  partly. Uncertain lines are marked before you save
- **Recipe from text:** paste a message, email or PDF text, or send it via “Share”. The app
  separates title, ingredients and steps; you can reassign every line before saving
- **Nutrition:** calories, protein, fat and carbohydrates per serving, filled in on import if
  the source provides them, or entered by hand
- **Send:** a recipe as text or PDF to friends, with the amounts as currently set. Codex
  Culinarium can read that text back in
- **Search** across names, ingredients, tags and steps, ignoring accents
- **Personal marks:** favourites, "want to cook", your own rating and "last cooked",
  kept per user
- **Marks:** favourites (heart) and "want to cook" (bookmark) right on the recipe page
- **Print:** recipe sheet via the device's print dialog, which can also save a PDF
- **List or grid**, grouped by category; rename, order and delete categories and tags
- **Recipe view:** scale servings, amounts highlighted in the steps
- **Cook mode:** one step per page, large text, screen stays on, timers straight from the
  step ("simmer for 15 minutes")
- **Meal plan:** put recipes on days and meals, add up the week's ingredients. Can be
  switched off completely in the settings
- **Shopping list:** the week's ingredients or those of all "want to cook" recipes, added up
  and ready to tick off. Ticks are kept for the week
- **Shopping with GoodsList:** send ingredients to a [GoodsList](https://www.goodslist.de)
  list with one tap. The app talks to your GoodsList server directly (IP and port are
  enough, e.g. `192.168.178.30:8080`). If it cannot be reached, the app remembers the
  ingredients and sends them later. The name shown in the list is configurable
  (default "Codex Culinarium")
- **Export and import** of all recipes as a JSON file, in the app even without a server
- **Appearance:** light (default), dark or system; German and English. With a server,
  appearance, language and tabs are the same on all devices
- **Server:** users with permissions (administrator, editing; without "editing", recipes and
  meal plan are view-only), login protection, admin log, nightly database backup

## Installation

The server ships as a Docker image: `ghcr.io/retropeter/codex-culinarium:latest`. It is
available for Intel/AMD (amd64) and 64-bit ARM (arm64, e.g. a Raspberry Pi with a 64-bit
system); Docker picks the matching variant by itself.

### Synology NAS (Container Manager)

Requires DSM 7.2 or later with **Container Manager**.

1. **Create folders:** in File Station, create a folder `codex-culinarium` under `docker`
   and a folder `data` inside it.
2. **Find the user ID:** [`docker-compose.yml`](docker-compose.yml) contains
   `user: "1026:100"`. That is usually the first user created; check via SSH with
   `id <username>`. This user needs read and write access to `docker/codex-culinarium/data`.
3. **Create the project:** Container Manager → Project → Create. Choose
   `docker/codex-culinarium` as the path, "Create docker-compose.yml" as the source and paste
   the contents of [`docker-compose.yml`](docker-compose.yml).
4. **Start:** `http://<NAS-IP>:4040/api/v1/system` then shows the version.
5. **Set up:** open `http://<NAS-IP>:4040` in a browser, or enter that address in the app
   under Settings → "Connect to server", and create the first user (administrator).

### Other systems with Docker

Create a folder `data` next to `docker-compose.yml`, adjust `user` (UID:GID), then run
`docker compose up -d`.

### GoodsList

In the app, enter the GoodsList server address and the list ID under Settings → GoodsList.
With a server, these details belong to the account: they are synced to all devices, and the
web interface uses them to send ingredients through the Codex Culinarium server. Each user
enters their own list. The list ID and ingredients are only sent to addresses where GoodsList
actually responds.

### Security and backup

- Do **not** expose port 4040 directly to the internet. Use a VPN on the road, or a
  reverse proxy with HTTPS.
- **http on the local network only:** the app reaches its server and GoodsList via
  unencrypted http only on the local network and via VPN (private IP addresses,
  `nas.local`, `nas.lan` …). All other addresses need https. Without a scheme it tries
  https first, then http.
- The container runs without root, with a read-only file system and no extra privileges.
- **Login protection:** after 10 failed attempts within 15 minutes the sender is blocked
  for 15 minutes; an account itself only after 50 failed attempts within an hour.
- **Behind a reverse proxy**, enable `CULINARIUM_TRUSTED_PROXIES=172.16.0.0/12` in
  `docker-compose.yml`.
- **Home network only:** with `CULINARIUM_NETWORK=lan` the server only serves devices on
  private networks (home network, VPN).
- Link import on the server only fetches public addresses, never devices on your own
  network.
- The `data` folder holds the database and photos and belongs in your backup. The server
  also backs up the database every night to `data/backups`; restore via Settings → Server →
  Backups. After that the state of the backup applies on every device: the apps adopt it
  completely at their next sync. Whatever was added since the backup, or had not been
  synced yet, is dropped there too.

## Privacy

**The app** stores recipes, photos, plan and settings on the device. It only talks to
your own server, your GoodsList server and recipe pages whose link you enter for import.
Photos for “From a photo” are read by the device itself; they are neither added to the recipe nor transmitted.
No ads, no usage analytics, no crash reports.

**The server** collects no data for third parties. The only outgoing traffic is fetching
a recipe page when someone imports a link in the web interface, and forwarding to
GoodsList. On every login and failed attempt the server logs the user name and IP
address; the entries stay as long as Docker keeps the container log.

In full: [privacy policy](https://www.codexculinarium.de/en/privacy.html) and
[legal notice](https://www.codexculinarium.de/en/legal.html).

## Build (GitHub Actions)

All builds start only with a new version: publishing a release creates the tag `vX.Y.Z` and
triggers them together.

`.github/workflows/docker.yml` builds the server image. `cargo clippy` (warnings are errors)
and `cargo test` run first. The image is published as `ghcr.io/retropeter/codex-culinarium` with `latest` and the
version number.

`android-release.yml` builds the signed APK and attaches it with a checksum to the release.

There are two runs for iPhone and iPad:

- `ios.yml`: unsigned IPA for testing
- `ios-store.yml`: signed IPA for the App Store, goes straight to TestFlight

Keys and certificates are stored as repository secrets on GitHub, never in the repo.

## Building it yourself

You need [Rust](https://rustup.rs) (stable) and [Flutter](https://flutter.dev) (stable).

```
cd app
flutter build web --release --no-web-resources-cdn
cd ../server
cargo test
CULINARIUM_WEB=../app/build/web cargo run --release
```

The server then runs on `http://localhost:4040`, with its data in `server/data`.
Environment variables: `CULINARIUM_DATA` (data folder), `CULINARIUM_BIND` (address and
port, default `0.0.0.0:4040`), `CULINARIUM_TRUSTED_PROXIES`, `CULINARIUM_NETWORK` (see
security) and `CULINARIUM_WEB` (web interface folder, default `web`).

Android app (APK): `cd app && flutter build apk --release`.

App tests, including sync between two devices against a freshly started server:

```
CULINARIUM_TEST_URL=http://127.0.0.1:4040 flutter test
```

## Purpose

Codex Culinarium is a free, non-commercial open-source project. The apps (iOS on the
App Store, Android as an APK on the release) are free as well, with no ads and no in-app purchases. Please report bugs via
the [issues](https://github.com/RetroPeter/Codex-Culinarium/issues).

## Support

Codex Culinarium is free. If you would like to support the project, I'm happy about a coffee.

<p align="center"><a href="https://www.buymeacoffee.com/RetroPeter"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60" width="217"></a></p>

## License

© 2026 Peter Schäfer (RetroPeter) · [www.RetroPeter.de](https://www.RetroPeter.de)

Codex Culinarium is free software under the
[GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0). Details are in
[`NOTICE.md`](NOTICE.md).

**Name and logo** "Codex Culinarium", the R logo with the spoon and the app icon are excluded
(AGPL-3.0, section 7 c and e): anyone redistributing Codex Culinarium must use their own name
and logo and must not present their version as the original.

Third-party components keep their own licenses (overview in [`NOTICE.md`](NOTICE.md)).
