# Lexodle's server

Accounts, and the games and progress of players who sign in with Google, so that they can play on
any device, and what they share with each other: leaderboards, friends and versus games. The app works without it, and players who don't sign in never call it. It is one
Cloudflare Worker with one D1 database, and has no dependencies.

## What it keeps

| Table | What is in it |
| --- | --- |
| `accounts` | a random ID, and Google's permanent ID for the player. No email, name or photo |
| `sessions` | the devices signed in: the hash of each one's token, and the day it was last used |
| `games` | each finished game with its guesses, under its ID (`gameKey` in `app/lib/merge.dart`) |
| `progress` | dailies, achievements, lex and learning, as one JSON text that the app joins |
| `players` | the profile others see: the name, icon and colour set in the app (never the photo), whether the name may show on leaderboards, a friend code, and the days in a row with a daily |
| `results` | how each daily went: tries, skill, luck, risk, whether a hint was used, and the guesses |
| `friends` | who asked whom, who is friends and who is blocked |
| `matches`, `match_players` | versus games: the puzzle, who is in it and how it went for each |

All of it goes when the account is deleted. The puzzle of a versus stays for the others in it.

Settings, saved words and their notes never reach it. The log holds the kind of an error and nothing
else: no addresses of players, words or guesses.

## What it answers

`Authorization: Bearer <token>` goes with everything but the first two, and `lexodle-version` with
everything after the account. Answers are JSON; a refusal is `{"error": "<code>"}`.

| Request | What it does |
| --- | --- |
| `GET /` | says that it is there |
| `POST /v1/signin` `{idToken}` | checks Google's token, makes the account if there is none, and gives `{token, created}` |
| `POST /v1/signout` | ends this device's session |
| `DELETE /v1/account` | erases the account and everything kept for it, on every device |
| `GET /v1/games?after=N` | up to 100 games written after number N: `{games, next, more}` |
| `POST /v1/games` `{games: [{id, body}]}` | keeps up to 100 games. Sending one again changes nothing |
| `GET /v1/progress` | `{rev, progress}`; revision 0 before there is any |
| `PUT /v1/progress?rev=N` | replaces the progress the device last saw as revision N, and gives the new `rev` |

What players share (`src/players.js`). A `daily` is `lang`, `mode` (by name) and `day`
(`YYYY-MM-DD`). A `result` is `score` (the tries, or in blitz the words solved; null when not
solved), `skill`, `luck`, `risk` (null when the mode has none) and `game`, a JSON object with the
guesses that the server never looks inside.

| Request | What it does |
| --- | --- |
| `GET /v1/player` | your profile: `{id, code, name, icon, colour, named}`; made at the first call |
| `PUT /v1/player` `{name, icon, colour, named}` | changes it. `named` shows the name on leaderboards; off at first |
| `POST /v1/results` `{…daily, …result, hinted}` | keeps how a daily went, the first time only, and answers as the next one |
| `GET /v1/results?…daily` | `{place, of, everyone: [[score, skill, luck, risk]], friends: [{player, …result, hinted}]}`; only once you finished that daily |
| `GET /v1/board?…daily&days=1\|7\|30` | `{of, rows}`: the first 100 places, you and your friends. One day: the fewest tries first, only once you finished it. More: the most dailies solved, then the lowest mean. Equal ones share a place |
| `GET /v1/friends?day=` | `{friends, requests, asked, blocked}`; each friend with `done` of `plays` dailies that day, `streak`, and your versus `wins`, `ties` and `losses` |
| `POST /v1/friends` `{code}` | asks the player with that friend code; `{state}` is `friend` if they had asked you |
| `POST /v1/friends/accept` `{id}` | says yes to who asked |
| `POST /v1/friends/block` `{id}` | ends it and hides the two from each other |
| `DELETE /v1/friends` `{id}` | ends it, turns a request down, takes yours back, or unblocks |
| `POST /v1/versus` `{lang, mode, puzzle, with: [ids]}` | starts a versus, with friends or alone, for 7 days |
| `GET /v1/versus` | yours, the newest first: `{versus: [{id, lang, mode, puzzle, ends, over, players}]}` |
| `GET /v1/versus?id=` | one, with the guesses; the puzzle only once you joined |
| `POST /v1/versus/join` `{id}` | joins by the ID in its link, up to 10 players |
| `POST /v1/versus/result` `{id, …result}` | keeps how it went, the first time only |
| `DELETE /v1/versus` `{id}` | leaves one that you have not finished |

A player who does not show the name comes as `{}` to everyone but friends, and so do two players of
whom one blocked the other. The scores of the others in a versus come once you finished it, or it is
over. Hints show to friends only.

- **401** `signed_out`: sign in again.
- **403** `not_finished`: you have not finished that daily.
- **409** `changed`: another device saved first. Fetch, join and try again. For friends and versus:
  `too_many`, `full`, `over` or `not_in_it`.
- **413** `too_big`: over 1 MB, or a game over 100,000 characters.
- **426** `update_needed`: the app is older than `MIN_VERSION` and must be updated before it can
  sync. It can still sign out and delete its account.

The two devices are joined in the app, by the rules in `app/lib/merge.dart`. The server never looks
inside a game or the progress.

It believes what the app says of a daily: it checks that the day is on somewhere (or was in the last
two days) and that the numbers are possible, not that the game was played well or honestly.

A name that has to go is taken off the leaderboards by hand, in the database:
`UPDATE players SET hidden = 1 WHERE id = '…'`. Friends still see it.

## Limits

An account keeps 10,000 games, as a device does (the oldest go first), and 10 devices. A device not
used for 180 days signs in again.

It is made for Cloudflare's free plan, which stops at its daily limits and never sends a bill. There is
no limit per player on requests, so someone set on it could use up a day's allowance. Sync would then
wait for the next day, and nothing on a device would be lost.

## Testing

`npm test` in this folder, with Node 22.19 or later. Nothing needs installing: the tests run the real
queries on the SQLite that comes with Node.

## Putting it online

By hand only: the **Server** workflow, run from `main`. It tests, applies the migrations that are new
and deploys. It needs two repository secrets, `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`, and
two values in `wrangler.jsonc` that are not secret: `database_id` and `GOOGLE_CLIENT_ID`.

A migration that has been applied is never edited: a change is a new file in `migrations`.
