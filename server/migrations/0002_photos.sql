-- Weitere Fotos je Rezept (Namen wie bei `image`), als JSON-Liste
ALTER TABLE recipes ADD COLUMN photos TEXT NOT NULL DEFAULT '[]';
