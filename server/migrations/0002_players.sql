-- What players share with each other: the profile others see, results of
-- dailies, friends and versus games. All of it goes with the account.

-- The profile as others see it. `named` is the player's own choice to show the
-- name on leaderboards; `hidden` is set by hand for a name that has to go, and
-- wins over it.
CREATE TABLE players (
  account TEXT PRIMARY KEY REFERENCES accounts (id) ON DELETE CASCADE,
  id TEXT NOT NULL UNIQUE, -- found by search, and shown to other players
  name TEXT NOT NULL DEFAULT '',
  search TEXT NOT NULL DEFAULT '', -- the name in small letters with no accents
  icon TEXT NOT NULL DEFAULT 'ghost',
  colour INTEGER NOT NULL DEFAULT 0,
  named INTEGER NOT NULL DEFAULT 0,
  hidden INTEGER NOT NULL DEFAULT 0,
  -- days in a row with a daily, up to `last`, counted at each result
  streak INTEGER NOT NULL DEFAULT 0,
  last TEXT NOT NULL DEFAULT ''
) WITHOUT ROWID;
CREATE INDEX players_search ON players (search);

-- How a daily went, once for each player.
CREATE TABLE results (
  lang TEXT NOT NULL,
  mode TEXT NOT NULL, -- by name, as in dailyGameKey (app/lib/share_link.dart)
  day TEXT NOT NULL,
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  score INTEGER, -- the tries, or in blitz the words solved; NULL: not solved
  skill REAL,
  luck REAL,
  risk REAL,
  hinted INTEGER NOT NULL,
  game TEXT NOT NULL, -- the guesses, as JSON, for friends who finished it too
  PRIMARY KEY (lang, mode, day, account)
) WITHOUT ROWID;
CREATE INDEX results_account ON results (account, day);

-- What `account` made of `other`: 'asked' to be friends, 'friend' (a row each
-- way) or 'blocked'.
CREATE TABLE friends (
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  other TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  state TEXT NOT NULL CHECK (state IN ('asked', 'friend', 'blocked')),
  PRIMARY KEY (account, other)
) WITHOUT ROWID;
CREATE INDEX friends_other ON friends (other, account);

-- A versus game: one puzzle, the same for everyone in it, until `ends`. A live
-- one is played by two at once: `starts` is set when both are there, and until
-- then `ends` is how long it waits for them.
CREATE TABLE matches (
  id TEXT PRIMARY KEY, -- in its link: who has it can join
  lang TEXT NOT NULL,
  mode TEXT NOT NULL,
  puzzle TEXT NOT NULL,
  live INTEGER NOT NULL DEFAULT 0,
  starts INTEGER,
  ends INTEGER NOT NULL
) WITHOUT ROWID;

CREATE TABLE match_players (
  match TEXT NOT NULL REFERENCES matches (id) ON DELETE CASCADE,
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  joined INTEGER NOT NULL,
  done INTEGER, -- when; the rest is as in results
  score INTEGER,
  skill REAL,
  luck REAL,
  risk REAL,
  game TEXT,
  PRIMARY KEY (match, account)
) WITHOUT ROWID;
CREATE INDEX match_players_account ON match_players (account, match);
