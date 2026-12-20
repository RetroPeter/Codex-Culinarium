-- Codex Culinarium: Grundschema. Zeiten als Unix-Sekunden, Tage als 'JJJJ-MM-TT'.

CREATE TABLE users (
    id                  INTEGER PRIMARY KEY,
    username            TEXT    NOT NULL UNIQUE COLLATE NOCASE,
    display_name        TEXT    NOT NULL,
    password_hash       TEXT    NOT NULL,
    is_admin            INTEGER NOT NULL DEFAULT 0,
    -- Rezepte anlegen, bearbeiten und löschen
    can_edit            INTEGER NOT NULL DEFAULT 1,
    can_change_password INTEGER NOT NULL DEFAULT 1,
    -- Code der eigenen GoodsList-Liste (leer = Server-Standard)
    goodslist_code      TEXT,
    -- Name, unter dem Zutaten in GoodsList erscheinen
    goodslist_author    TEXT    NOT NULL DEFAULT 'Codex Culinarium',
    -- Eigene Adresse des GoodsList-Servers (leer = die des Servers)
    goodslist_url       TEXT,
    -- Abgeglichene Einstellungen der Apps (Darstellung, Sprache, Wochenplan …) als JSON
    preferences         TEXT    NOT NULL DEFAULT '{}',
    created_at          INTEGER NOT NULL
);

-- Eine Anmeldung je Gerät. Gespeichert werden nur SHA-256-Werte der Tokens.
CREATE TABLE sessions (
    id              INTEGER PRIMARY KEY,
    user_id         INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device          TEXT    NOT NULL DEFAULT '',
    access_hash     TEXT    NOT NULL UNIQUE,
    access_expires  INTEGER NOT NULL,
    refresh_hash    TEXT    NOT NULL UNIQUE,
    refresh_expires INTEGER NOT NULL,
    created_at      INTEGER NOT NULL
);

CREATE TABLE settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE audit_log (
    id         INTEGER PRIMARY KEY,
    user_id    INTEGER REFERENCES users(id) ON DELETE SET NULL,
    action     TEXT    NOT NULL,
    detail     TEXT    NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL
);

-- Kategorien wie Suppen, Hauptgerichte, Backen; position = Reihenfolge in der Liste
CREATE TABLE categories (
    id       INTEGER PRIMARY KEY,
    name     TEXT    NOT NULL UNIQUE COLLATE NOCASE,
    position INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE tags (
    id   INTEGER PRIMARY KEY,
    name TEXT    NOT NULL UNIQUE COLLATE NOCASE
);

-- Fortlaufender Änderungszähler für den Abgleich mit den Apps
CREATE TABLE sync_counter (
    id    INTEGER PRIMARY KEY CHECK (id = 1),
    value INTEGER NOT NULL
);
INSERT INTO sync_counter (id, value) VALUES (1, 0);

-- Gelöschtes merken, damit Geräte es beim Abgleich ebenfalls löschen. kind: recipe | plan
CREATE TABLE tombstones (
    kind TEXT    NOT NULL,
    uid  TEXT    NOT NULL,
    seq  INTEGER NOT NULL,
    PRIMARY KEY (kind, uid)
);
CREATE INDEX tombstones_seq ON tombstones(seq);

CREATE TABLE recipes (
    id            INTEGER PRIMARY KEY,
    -- Weltweit eindeutig, vergibt das Gerät, auf dem das Rezept entstand
    uid           TEXT    NOT NULL UNIQUE,
    -- Steigt mit jeder Änderung; das Gerät schickt die Fassung, auf der seine Änderung beruht
    version       INTEGER NOT NULL DEFAULT 1,
    seq           INTEGER NOT NULL DEFAULT 0,
    name          TEXT    NOT NULL,
    description   TEXT    NOT NULL DEFAULT '',
    category_id   INTEGER REFERENCES categories(id) ON DELETE SET NULL,
    servings      REAL    NOT NULL DEFAULT 4,
    -- z. B. „Portionen“, „Stück“, „Blech“
    servings_unit TEXT    NOT NULL DEFAULT '',
    prep_minutes  INTEGER,
    cook_minutes  INTEGER,
    source_url    TEXT,
    source_name   TEXT,
    -- Dateiname im Bildordner
    image         TEXT,
    notes         TEXT    NOT NULL DEFAULT '',
    created_by    INTEGER REFERENCES users(id) ON DELETE SET NULL,
    created_at    INTEGER NOT NULL,
    updated_at    INTEGER NOT NULL
);
CREATE INDEX recipes_category ON recipes(category_id);
CREATE INDEX recipes_seq ON recipes(seq);

CREATE TABLE recipe_tags (
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    tag_id    INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (recipe_id, tag_id)
);
CREATE INDEX recipe_tags_tag ON recipe_tags(tag_id);

-- Zutaten in Reihenfolge; section gruppiert („Für den Teig“). Menge leer = „nach Geschmack“.
CREATE TABLE ingredients (
    id         INTEGER PRIMARY KEY,
    recipe_id  INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    position   INTEGER NOT NULL,
    section    TEXT    NOT NULL DEFAULT '',
    amount     REAL,
    amount_max REAL,
    unit       TEXT    NOT NULL DEFAULT '',
    food       TEXT    NOT NULL,
    note       TEXT    NOT NULL DEFAULT ''
);
CREATE INDEX ingredients_recipe ON ingredients(recipe_id, position);

CREATE TABLE steps (
    id            INTEGER PRIMARY KEY,
    recipe_id     INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    position      INTEGER NOT NULL,
    text          TEXT    NOT NULL,
    -- Vorschlag für den Timer im Kochmodus
    timer_seconds INTEGER
);
CREATE INDEX steps_recipe ON steps(recipe_id, position);

-- Persönliches je Benutzer und Rezept
CREATE TABLE user_recipes (
    user_id      INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipe_id    INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    favorite     INTEGER NOT NULL DEFAULT 0,
    want_to_cook INTEGER NOT NULL DEFAULT 0,
    rating       INTEGER,
    cooked_count INTEGER NOT NULL DEFAULT 0,
    last_cooked  INTEGER,
    -- Für „zuletzt geändert gewinnt“ beim Abgleich
    updated_at   INTEGER NOT NULL DEFAULT 0,
    seq          INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, recipe_id)
);

-- Wochenplan des Haushalts (alle Benutzer sehen denselben Plan).
-- meal: breakfast | lunch | dinner | snack. Ohne Rezept ist es eine Notiz („Reste vom Donnerstag“).
CREATE TABLE meal_plan (
    id         INTEGER PRIMARY KEY,
    uid        TEXT    NOT NULL UNIQUE,
    seq        INTEGER NOT NULL DEFAULT 0,
    updated_at INTEGER NOT NULL DEFAULT 0,
    day        TEXT    NOT NULL,
    meal       TEXT    NOT NULL,
    recipe_id  INTEGER REFERENCES recipes(id) ON DELETE CASCADE,
    note       TEXT    NOT NULL DEFAULT '',
    servings   REAL,
    position   INTEGER NOT NULL DEFAULT 0,
    created_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    created_at INTEGER NOT NULL
);
CREATE INDEX meal_plan_day ON meal_plan(day, meal, position);

-- Volltextsuche über Name, Beschreibung, Zutaten und Schlagwörter (vom Server gepflegt).
-- Trigramme finden auch Wortteile: „suppe“ findet „Kürbissuppe“, „kurbis“ findet „Kürbis“.
CREATE VIRTUAL TABLE recipe_search USING fts5(
    name, description, ingredients, tags,
    tokenize = 'trigram remove_diacritics 1'
);

INSERT INTO categories (name, position) VALUES
    ('Frühstück', 1), ('Vorspeisen', 2), ('Suppen', 3), ('Salate', 4),
    ('Hauptgerichte', 5), ('Beilagen', 6), ('Desserts', 7), ('Backen', 8), ('Getränke', 9);
