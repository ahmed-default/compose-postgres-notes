-- This file is run by the postgres image once, from /docker-entrypoint-initdb.d,
-- and only when the data directory is empty. That one sentence is the whole
-- lesson of this repo: with no volume the data directory is empty on every
-- `docker compose up`, so this table is created empty every time.
CREATE TABLE IF NOT EXISTS notes (
  id SERIAL PRIMARY KEY,
  text TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
