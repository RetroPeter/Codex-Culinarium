-- Nährwerte je Portion als JSON {kcal, protein, fat, carbs}; NULL = keine Angaben
ALTER TABLE recipes ADD COLUMN nutrition TEXT;
