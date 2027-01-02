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
| `players` | the profile others see: the name, icon and colour set in the app (never the photo), whether others may see the name, an ID that no other player has, and the days in a row with a daily |
| `results` | how each daily went: tries, skill, luck, risk, whether a hint was used, and the guesses |
| `friends` | who asked whom, who is friends and who is blocked |
| `plays`, `dailies` | worked out from `games` as they come in: what each day of play adds up to in a language and mode, and each daily guess by guess |
| `styles`, `medals` | the player's playstyle in each language and mode, and the names of the achievements they have |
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
| `GET /v1/player` | your profile: `{id, name, icon, colour, named}` (`named` is always true, for released apps); made at the first call, with an ID of 8 letters and digits |
| `PUT /v1/player` `{name, icon, colour}` | changes it. Others see all three. A `named` that a released app sends is not kept |
| `GET /v1/players?q=` | finds players: by the start of a name (2 letters or more; accents and capitals don't matter), or by a whole ID |
| `POST /v1/results` `{…daily, …result, hinted}` | keeps how a daily went, the first time only, and answers as the next one |
| `GET /v1/results?…daily` | `{place, of, everyone: [[score, skill, luck, risk]], friends: [{player, …result, hinted}]}`; only once you finished that daily. `everyone` is at most about 200 of the others, spread evenly over all places |
| `GET /v1/board?…daily&days=1\|7\|30` | `{of, rows}`: the first 100 lines (of equals always the same ones), you and all your friends. One day: the fewest tries first, only once you finished it. More: the most dailies solved, then the lowest mean. Equal ones share a place |
| `GET /v1/board?…daily` | the three of them at once: `{players: [{player, style}], boards: {"1", "7", "30"}}`, each board as above, but a row has `who`, the index of its player in `players`, in place of `player` and `style`. `"1"` is null until you finished the daily. Released apps send `days` |
| `GET /v1/friends?day=` | `{friends, requests, asked, blocked}`; each friend with `done` of `plays` dailies that day, `streak`, and your versus `wins`, `ties` and `losses` |
| `GET /v1/friends/day?id=&lang=&day=` | a friend's dailies of a day: `{dailies: [{mode, score, hinted}]}`; only the mode of one that you have not finished |
| `POST /v1/friends` `{id}` | asks that player; `{state}` is `friend` if they had asked you |
| `POST /v1/friends/accept` `{id}` | says yes to who asked |
| `POST /v1/friends/block` `{id}` | ends it and hides the two from each other |
| `DELETE /v1/friends` `{id}` | ends it, turns a request down, takes yours back, or unblocks |
| `POST /v1/versus` `{lang, mode, puzzle, with: [ids], live}` | starts a versus, with those players or alone, for 7 days; or a `live` one, for two |
| `GET /v1/versus` | yours, the newest first: `{versus: [{id, lang, mode, puzzle, ends, over, players}]}` |
| `GET /v1/versus?id=` | one, with the guesses; the puzzle only once you joined |
| `POST /v1/versus/join` `{id}` | joins by the ID in its link, up to 10 players |
| `POST /v1/versus/result` `{id, …result}` | keeps how it went, the first time only |
| `DELETE /v1/versus` `{id}` | leaves one that you have not finished, or turns it down |
| `GET /v1/versus/live?id=&version=` | the WebSocket of a live one, below |

Every player's name, icon and colour go to everyone, but two players of whom one blocked the other come
to each other as `{}`. A name taken down by hand (`hidden`) is sent as `''` to all but its player, and
the search finds it by the ID only. The app shows a player with no name as a "ghost" with four digits
from the ID. Players who blocked each other don't find one another. The scores of the others in a versus come once you finished it, or it is
over. Hints show to friends only.

### Friends and everyone, added up

`src/stats.js`. None of these is one person's number: an average or a share of everyone comes only
with 5 players or more (`null`, or left out, with fewer), one of friends with 2 or more, and a first
guess is named once 3 made it. An average is of each player's own, so one who plays a lot counts as
one. Everyone means who finished at least one game, of any kind, on the day or in the days in question.

| Request | What it does |
| --- | --- |
| `GET /v1/today?lang=&day=` | the today tab: `{players, dailies: {<mode>: {friends, done}}}`, how many finished each daily so far and how many played that day. Never how it went |
| `GET /v1/stats?…daily&days=1\|7\|30` | what a leaderboard adds up to: `{everyone, friends}`, each `{players, played, solved, mean, scores: [[score, how many]], skill, luck, risk}`. One day: only once you finished it |
| `GET /v1/analysis?…daily` | a daily guess by guess, once you finished it: `{everyone, friends, first: [[word, how many]]}`, each of the two `{players, guesses: [{n, solved, left, skill, luck, risk}]}` |
| `GET /v1/trends?from=…&day=&lang=&mode=` | up to 50 periods, by the days they start on: `{everyone, friends}`, each a list of `{players, games, won, tries, skill, luck, risk}`. Without `lang` or `mode`: all of them |
| `GET /v1/styles?lang=&mode=` | how many have each playstyle, of who played in the last 30 days: `{everyone, friends}`. With no `lang`, each player's in the language they played the most |
| `GET /v1/styles?lang=&id=` | the playstyles of a player, unless one of the two blocked the other: `{styles}` |
| `PUT /v1/styles` `{lang, mode, style, games, skill, luck, risk, habits}` | keeps yours, as the app worked it out |
| `GET /v1/medals?lang=` | how many have each level of each achievement: `{players, have: {<name>: [friends, everyone]}}`. With no `lang`, in any language |
| `PUT /v1/medals` `{lang, ids}` | keeps the names of yours, one for each level (`wins_1`, `wins_2`) |

Each line (or each of `players`) of `GET /v1/board` has the player's `style` too, also when the player is `{}` by a block.

### What is worked out once for everyone

`src/shared.js`. What everyone adds up to is the same for whoever asks: the first lines of a
leaderboard and what places a player on it, what its results add up to, how many finished each daily,
how many have a playstyle or an achievement, the trends. It is worked out once, kept as a row of
`snapshots` for the minutes `WINDOWS` in `wrangler.jsonc` gives it (`board` for one day, `boardDays` for
7 and 30, which are made together from one reading of the 30 days, `today`, and `slow` for the rest),
and made again by the first request that finds it older.
So what other players did shows up to that much later. Without `WINDOWS` nothing is kept.

What is one player's own is read for each request and is never late: their line and place, their
friends' lines and counts, names and icons (a name that is hidden, and a block, work at once), and
whether they finished the daily that a leaderboard is of, and that they are counted among who did. A snapshot has no names; it has the IDs of
accounts, which never leave the server, and all of them are dropped when an account is deleted.

### A live versus

Two players, the same puzzle, five minutes, at the same moment. Each game runs in an object of its own
(a Durable Object, `src/live.js`), which keeps the clock and passes on what each one does. What is said
over the WebSocket is at the top of that file. In short:

- The app connects with the protocols `lexodle` and the session's token, and `version` in the address,
  as a browser can send no headers with a WebSocket.
- It starts three seconds after both are there. Until then it waits, an hour at most. `starts` and
  `ends` are the server's times, and `now` comes with them, so a phone's own clock doesn't matter.
- An app sends each row as it is made, its colours and its guess, and how many tiles of the next one are
  filled. The other player gets the colours. The guesses go only to a player whose own result the server
  already has.
- The clock doesn't stop for anyone. An app that lost its connection opens a new one, is told where
  both are, and sends the rows that the server lacks.
- How it went is sent as for any versus, up to 5 seconds after the end. Who sent nothing by then has
  not solved it, and the rows they made are kept as their game.

- **401** `signed_out`: sign in again.
- **403** `not_finished`: you have not finished that daily.
- **409** `changed`: another device saved first. Fetch, join and try again. For friends and versus:
  `too_many`, `full`, `over`, `not_in_it` or `not_started`.
- **413** `too_big`: over 1 MB, or a game over 100,000 characters.
- **426** `update_needed`: the app is older than `MIN_VERSION` and must be updated before it can
  sync. It can still sign out and delete its account.

The two devices are joined in the app, by the rules in `app/lib/merge.dart`. The server never looks
inside the progress, and inside a game only to add up the numbers below.

It believes what the app says of a daily: it checks that the day is on somewhere (or was in the last
two days) and that the numbers are possible, not that the game was played well or honestly.

A name that has to go is taken off the leaderboards by hand, in the database:
`UPDATE players SET hidden = 1 WHERE id = '…'`. Only its player still sees it.
The column `named` of `players` is no longer read or written.

## Limits

An account keeps 10,000 games, as a device does (the oldest go first), and 10 devices. A device not
used for 180 days signs in again.

It is made for Cloudflare's free plan, which stops at its daily limits and never sends a bill. There is
no limit per player on requests, so someone set on it could use up a day's allowance. Sync would then
wait for the next day, and nothing on a device would be lost.

A live versus counts as a request for each connection, and its object sleeps between messages. The
free plan has 100,000 of those requests a day, apart from the others.

## Testing

`npm test` in this folder, with Node 22.19 or later. Nothing needs installing: the tests run the real
queries on the SQLite that comes with Node. `npx wrangler dev` runs all of it on Cloudflare's own
runtime, on your computer.

## Putting it online

It is online at `https://lexodle.aaronified.workers.dev`. A new version goes up by hand only, with
the **Server** workflow, run from `main`. It tests, applies the migrations that are new and deploys. It
needs two repository secrets, `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`, and
`GOOGLE_CLIENT_ID` in `wrangler.jsonc`, which is not secret, and in `app/lib/google_account.dart`. Without it nobody can sign in.

The app reads the server's address, and the oldest version that may sync, from `app/web/server.json` on
the site. To move the server, change that file: the apps already installed follow it.

The same file may say how long the apps keep what the server answered before they ask again, in
minutes: `"fresh": {"board": 10, "boardDays": 60, "today": 15, "friends": 15, "versus": 5, "sync": 2,
"slow": 360}` are the app's own (`Fresh` in `app/lib/server_cache.dart`), each can be from 1 to 1440, and
what is left out stays as it is. With many players, `{"board": 300, "boardDays": 300, "today": 60,
"friends": 60, "sync": 30, "slow": 1440}` asks for a leaderboard 4 to 5 times a day; versus games are not
held back by any of it. `WINDOWS` in `wrangler.jsonc` is the server's side of the same.

A migration that has been applied is never edited: a change is a new file in `migrations`.
