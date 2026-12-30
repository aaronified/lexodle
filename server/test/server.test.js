import assert from 'node:assert/strict';
import { beforeEach, describe, mock, test } from 'node:test';

import worker, { LIMITS } from '../src/index.js';
import { database } from './d1.js';

const CLIENT = 'lexodle.apps.googleusercontent.com';
const SITE = 'https://aaronified.github.io';
const RSA = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };

const makeKeys = () =>
  crypto.subtle.generateKey(
    { ...RSA, modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]) },
    true,
    ['sign', 'verify'],
  );
const google = await makeKeys();
const stranger = await makeKeys();
const publicKey = { ...(await crypto.subtle.exportKey('jwk', google.publicKey)), kid: 'k1' };

// Google's key address, the only place the server calls
let keyFetches = 0;
mock.method(globalThis, 'fetch', async (url) => {
  assert.equal(url, 'https://www.googleapis.com/oauth2/v3/certs');
  keyFetches++;
  return Response.json({ keys: [publicKey] }, { headers: { 'cache-control': 'max-age=3600' } });
});

const part = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');

async function idToken(claims = {}, { head = {}, key = google.privateKey } = {}) {
  const text = `${part({ alg: 'RS256', kid: 'k1', ...head })}.${part({
    iss: 'https://accounts.google.com',
    aud: CLIENT,
    sub: 'player-1',
    email: 'someone@example.com',
    name: 'Zoë',
    exp: Date.now() / 1000 + 3600,
    ...claims,
  })}`;
  const signature = await crypto.subtle.sign(RSA, key, new TextEncoder().encode(text));
  return `${text}.${Buffer.from(signature).toString('base64url')}`;
}

let env;
beforeEach(() => {
  env = { DB: database(), GOOGLE_CLIENT_ID: CLIENT, WEB_ORIGIN: SITE, MIN_VERSION: '0.0.0' };
});

async function call(method, path, { token, body, headers = {} } = {}) {
  const res = await worker.fetch(
    new Request(`https://server.test${path}`, {
      method,
      headers: { ...(token && { authorization: `Bearer ${token}` }), ...headers },
      body: body === undefined || typeof body === 'string' ? body : JSON.stringify(body),
    }),
    env,
  );
  const text = await res.text();
  return { status: res.status, headers: res.headers, json: text ? JSON.parse(text) : null };
}

async function signIn(sub = 'player-1') {
  const { status, json } = await call('POST', '/v1/signin', {
    body: { idToken: await idToken({ sub }) },
  });
  assert.equal(status, 200);
  return json.token;
}

const game = (at, extra = {}) => ({
  id: `${1_800_000_000_000 + at}|en|classic|slate`,
  body: { row: [at, 'en', 'classic'], guesses: [['crane', 61.5]], ...extra },
});
const count = (table) => env.DB.raw.prepare(`SELECT count(*) n FROM ${table}`).get().n;

describe('sign-in', () => {
  test('makes an account once, and a session for each device', async () => {
    const first = await call('POST', '/v1/signin', { body: { idToken: await idToken() } });
    const second = await call('POST', '/v1/signin', { body: { idToken: await idToken() } });
    assert.equal(first.json.created, true);
    assert.equal(second.json.created, false);
    assert.notEqual(first.json.token, second.json.token);
    assert.equal(count('accounts'), 1);
    assert.equal(count('sessions'), 2);
  });

  test('keeps no email, name or usable token', async () => {
    const token = await signIn();
    const kept = JSON.stringify([
      env.DB.raw.prepare('SELECT * FROM accounts').all(),
      env.DB.raw.prepare('SELECT * FROM sessions').all(),
    ]);
    for (const secret of ['someone@example.com', 'Zoë', token]) {
      assert.ok(!kept.includes(secret));
    }
  });

  test('refuses a token that is not a good one for Lexodle', async () => {
    const good = await idToken();
    const [head, , signature] = good.split('.');
    const bad = {
      'signed by someone else': await idToken({}, { key: stranger.privateKey }),
      'for another app': await idToken({ aud: 'other' }),
      'from another issuer': await idToken({ iss: 'https://evil.example' }),
      'run out': await idToken({ exp: Date.now() / 1000 - 120 }),
      'with no end': await idToken({ exp: undefined }),
      'with no player': await idToken({ sub: undefined }),
      'with an unknown key': await idToken({}, { head: { kid: 'k2' } }),
      'with no signature': await idToken({}, { head: { alg: 'none' } }),
      'with changed claims': `${head}.${part({
        iss: 'https://accounts.google.com',
        aud: CLIENT,
        sub: 'player-2',
        exp: Date.now() / 1000 + 3600,
      })}.${signature}`,
      'not a token': 'hello',
      'broken': 'a.b.c',
      'missing': undefined,
      'too long': 'x'.repeat(5000),
    };
    for (const [what, token] of Object.entries(bad)) {
      const { status } = await call('POST', '/v1/signin', { body: { idToken: token } });
      assert.equal(status, 401, what);
    }
    assert.equal(count('accounts'), 0);
  });

  test("keeps Google's keys, also when asked for one that does not exist", async () => {
    await signIn();
    const before = keyFetches;
    for (let i = 0; i < 3; i++) {
      const body = { idToken: await idToken({}, { head: { kid: `made-up-${i}` } }) };
      await call('POST', '/v1/signin', { body });
    }
    await signIn();
    assert.equal(keyFetches, before);
  });

  test('is closed until it is set up', async () => {
    env.GOOGLE_CLIENT_ID = '';
    const { status } = await call('POST', '/v1/signin', { body: { idToken: await idToken() } });
    assert.equal(status, 503);
  });

  test('ends with sign-out, on that device only', async () => {
    const a = await signIn();
    const b = await signIn();
    assert.equal((await call('POST', '/v1/signout', { token: a })).status, 200);
    assert.equal((await call('GET', '/v1/games', { token: a })).status, 401);
    assert.equal((await call('GET', '/v1/games', { token: b })).status, 200);
  });

  test('runs out for a device not used, and not for one in use', async () => {
    const token = await signIn();
    const day = 86_400_000;
    const age = (days) =>
      env.DB.raw.prepare('UPDATE sessions SET used = ?').run(Date.now() - days * day);
    age(LIMITS.sessionDays - 1);
    assert.equal((await call('GET', '/v1/games', { token })).status, 200);
    const { used } = env.DB.raw.prepare('SELECT used FROM sessions').get();
    assert.ok(used > Date.now() - day);
    age(LIMITS.sessionDays + 1);
    assert.equal((await call('GET', '/v1/games', { token })).status, 401);
  });

  test('keeps the newest devices of an account, and those of others', async () => {
    const other = await signIn('player-2');
    const tokens = [];
    for (let i = 0; i <= LIMITS.sessions; i++) {
      env.DB.raw.prepare('UPDATE sessions SET used = used - 1000').run();
      tokens.push(await signIn());
    }
    assert.equal((await call('GET', '/v1/games', { token: tokens[0] })).status, 401);
    assert.equal((await call('GET', '/v1/games', { token: tokens[1] })).status, 200);
    assert.equal((await call('GET', '/v1/games', { token: tokens.at(-1) })).status, 200);
    assert.equal((await call('GET', '/v1/games', { token: other })).status, 200);
  });
});

describe('games', () => {
  const send = (token, games) => call('POST', '/v1/games', { token, body: { games } });
  const get = async (token, after = 0) =>
    (await call('GET', `/v1/games?after=${after}`, { token })).json;

  test('reach the other device, as they were sent', async () => {
    const a = await signIn();
    const b = await signIn();
    assert.equal((await send(a, [game(1), game(2)])).status, 200);
    const got = await get(b);
    assert.deepEqual(got.games, [game(1), game(2)]);
    assert.equal(got.more, false);
    assert.deepEqual((await get(b, got.next)).games, []);
  });

  test('sent again change nothing', async () => {
    const token = await signIn();
    await send(token, [game(1), game(2)]);
    const { next } = await get(token);
    assert.equal((await send(token, [game(2), game(1), game(3)])).status, 200);
    assert.deepEqual((await get(token, next)).games, [game(3)]);
    assert.equal(count('games'), 3);
    assert.equal(env.DB.raw.prepare('SELECT games FROM accounts').get().games, 3);
  });

  test('that changed reach a device that had them', async () => {
    const token = await signIn();
    await send(token, [game(1), game(2)]);
    const { next } = await get(token);
    await send(token, [game(1, { unscored: true })]);
    assert.deepEqual((await get(token, next)).games, [game(1, { unscored: true })]);
    assert.equal(count('games'), 2);
  });

  test('come in pages, each game once', async () => {
    const token = await signIn();
    for (let i = 0; i < 250; i += 50) {
      await send(token, Array.from({ length: 50 }, (_, j) => game(i + j)));
    }
    const seen = [];
    let page = { next: 0, more: true };
    while (page.more) {
      page = await get(token, page.next);
      assert.ok(page.games.length <= LIMITS.gamesPerPage);
      seen.push(...page.games.map((g) => g.id));
    }
    assert.equal(seen.length, 250);
    assert.equal(new Set(seen).size, 250);
  });

  test("are never another player's", async () => {
    const one = await signIn('player-1');
    const two = await signIn('player-2');
    await send(one, [game(1)]);
    await send(two, [game(1, { mine: true })]);
    assert.deepEqual((await get(one)).games, [game(1)]);
    assert.deepEqual((await get(two)).games, [game(1, { mine: true })]);
  });

  test('past the limit: the oldest go', async () => {
    const token = await signIn();
    const { games, gamesSlack } = LIMITS;
    LIMITS.games = 5;
    LIMITS.gamesSlack = 2;
    try {
      await send(token, [game(7), game(1), game(6), game(2), game(5), game(3), game(4)]);
      assert.equal(count('games'), 7);
      await send(token, [game(8)]);
      const left = (await get(token)).games.map((g) => g.body.row[0]).sort();
      assert.deepEqual(left, [4, 5, 6, 7, 8]);
      assert.equal(env.DB.raw.prepare('SELECT games FROM accounts').get().games, 5);
    } finally {
      Object.assign(LIMITS, { games, gamesSlack });
    }
  });

  test('that are not games are refused, and none of the upload is kept', async () => {
    const token = await signIn();
    const bad = [
      [],
      'x',
      [game(1), game(1)],
      [game(1), { id: 'x', body: {} }],
      [game(1), { id: game(2).id }],
      [game(1), { id: game(2).id, body: null }],
      [game(1), null],
      [{ id: game(1).id + 'x'.repeat(200), body: {} }],
      Array.from({ length: LIMITS.gamesPerUpload + 1 }, (_, i) => game(i)),
    ];
    for (const games of bad) assert.equal((await send(token, games)).status, 400);
    assert.equal((await call('POST', '/v1/games', { token, body: '{' })).status, 400);
    assert.equal((await call('GET', '/v1/games?after=-1', { token })).status, 400);
    assert.equal(count('games'), 0);
  });

  test('too big a game is refused, with the rest of its upload', async () => {
    const token = await signIn();
    const games = [game(1), game(2, { x: 'x'.repeat(LIMITS.game) })];
    assert.equal((await call('POST', '/v1/games', { token, body: { games } })).status, 413);
    assert.equal(count('games'), 0);
  });

  test('too big an upload is refused, with or without saying its size', async () => {
    const token = await signIn();
    const body = JSON.stringify({ games: [game(1, { x: 'x'.repeat(LIMITS.upload) })] });
    assert.equal((await call('POST', '/v1/games', { token, body })).status, 413);
    const res = await worker.fetch(
      new Request('https://server.test/v1/games', {
        method: 'POST',
        headers: { authorization: `Bearer ${token}`, 'content-length': '10' },
        body: new Blob([body]).stream(),
        duplex: 'half',
      }),
      env,
    );
    assert.equal(res.status, 413);
  });
});

describe('progress', () => {
  const put = (token, rev, body) => call('PUT', `/v1/progress?rev=${rev}`, { token, body });
  const get = async (token) => (await call('GET', '/v1/progress', { token })).json;

  test('is kept with a revision', async () => {
    const token = await signIn();
    assert.deepEqual(await get(token), { rev: 0, progress: null });
    assert.deepEqual((await put(token, 0, { lex: 4 })).json, { rev: 1 });
    assert.deepEqual((await put(token, 1, { lex: 9, word: 'слово' })).json, { rev: 2 });
    assert.deepEqual(await get(token), { rev: 2, progress: { lex: 9, word: 'слово' } });
  });

  test("a device that is behind cannot wipe out another's", async () => {
    const a = await signIn();
    const b = await signIn();
    await put(a, 0, { from: 'a' });
    assert.equal((await put(b, 0, { from: 'b' })).status, 409);
    assert.equal((await put(b, 5, { from: 'b' })).status, 409);
    assert.deepEqual(await get(b), { rev: 1, progress: { from: 'a' } });
    assert.equal((await put(b, 1, { from: 'both' })).status, 200);
  });

  test('that is not a JSON object is refused', async () => {
    const token = await signIn();
    for (const body of ['', '[1]', '"x"', '{"a":', '{}{}']) {
      assert.equal((await put(token, 0, body)).status, 400, body);
    }
    assert.equal((await call('PUT', '/v1/progress', { token, body: {} })).status, 400);
    assert.deepEqual(await get(token), { rev: 0, progress: null });
  });
});

test('deleting the account erases all of it, on every device', async () => {
  const a = await signIn();
  const b = await signIn();
  const other = await signIn('player-2');
  await call('POST', '/v1/games', { token: a, body: { games: [game(1)] } });
  await call('PUT', '/v1/progress?rev=0', { token: a, body: { lex: 1 } });
  await call('POST', '/v1/games', { token: other, body: { games: [game(2)] } });
  assert.equal((await call('DELETE', '/v1/account', { token: b })).status, 200);
  assert.equal((await call('GET', '/v1/games', { token: a })).status, 401);
  for (const [table, left] of [['accounts', 1], ['sessions', 1], ['games', 1], ['progress', 0]]) {
    assert.equal(count(table), left, table);
  }
  // signing in again starts empty
  const again = await signIn();
  assert.deepEqual((await call('GET', '/v1/games', { token: again })).json.games, []);
});

test('an app too old to sync is told to update, and can still leave', async () => {
  const token = await signIn();
  env.MIN_VERSION = '0.20.3';
  const status = async (version, method = 'GET', path = '/v1/games') =>
    (
      await call(method, path, {
        token,
        headers: version ? { 'lexodle-version': version } : {},
      })
    ).status;
  assert.equal(await status('0.20.3'), 200);
  assert.equal(await status('0.21.0'), 200);
  assert.equal(await status('1.0.0'), 200);
  assert.equal(await status('0.20.2'), 426);
  assert.equal(await status('0.9.9'), 426);
  assert.equal(await status(undefined), 426);
  assert.equal(await status('0.1.0', 'DELETE', '/v1/account'), 200);
});

test('nothing is given without a session', async () => {
  for (const [method, path] of [
    ['GET', '/v1/games'],
    ['POST', '/v1/games'],
    ['GET', '/v1/progress'],
    ['PUT', '/v1/progress?rev=0'],
    ['POST', '/v1/signout'],
    ['DELETE', '/v1/account'],
  ]) {
    assert.equal((await call(method, path)).status, 401, path);
    assert.equal((await call(method, path, { token: 'x'.repeat(43) })).status, 401, path);
  }
  assert.equal((await call('GET', '/v1/nothing')).status, 404);
  assert.equal((await call('GET', '/')).status, 200);
});

test("only Lexodle's own page may read the answers", async () => {
  const from = async (origin, method = 'GET') =>
    (await call(method, '/', { headers: { origin } })).headers;
  assert.equal((await from(SITE)).get('access-control-allow-origin'), SITE);
  assert.equal((await from('https://evil.example')).get('access-control-allow-origin'), null);
  const preflight = await from(SITE, 'OPTIONS');
  assert.match(preflight.get('access-control-allow-headers'), /authorization/);
  assert.match(preflight.get('access-control-allow-methods'), /DELETE/);
  // an error can be read too, or the app could not tell why
  const refused = await call('GET', '/v1/games', { headers: { origin: SITE } });
  assert.equal(refused.headers.get('access-control-allow-origin'), SITE);
});

test('a fault inside is logged by its kind only', async () => {
  const logged = [];
  const error = mock.method(console, 'error', (line) => logged.push(line));
  const token = await signIn();
  env.DB.prepare = () => {
    throw new TypeError('crane slate');
  };
  assert.equal((await call('GET', '/v1/games', { token })).status, 500);
  error.mock.restore();
  assert.deepEqual(logged, ['{"error":"TypeError"}']);
});
