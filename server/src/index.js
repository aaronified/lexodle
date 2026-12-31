// Lexodle's server: accounts, and the games and progress of players who sign in.
// See ../README.md for what each address does and what is kept.

import { adults } from './adult.js';
import { googleId } from './google.js';
import { openLive } from './live.js';
import { played } from './players.js';
import { derive, stats } from './stats.js';

export { LiveVersus } from './live.js';

const DAY = 86_400_000;

export const LIMITS = {
  sessionDays: 180, // a device not used for this long signs in again
  sessions: 10, // devices per account; the one used longest ago goes first
  upload: 1_000_000, // bytes of one request
  gamesPerUpload: 100,
  gamesPerPage: 100,
  gameId: 120, // characters
  game: 100_000, // characters; room for over a thousand guesses
  games: 10_000, // per account, as on a device (historyCap)
  gamesSlack: 500, // how far past that before the oldest go
};

/** An answer that ends the request. */
class Refused extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
  }
}

export default {
  async fetch(request, env) {
    let response;
    try {
      response = await answer(request, env);
    } catch (e) {
      if (e instanceof Refused) {
        response = reply({ error: e.message }, e.status);
      } else {
        // (the kind of error only: its text can hold what a player sent)
        console.error(JSON.stringify({ error: e?.name ?? 'unknown' }));
        response = reply({ error: 'server' }, 500);
      }
    }
    return withCors(request, env, response);
  },
};

async function answer(request, env) {
  const { pathname, searchParams } = new URL(request.url);
  const { method } = request;
  if (method === 'OPTIONS') return new Response(null, { status: 204 });

  switch (`${method} ${pathname}`) {
    case 'GET /':
      return reply({ app: 'lexodle' });
    case 'POST /v1/signin':
      return signIn(request, env);
    case 'POST /v1/signout':
      return signOut(await session(request, env), env);
    case 'DELETE /v1/account':
      return deleteAccount(await session(request, env), env);
    case 'GET /v1/games':
      checkVersion(request, env);
      return getGames(await session(request, env), env, searchParams);
    case 'POST /v1/games':
      checkVersion(request, env);
      return putGames(await session(request, env), env, request);
    case 'GET /v1/progress':
      checkVersion(request, env);
      return getProgress(await session(request, env), env);
    case 'PUT /v1/progress':
      checkVersion(request, env);
      return putProgress(await session(request, env), env, request, searchParams);
  }
  // what players share with each other
  const refuse = (status, code) => {
    throw new Refused(status, code);
  };
  const asked = `${method} ${pathname}`;
  const answerTo = played[asked] ?? stats[asked] ?? adults[asked];
  if (answerTo) {
    checkVersion(request, env);
    const { account } = await session(request, env);
    const body = method === 'GET' ? Object.fromEntries(searchParams) : parse(await readText(request));
    return reply(await answerTo({ account, body, env, refuse }));
  }
  if (`${method} ${pathname}` === 'GET /v1/versus/live') {
    const [, token] = (request.headers.get('sec-websocket-protocol') ?? '').split(/,\s*/);
    const headers = new Headers({
      authorization: `Bearer ${token}`,
      'lexodle-version': searchParams.get('version') ?? '',
    });
    checkVersion({ headers }, env);
    const { account } = await session({ headers }, env);
    return openLive({ account, id: searchParams.get('id') ?? '', request, env, refuse });
  }
  throw new Refused(404, 'not_found');
}

// ---- who is asking

async function signIn(request, env) {
  if (!env.GOOGLE_CLIENT_ID) throw new Refused(503, 'signin_not_set_up');
  const { idToken } = parse(await readText(request));
  const google = await googleId(idToken, env.GOOGLE_CLIENT_ID);
  if (!google) throw new Refused(401, 'bad_google_token');

  const now = Date.now();
  const token = base64url(crypto.getRandomValues(new Uint8Array(32)));
  const hash = await sha256(token);
  // (a second device may be making the same account right now)
  const [made] = await env.DB.batch([
    env.DB.prepare(
      'INSERT INTO accounts (id, google, created) VALUES (?, ?, ?) ON CONFLICT (google) DO NOTHING RETURNING id',
    ).bind(crypto.randomUUID(), google, now),
    env.DB.prepare(
      'INSERT INTO sessions (hash, account, created, used) SELECT ?, id, ?, ? FROM accounts WHERE google = ?',
    ).bind(hash, now, now, google),
    env.DB.prepare(
      `DELETE FROM sessions WHERE account = (SELECT id FROM accounts WHERE google = ?)
         AND hash NOT IN (
           SELECT hash FROM sessions
           WHERE account = (SELECT id FROM accounts WHERE google = ?) AND used > ?
           ORDER BY used DESC, hash = ? DESC LIMIT ?)`,
    ).bind(google, google, now - LIMITS.sessionDays * DAY, hash, LIMITS.sessions),
  ]);
  return reply({ token, created: made.results.length > 0 });
}

/** The signed-in device that asks, as `{ hash, account }`. */
async function session(request, env) {
  const [, token] = /^Bearer ([\w-]{43})$/.exec(request.headers.get('authorization') ?? '') ?? [];
  if (!token) throw new Refused(401, 'signed_out');
  const hash = await sha256(token);
  const row = await env.DB.prepare('SELECT account, used FROM sessions WHERE hash = ?')
    .bind(hash)
    .first();
  const now = Date.now();
  if (!row || row.used <= now - LIMITS.sessionDays * DAY) throw new Refused(401, 'signed_out');
  // once a day is enough to know that it is in use
  if (row.used < now - DAY) {
    await env.DB.prepare('UPDATE sessions SET used = ? WHERE hash = ?').bind(now, hash).run();
  }
  return { hash, account: row.account };
}

async function signOut({ hash }, env) {
  await env.DB.prepare('DELETE FROM sessions WHERE hash = ?').bind(hash).run();
  return reply({});
}

/** Erases the account and, with it, everything kept for it. */
async function deleteAccount({ account }, env) {
  await env.DB.prepare('DELETE FROM accounts WHERE id = ?').bind(account).run();
  return reply({});
}

/** Turns away an app too old to sync, which then says that it must be updated. */
function checkVersion(request, env) {
  const parts = (v) => (/^\d+(\.\d+)*/.exec(v ?? '')?.[0] ?? '0').split('.').map(Number);
  const has = parts(request.headers.get('lexodle-version'));
  const needs = parts(env.MIN_VERSION);
  for (let i = 0; i < Math.max(has.length, needs.length); i++) {
    const d = (has[i] ?? 0) - (needs[i] ?? 0);
    if (d > 0) return;
    if (d < 0) throw new Refused(426, 'update_needed');
  }
}

// ---- games

/** The games written after number `after`, in the order they were written. */
async function getGames({ account }, env, params) {
  const after = wholeNumber(params.get('after') ?? '0');
  const { results } = await env.DB.prepare(
    'SELECT id, seq, body FROM games WHERE account = ? AND seq > ? ORDER BY seq LIMIT ?',
  )
    .bind(account, after, LIMITS.gamesPerPage + 1)
    .all();
  const page = results.slice(0, LIMITS.gamesPerPage);
  const games = page.map((g) => `{"id":${JSON.stringify(g.id)},"body":${g.body}}`);
  // (the bodies are JSON already: put together as text, they are not parsed)
  return replyText(
    `{"games":[${games}],"next":${page.at(-1)?.seq ?? after},"more":${results.length > page.length}}`,
  );
}

/**
 * Keeps each game once: one that is new, or changed since (it lost its score),
 * gets the next number, and one already kept as it is changes nothing, so an
 * upload can safely be sent again.
 */
async function putGames({ account }, env, request) {
  const { games } = parse(await readText(request));
  if (!Array.isArray(games) || games.length < 1 || games.length > LIMITS.gamesPerUpload) {
    throw new Refused(400, 'bad_games');
  }
  const ids = new Set();
  for (const g of games) {
    const good =
      typeof g?.id === 'string' &&
      g.id.length <= LIMITS.gameId &&
      /^\d{13}\|/.test(g.id) &&
      g.body !== null &&
      typeof g.body === 'object';
    if (!good || ids.has(g.id)) throw new Refused(400, 'bad_games');
    ids.add(g.id);
  }
  // (one text for all of them: a query takes at most 100 values)
  const list = JSON.stringify(games.map(({ id, body }) => ({ id, body })));
  if (games.some(({ body }) => JSON.stringify(body).length > LIMITS.game)) {
    throw new Refused(413, 'too_big');
  }
  const [, , { results }] = await env.DB.batch([
    env.DB.prepare(
      `UPDATE accounts SET seq = seq + ?, games = games + (
         SELECT count(*) FROM json_each(?) j WHERE NOT EXISTS (
           SELECT 1 FROM games g WHERE g.account = accounts.id AND g.id = j.value ->> 'id'))
       WHERE id = ?`,
    ).bind(games.length, list, account),
    env.DB.prepare(
      `INSERT INTO games (account, id, seq, body)
       SELECT a.id, j.value ->> 'id', a.seq - ? + j.key, j.value ->> 'body'
       FROM accounts a, json_each(?) j WHERE a.id = ?
       ON CONFLICT (account, id) DO UPDATE SET body = excluded.body, seq = excluded.seq
         WHERE body <> excluded.body`,
    ).bind(games.length - 1, list, account),
    env.DB.prepare('SELECT games FROM accounts WHERE id = ?').bind(account),
    ...derive(account, [...ids], env),
  ]);
  const kept = results[0]?.games ?? 0;
  if (kept > LIMITS.games + LIMITS.gamesSlack) await trim(account, kept - LIMITS.games, env);
  return reply({});
}

/** Drops the oldest games of an account, as a device does. */
async function trim(account, many, env) {
  await env.DB.batch([
    env.DB.prepare(
      `DELETE FROM games WHERE account = ? AND id IN (
         SELECT id FROM games WHERE account = ? ORDER BY id LIMIT ?)`,
    ).bind(account, account, many),
    env.DB.prepare('UPDATE accounts SET games = games - ? WHERE id = ?').bind(many, account),
  ]);
}

// ---- everything else that is synced

/** The progress and its revision; revision 0 and null before the first. */
async function getProgress({ account }, env) {
  const row = await env.DB.prepare('SELECT rev, body FROM progress WHERE account = ?')
    .bind(account)
    .first();
  return replyText(`{"rev":${row?.rev ?? 0},"progress":${row?.body ?? null}}`);
}

/**
 * Replaces the progress, when the device had seen the latest. Otherwise
 * another device was first: this one gets 409, fetches, joins and tries again,
 * so no device can wipe out what another saved.
 */
async function putProgress({ account }, env, request, params) {
  const rev = wholeNumber(params.get('rev'));
  const body = await readText(request);
  // (whether it is JSON is checked by the database, which costs no time here)
  if (!/^\s*\{/.test(body)) throw new Refused(400, 'bad_json');
  const query =
    rev === 0
      ? env.DB.prepare(
          'INSERT INTO progress (account, rev, body) VALUES (?, 1, ?) ON CONFLICT (account) DO NOTHING RETURNING rev',
        ).bind(account, body)
      : env.DB.prepare(
          'UPDATE progress SET body = ?, rev = rev + 1 WHERE account = ? AND rev = ? RETURNING rev',
        ).bind(body, account, rev);
  let saved;
  try {
    saved = await query.first();
  } catch (e) {
    if (/CHECK constraint/i.test(e?.message)) throw new Refused(400, 'bad_json');
    throw e;
  }
  if (!saved) throw new Refused(409, 'changed');
  return reply({ rev: saved.rev });
}

// ---- small things

/** The body as text, never holding more of it than the limit. */
async function readText(request) {
  const tooBig = () => new Refused(413, 'too_big');
  if (Number(request.headers.get('content-length')) > LIMITS.upload) throw tooBig();
  const decoder = new TextDecoder();
  let text = '';
  let size = 0;
  for await (const chunk of request.body ?? []) {
    size += chunk.byteLength;
    if (size > LIMITS.upload) throw tooBig();
    text += decoder.decode(chunk, { stream: true });
  }
  return text + decoder.decode();
}

/** The JSON object in `text`. */
function parse(text) {
  try {
    const value = JSON.parse(text);
    if (value && typeof value === 'object') return value;
  } catch {
    // (refused below)
  }
  throw new Refused(400, 'bad_json');
}

function wholeNumber(text) {
  if (!/^\d{1,15}$/.test(text ?? '')) throw new Refused(400, 'bad_number');
  return Number(text);
}

const base64url = (b) =>
  btoa(String.fromCharCode(...b)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');

async function sha256(text) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return base64url(new Uint8Array(digest));
}

const reply = (value, status = 200) => replyText(JSON.stringify(value), status);

const replyText = (text, status = 200) =>
  new Response(text, {
    status,
    headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
  });

/** Lets Lexodle's own web page read the answer, and no other site's. */
function withCors(request, env, response) {
  if (response.webSocket) return response; // (it has no origin rules, and its headers are fixed)
  response.headers.append('vary', 'origin');
  if (request.headers.get('origin') === env.WEB_ORIGIN) {
    response.headers.set('access-control-allow-origin', env.WEB_ORIGIN);
    if (request.method === 'OPTIONS') {
      response.headers.set('access-control-allow-methods', 'GET, POST, PUT, DELETE');
      response.headers.set(
        'access-control-allow-headers',
        'authorization, content-type, lexodle-version',
      );
      response.headers.set('access-control-max-age', '86400');
    }
  }
  return response;
}
