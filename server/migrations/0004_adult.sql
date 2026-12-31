-- The words for adults (app/lib/packs.dart): `adult` is 1 for a player who
-- switched them on and whom Google said to be 18 or over. No age is kept.
ALTER TABLE accounts ADD COLUMN adult INTEGER NOT NULL DEFAULT 0;
-- and for a versus played with them, which is for such players only
ALTER TABLE matches ADD COLUMN adult INTEGER NOT NULL DEFAULT 0;
