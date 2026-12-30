-- What the combined numbers of friends and of everyone are added up from. All of
-- it is worked out from what players already send, and goes with the account.

-- A player's day in one language and mode: the games finished, free play and
-- dailies, and what their guesses add up to. Who played on a day is read from it.
CREATE TABLE plays (
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  day TEXT NOT NULL, -- the day of the dailies (midnight in India)
  lang TEXT NOT NULL,
  mode TEXT NOT NULL,
  games INTEGER NOT NULL, -- those that count: practice does not, but is play
  won INTEGER NOT NULL,
  tries INTEGER NOT NULL, -- the guesses of the games won
  scored INTEGER NOT NULL, -- the guesses that skill and luck are sums over
  skill REAL NOT NULL,
  luck REAL NOT NULL,
  risky INTEGER NOT NULL, -- the guesses that risk is a sum over
  risk REAL NOT NULL,
  PRIMARY KEY (account, day, lang, mode)
) WITHOUT ROWID;
CREATE INDEX plays_day ON plays (day, account);
CREATE INDEX plays_mode ON plays (lang, mode, day);

-- A daily, guess by guess: [[word, words left, skill, luck, risk], ...].
CREATE TABLE dailies (
  lang TEXT NOT NULL,
  day TEXT NOT NULL,
  mode TEXT NOT NULL,
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  won INTEGER NOT NULL,
  guesses TEXT NOT NULL,
  PRIMARY KEY (lang, day, mode, account)
) WITHOUT ROWID;
CREATE INDEX dailies_account ON dailies (account);

-- A player's playstyle in one language and mode, as the app worked it out.
CREATE TABLE styles (
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  lang TEXT NOT NULL,
  mode TEXT NOT NULL,
  style TEXT, -- NULL: not rated yet
  games INTEGER NOT NULL,
  skill REAL,
  luck REAL,
  risk REAL,
  habits TEXT NOT NULL, -- the share of each of the five habits, as JSON
  PRIMARY KEY (account, lang, mode)
) WITHOUT ROWID;
CREATE INDEX styles_mode ON styles (lang, mode);

-- The achievements a player has in one language, as a JSON list of their names.
CREATE TABLE medals (
  account TEXT NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  lang TEXT NOT NULL,
  ids TEXT NOT NULL,
  PRIMARY KEY (account, lang)
) WITHOUT ROWID;
