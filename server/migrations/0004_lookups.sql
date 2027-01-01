-- What everyone adds up to is the same for whoever asks: it is worked out once
-- in a while and kept here, so a request reads one row and not every player's
-- (src/shared.js). Nothing in it is one player's own; it is only ever read by
-- the server, which adds what is the asker's to it.
CREATE TABLE snapshots (
  key TEXT PRIMARY KEY,
  made INTEGER NOT NULL, -- when, in milliseconds
  body TEXT NOT NULL, -- as JSON
  claimed INTEGER NOT NULL DEFAULT 0 -- when a request set out to make it again; 0 when none is
) WITHOUT ROWID;

-- A friend's dailies of one day, and not of all time.
DROP INDEX dailies_account;
CREATE INDEX dailies_account ON dailies (account, day);
