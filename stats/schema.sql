-- Only sums. There is no line about a person or a device anywhere.
CREATE TABLE IF NOT EXISTS sums (
  source TEXT NOT NULL,            -- app, test (TestFlight) or apple
  kind TEXT NOT NULL,              -- see src/index.js
  day TEXT NOT NULL,               -- 2027-01-31
  name TEXT NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (source, kind, day, name)
) WITHOUT ROWID;
-- The browsers that may look, and links that let one more in, once. Only hashes.
CREATE TABLE IF NOT EXISTS doors (hash TEXT PRIMARY KEY, kind TEXT NOT NULL, until INTEGER NOT NULL) WITHOUT ROWID;
-- Apple's key (locked), what was fetched already, and how the last time went.
CREATE TABLE IF NOT EXISTS kept (name TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
