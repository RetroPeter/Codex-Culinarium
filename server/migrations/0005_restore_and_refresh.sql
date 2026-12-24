-- Feste Nummer dieser Datenbank; sie bleibt in jeder Sicherung erhalten. Daran erkennen die Apps
-- denselben Server wieder (leer = wird beim Start vergeben).
ALTER TABLE sync_counter ADD COLUMN server_id TEXT NOT NULL DEFAULT '';
-- Kennung des Datenstands: Sie wechselt, wenn eine Sicherung zurückgespielt wird. Daran erkennen
-- die Apps, dass der Stand des Servers ganz gilt (leer = wird beim Start vergeben).
ALTER TABLE sync_counter ADD COLUMN epoch TEXT NOT NULL DEFAULT '';
-- Kam die Antwort auf eine Erneuerung nicht an, gilt das vorige Erneuerungstoken weiter,
-- bis die App die neuen Tokens zum ersten Mal benutzt (wie im Cartarium Server).
ALTER TABLE sessions ADD COLUMN previous_refresh_hash TEXT;
