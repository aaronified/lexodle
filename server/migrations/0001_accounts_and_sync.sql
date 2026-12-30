-- What Lexodle's server keeps: who a player is to Google (an ID, never an email,
-- a name or a photo), the devices signed in, and the player's games and progress.

CREATE TABLE accounts (
  id TEXT PRIMARY KEY,
  -- the `sub` of Google's token: permanent, and means nothing outside Google
  google TEXT NOT NULL UNIQUE,
  created INTEGER NOT NULL,
  -- the number of the last game row written: a device asks for those after the
  -- last one it has seen
  seq INTEGER NOT NULL DEFAULT 0,
  -- how many games are kept, so that an upload need not count them
  games INTEGER NOT NULL DEFAULT 0
) WITHOUT ROWID;

-- A signed-in device. Only the hash of its token is kept.
CREATE TABLE sessions (
  hash TEXT PRIMARY KEY,
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  created INTEGER NOT NULL,
  used INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX sessions_account ON sessions (account);

-- A finished game with its guesses, under its ID (gameKey in app/lib/merge.dart).
-- The ID starts with the time the game ended, so by ID is oldest first.
CREATE TABLE games (
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  seq INTEGER NOT NULL,
  body TEXT NOT NULL,
  PRIMARY KEY (account, id)
) WITHOUT ROWID;
CREATE INDEX games_seq ON games (account, seq);

-- Everything else that is synced (dailies, achievements, lex, learning), as one
-- JSON text that the app joins. `rev` goes up by one with each change.
CREATE TABLE progress (
  account TEXT PRIMARY KEY REFERENCES accounts (id) ON DELETE CASCADE,
  rev INTEGER NOT NULL,
  body TEXT NOT NULL CHECK (json_valid(body))
) WITHOUT ROWID;
