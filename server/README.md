# Lexodle's server

Accounts, and the games and progress of players who sign in with Google, so that they can play on
any device. The app works without it, and players who don't sign in never call it. It is one
Cloudflare Worker with one D1 database, and has no dependencies.

## What it keeps

| Table | What is in it |
| --- | --- |
| `accounts` | a random ID, and Google's permanent ID for the player. No email, name or photo |
| `sessions` | the devices signed in: the hash of each one's token, and the day it was last used |
| `games` | each finished game with its guesses, under its ID (`gameKey` in `app/lib/merge.dart`) |
| `progress` | dailies, achievements, lex and learning, as one JSON text that the app joins |

Settings, saved words and their notes never reach it. The log holds the kind of an error and nothing
else: no addresses of players, words or guesses.

## What it answers

`Authorization: Bearer <token>` goes with everything but the first two, and `lexodle-version` with
games and progress. Answers are JSON; a refusal is `{"error": "<code>"}`.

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

- **401** `signed_out`: sign in again.
- **409** `changed`: another device saved first. Fetch, join and try again.
- **413** `too_big`: over 1 MB, or a game over 100,000 characters.
- **426** `update_needed`: the app is older than `MIN_VERSION` and must be updated before it can
  sync. It can still sign out and delete its account.

The two devices are joined in the app, by the rules in `app/lib/merge.dart`. The server never looks
inside a game or the progress.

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

It is online at `https://lexodle.aaronified.workers.dev`. A new version goes up by hand only, with
the **Server** workflow, run from `main`. It tests, applies the migrations that are new and deploys. It
needs two repository secrets, `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`, and
`GOOGLE_CLIENT_ID` in `wrangler.jsonc`, which is not secret, and in `app/lib/google_account.dart`. Without it nobody can sign in.

The app reads the server's address, and the oldest version that may sync, from `app/web/server.json` on
the site. To move the server, change that file: the apps already installed follow it.

A migration that has been applied is never edited: a change is a new file in `migrations`.
