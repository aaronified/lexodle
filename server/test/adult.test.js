import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { beforeEach, describe, mock, test } from 'node:test';

import worker from '../src/index.js';
import { database } from './d1.js';

// what Google answers to who is asking, and the calls it got
let google;
let asked;
mock.method(globalThis, 'fetch', async (url, { headers }) => {
  asked.push([String(url), headers.authorization]);
  if (google instanceof Error) throw google;
  const { status = 200, ...body } = google;
  return Response.json(body, { status });
});

let env;
beforeEach(() => {
  env = { DB: database(), GOOGLE_CLIENT_ID: 'x', WEB_ORIGIN: 'https://x.test', MIN_VERSION: '0' };
  asked = [];
});
const run = (sql, ...values) => env.DB.raw.prepare(sql).run(...values);

/** A signed-in player, whose Google ID is `g-<name>`. */
async function someone(name, adult = false) {
  const token = name.padEnd(43, '_');
  const hash = createHash('sha256').update(token).digest('base64url');
  run('INSERT INTO accounts (id, google, created) VALUES (?, ?, 0)', name, `g-${name}`);
  run('INSERT INTO sessions VALUES (?, ?, 0, ?)', hash, name, Date.now());
  const call = async (method, path, value) => {
    const query = method === 'GET' && value ? `?${new URLSearchParams(value)}` : '';
    const res = await worker.fetch(
      new Request(`https://server.test/v1/${path}${query}`, {
        method,
        headers: { authorization: `Bearer ${token}` },
        body: method === 'GET' ? undefined : JSON.stringify(value ?? {}),
      }),
      env,
    );
    return { status: res.status, ...(await res.json()) };
  };
  const p = {
    get: (path, query) => call('GET', path, query),
    post: (path, body) => call('POST', path, body),
    put: (path, body) => call('PUT', path, body),
    delete: (path, body) => call('DELETE', path, body),
  };
  if (adult) {
    google = ages(name, 'TWENTY_ONE_OR_OLDER');
    assert.equal((await p.post('adult', { accessToken: 't' })).adult, true);
  }
  return { ...p, id: (await p.get('player')).id };
}

const ages = (name, ...ranges) => ({
  resourceName: `people/g-${name}`,
  ageRanges: ranges.map((ageRange) => ({ ageRange })),
});

describe('the age check', () => {
  test('takes a clear yes of Google, and nothing else', async () => {
    const ana = await someone('ana');
    assert.deepEqual(await ana.get('adult'), { status: 200, adult: false });
    for (const [answer, adult] of [
      [ages('ana', 'LESS_THAN_EIGHTEEN'), false],
      [ages('ana', 'EIGHTEEN_TO_TWENTY'), true],
      [ages('ana', 'AGE_RANGE_UNSPECIFIED'), false],
      [ages('ana', 'TWENTY_ONE_OR_OLDER'), true],
      [ages('ana'), false],
      [ages('ana', 'TWENTY_ONE_OR_OLDER', 'LESS_THAN_EIGHTEEN'), false],
      [{ resourceName: 'people/g-ana' }, false],
    ]) {
      google = answer;
      assert.deepEqual(await ana.post('adult', { accessToken: 'secret' }), { status: 200, adult });
      assert.deepEqual(await ana.get('adult'), { status: 200, adult });
    }
    assert.match(asked[0][0], /^https:\/\/people\.googleapis\.com\/v1\/people\/me\?/);
    assert.equal(asked[0][1], 'Bearer secret');
  });

  test('is of the account signed in, not of another one on the device', async () => {
    const ana = await someone('ana');
    google = ages('bo', 'TWENTY_ONE_OR_OLDER');
    assert.deepEqual(await ana.post('adult', { accessToken: 't' }), {
      status: 403,
      error: 'other_account',
    });
    google = {
      ...ages('x', 'TWENTY_ONE_OR_OLDER'),
      metadata: { sources: [{ type: 'PROFILE', id: 'g-ana' }] },
    };
    assert.equal((await ana.post('adult', { accessToken: 't' })).adult, true);
  });

  test('says what went wrong, and opens nothing', async () => {
    const ana = await someone('ana');
    const off = { status: 403, error: { details: [{ reason: 'SERVICE_DISABLED' }] } };
    const scope = { status: 403, error: { details: [{ reason: 'ACCESS_TOKEN_SCOPE_INSUFFICIENT' }] } };
    for (const [answer, status, error] of [
      [{ status: 401 }, 403, 'age_not_shared'],
      [scope, 403, 'age_not_shared'],
      [off, 503, 'age_not_set_up'],
      [{ status: 500 }, 502, 'google'],
      [new TypeError('no network'), 502, 'google'],
    ]) {
      google = answer;
      assert.deepEqual(await ana.post('adult', { accessToken: 't' }), { status, error });
    }
    for (const accessToken of [undefined, '', 7, 'a b', 'a\nb', 'x'.repeat(5000)]) {
      assert.equal((await ana.post('adult', { accessToken })).error, 'bad_google_token');
    }
    assert.equal((await ana.get('adult')).adult, false);
  });

  test('keeps yes or no, and no age or token', async () => {
    await someone('ana', true);
    const kept = JSON.stringify(env.DB.raw.prepare('SELECT * FROM accounts').all());
    assert.match(kept, /"adult":1/);
    assert.ok(!/TWENTY|EIGHTEEN|token/.test(kept));
  });
});

describe('a versus with the words for adults', () => {
  const dark = { lang: 'en', mode: 'afterDark', puzzle: '{}' };
  const went = { score: 3, skill: 80, luck: 0, risk: 10, game: { g: [] } };

  test('is for those who switched them on, all of them', async () => {
    const [ana, bo, cy] = [await someone('ana', true), await someone('bo', true), await someone('cy')];
    assert.equal((await ana.post('versus', { ...dark, with: [cy.id] })).error, 'adults_only');
    assert.equal((await ana.post('versus', { ...dark, with: [bo.id, cy.id] })).error, 'adults_only');
    assert.equal((await cy.post('versus', dark)).error, 'adults_only');
    const made = await ana.post('versus', { ...dark, with: [bo.id] });
    assert.equal(made.status, 200);
    assert.equal(made.adult, true);
    assert.equal((await bo.get('versus')).versus.length, 1);
  });

  test('is closed to others by its link too', async () => {
    const [ana, cy] = [await someone('ana', true), await someone('cy')];
    const { id } = await ana.post('versus', dark);
    for (const answer of [
      await cy.get('versus', { id }),
      await cy.post('versus/join', { id }),
      await cy.post('versus/result', { id, ...went }),
    ]) {
      assert.deepEqual(answer, { status: 403, error: 'adults_only' });
    }
    assert.equal((await ana.get('versus', { id })).players.length, 1);
    const bo = await someone('bo', true);
    assert.equal((await bo.post('versus/join', { id })).players.length, 2);
  });

  test('may be of another mode, which then says so', async () => {
    const [ana, cy] = [await someone('ana', true), await someone('cy')];
    const custom = { ...dark, mode: 'custom', with: [cy.id] };
    assert.equal((await ana.post('versus', { ...custom, adult: true })).error, 'adults_only');
    assert.equal((await ana.post('versus', { ...custom, adult: 1 })).error, 'bad_versus');
    assert.equal((await ana.post('versus', { ...dark, adult: false })).error, 'bad_versus');
    const plain = await ana.post('versus', custom);
    assert.equal(plain.adult, undefined);
    assert.equal((await cy.get('versus')).versus.length, 1);
  });

  test('goes from who switches them off, and stays for the others', async () => {
    const [ana, bo] = [await someone('ana', true), await someone('bo', true)];
    const played = await ana.post('versus', { ...dark, with: [bo.id] });
    await bo.post('versus/result', { id: played.id, ...went });
    const open = await ana.post('versus', { ...dark, with: [bo.id] });
    assert.deepEqual(await bo.delete('adult'), { status: 200, adult: false });
    assert.equal((await bo.get('versus')).versus.length, 0);
    assert.equal((await ana.get('versus', { id: played.id })).players.length, 2);
    assert.equal((await ana.get('versus', { id: open.id })).players.length, 1);
  });
});

test('a game with the words for adults is in no number that others see', async () => {
  const ana = await someone('ana', true);
  const day = new Date().toISOString().slice(0, 10);
  const daily = { lang: 'en', mode: 'afterDark', day };
  const result = { ...daily, score: 3, skill: 1, luck: 0, risk: 1, hinted: false, game: {} };
  assert.equal((await ana.post('results', result)).error, 'bad_daily');
  assert.equal((await ana.get('board', { ...daily, days: '1' })).error, 'bad_daily');
  assert.equal((await ana.put('styles', { ...daily, games: 1, habits: {} })).error, 'bad_style');
  const body = { lang: 'en', mode: 'afterDark', won: 1, daily: day, guesses: [['aaaaa', 1, 1, 1, 1]] };
  assert.equal((await ana.post('games', { games: [{ id: `${Date.now()}|x`, body }] })).status, 200);
  for (const table of ['plays', 'dailies']) {
    assert.equal(env.DB.raw.prepare(`SELECT count(*) n FROM ${table}`).get().n, 0);
  }
});
