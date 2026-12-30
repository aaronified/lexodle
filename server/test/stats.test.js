import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { beforeEach, describe, test } from 'node:test';

import worker from '../src/index.js';
import { database } from './d1.js';

const DAY = 86_400_000;
const INDIA = 5.5 * 3_600_000;
const shift = (day, days) => new Date(Date.parse(day) + days * DAY).toISOString().slice(0, 10);
const today = new Date(Date.now() + INDIA).toISOString().slice(0, 10);
const noon = (day) => Date.parse(day) - INDIA + DAY / 2;

let env;
beforeEach(() => {
  env = { DB: database(), GOOGLE_CLIENT_ID: 'x', WEB_ORIGIN: 'https://x.test', MIN_VERSION: '0' };
});
const run = (sql, ...values) => env.DB.raw.prepare(sql).run(...values);
const rows = (sql, ...values) => env.DB.raw.prepare(sql).all(...values).map((r) => ({ ...r }));

/** A signed-in player, with a name shown or not. */
async function someone(name, named = true) {
  const token = name.padEnd(43, '_');
  const hash = createHash('sha256').update(token).digest('base64url');
  run('INSERT INTO accounts (id, google, created) VALUES (?, ?, 0)', name, name);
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
    name,
    get: (path, query) => call('GET', path, query),
    post: (path, body) => call('POST', path, body),
    put: (path, body) => call('PUT', path, body),
    delete: (path, body) => call('DELETE', path, body),
  };
  p.id = (await p.put('player', { name, icon: 'cat', colour: 1, named })).id;
  return p;
}
const crowd = async (...names) => Promise.all(names.map((n) => someone(n)));

async function befriend(a, b) {
  await a.post('friends', { id: b.id });
  await b.post('friends/accept', { id: a.id });
}

/** A guess as the app saves it: [game, n, word, skill, luck, risk, before, after, …]. */
const guess = (n, word, { skill = 80, luck = 10, risk = 20, before = 100, after = 10 } = {}) => [
  0, n, word, skill, luck, risk, before, after, 1, 5, 5, 0, 1,
];
let next = 0;
/** A finished game as the app sends it. */
function game({ day = today, lang = 'en', mode = 'classic', daily = '', won = true, guesses, ...more }) {
  const at = noon(day) + next++;
  return {
    id: `${at}|${lang}|${mode}|word`,
    body: { at, lang, mode, won, v: 6, ...(daily && { daily }), guesses, ...more },
  };
}
const send = async (p, ...games) => assert.equal((await p.post('games', { games })).status, 200);
/** The classic daily of `day`, solved in `tries`, or not in six. */
const solved = (tries, { word = 'crane', day = today, numbers = {}, ...more } = {}) =>
  game({
    day,
    daily: day,
    won: tries !== null,
    guesses: Array.from({ length: tries ?? 6 }, (_, i) =>
      guess(i, i === 0 ? word : 'slate', {
        before: 100 >> i,
        after: i + 1 === tries ? 1 : 50 >> i,
        ...numbers,
      }),
    ),
    ...more,
  });
const result = (score, extra = {}) => ({
  lang: 'en', mode: 'classic', day: today, score, skill: 80, luck: 0, risk: null, hinted: false, game: {}, ...extra,
});

describe('what is kept of a game', () => {
  test('adds up a day, once however often a game is sent', async () => {
    const ana = await someone('ana');
    const first = game({ guesses: [guess(0, 'crane', { skill: 60 }), guess(1, 'slate', { skill: 80, risk: null })] });
    await send(ana, first, game({ won: false, guesses: [guess(0, 'crane', { skill: 100 })] }));
    await send(ana, first);
    const [day, ...none] = rows('SELECT * FROM plays');
    assert.deepEqual(none, []);
    assert.deepEqual(day, {
      account: 'ana', day: today, lang: 'en', mode: 'classic', games: 2, won: 1, tries: 2,
      scored: 3, skill: 240, luck: 30, risky: 2, risk: 40,
    });
  });

  test('leaves out guesses with no choice, and numbers that cannot be', async () => {
    const ana = await someone('ana');
    await send(ana, game({ guesses: [
      guess(0, 'crane', { skill: 5000, risk: 'x' }), guess(1, 'slate', { skill: 70 }), guess(2, 'steal', { before: 1 }),
    ] }));
    const [day] = rows('SELECT * FROM plays');
    assert.equal(day.scored, 1);
    assert.equal(day.skill, 70);
    assert.equal(day.risky, 1);
  });

  test('practice is play, but does not count', async () => {
    const ana = await someone('ana');
    await send(ana, game({ unscored: true, guesses: [guess(0, 'crane')] }));
    const [day] = rows('SELECT * FROM plays');
    assert.equal(day.games, 0);
    assert.equal(day.scored, 0);
  });

  test('keeps a daily, not one of a past day or practice, and anew once scored again', async () => {
    const ana = await someone('ana');
    const g = solved(2);
    await send(ana, g, solved(3, { past: true }), solved(4, { unscored: true, mode: 'blind' }), game({ guesses: [guess(0, 'x')] }));
    g.body.guesses[0][3] = 55;
    await send(ana, g);
    const [d, ...none] = rows('SELECT * FROM dailies');
    assert.deepEqual(none, []);
    assert.deepEqual(JSON.parse(d.guesses), [['crane', 50, 55, 10, 20], ['slate', 1, 80, 10, 20]]);
  });

  test('a day starts at midnight in India', async () => {
    const ana = await someone('ana');
    const at = Date.parse(today) - INDIA;
    const g = (ms) => ({ id: `${ms}|en|classic|a`, body: { lang: 'en', mode: 'classic', won: true, guesses: [guess(0, 'a')] } });
    await send(ana, g(at - 1), g(at));
    assert.deepEqual(rows('SELECT day, games FROM plays ORDER BY day'), [
      { day: shift(today, -1), games: 1 }, { day: today, games: 1 },
    ]);
  });

  test('a body that is not a game breaks nothing, and all goes with the account', async () => {
    const ana = await someone('ana');
    await send(ana, { id: `${noon(today)}|x`, body: { guesses: 'no' } }, solved(3));
    await ana.put('styles', style());
    await ana.put('medals', { lang: 'en', ids: ['wins'] });
    assert.equal(rows('SELECT * FROM plays').length, 1);
    await ana.delete('account');
    for (const t of ['plays', 'dailies', 'styles', 'medals']) assert.deepEqual(rows(`SELECT * FROM ${t}`), []);
  });
});

describe('the today tab', () => {
  test('counts friends, and everyone who played at all that day', async () => {
    const [ana, bo, cy, di, ed] = await crowd('ana', 'bo', 'cy', 'di', 'ed');
    await befriend(ana, bo);
    await send(ana, game({ lang: 'fr', guesses: [guess(0, 'crane')] }));
    await send(bo, solved(3));
    await send(cy, solved(null));
    await send(di, solved(3, { mode: 'blind' }));
    let t = await ana.get('today', { lang: 'en', day: today });
    // four players: friends only
    assert.deepEqual(t, { status: 200, dailies: { blind: { friends: 0 }, classic: { friends: 1 } } });
    await send(ed, game({ unscored: true, guesses: [guess(0, 'crane')] }));
    t = await ana.get('today', { lang: 'en', day: today });
    assert.equal(t.players, 5);
    assert.deepEqual(t.dailies, { blind: { friends: 0, done: 1 }, classic: { friends: 1, done: 2 } });
    assert.equal((await ana.get('today', { lang: 'en', day: 'x' })).status, 400);
  });
});

describe('what a leaderboard adds up to', () => {
  test('comes once you finished it, for enough players', async () => {
    const [ana, bo, cy, di, ed] = await crowd('ana', 'bo', 'cy', 'di', 'ed');
    const q = { lang: 'en', mode: 'classic', day: today, days: 1 };
    await befriend(ana, bo);
    await befriend(ana, cy);
    await bo.post('results', result(3, { skill: 90 }));
    await cy.post('results', result(null, { skill: 70 }));
    await di.post('results', result(3));
    assert.equal((await ana.get('stats', q)).error, 'not_finished');
    await ana.post('results', result(5));
    let s = await ana.get('stats', q);
    assert.equal(s.everyone, null);
    assert.deepEqual(s.friends, {
      players: 2, played: 2, solved: 1, mean: 3, scores: [[3, 1], [null, 1]], skill: 80, luck: 0, risk: null,
    });
    await ed.post('results', result(4));
    s = await ana.get('stats', q);
    assert.equal(s.everyone.players, 5);
    assert.equal(s.everyone.mean, 3.75);
    assert.deepEqual(s.everyone.scores, [[3, 2], [4, 1], [5, 1], [null, 1]]);
    assert.equal((await di.get('stats', q)).friends, null);
    await ana.post('results', result(4, { day: shift(today, -1) }));
    assert.equal((await bo.get('stats', { ...q, days: 7 })).everyone.played, 6);
  });
});

const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} is not ${b}`);

describe('the analysis of a daily', () => {
  const q = { lang: 'en', mode: 'classic', day: today };
  test('follows it guess by guess, and names a first guess that several made', async () => {
    const [ana, bo, cy, di, ed] = await crowd('ana', 'bo', 'cy', 'di', 'ed');
    await befriend(ana, bo);
    await befriend(ana, cy);
    await send(bo, solved(1, { word: 'raise' }));
    assert.equal((await ana.get('analysis', q)).error, 'not_finished');
    await send(ana, solved(2, { numbers: { skill: 60 } }));
    await send(cy, solved(3));
    await send(di, solved(3));
    assert.equal((await ana.get('analysis', q)).everyone, null);
    await send(ed, solved(null, { word: 'audio' }));
    const { everyone, friends, first } = await ana.get('analysis', q);
    assert.equal(everyone.players, 5);
    assert.equal(everyone.guesses.length, 6);
    const { left, ...rest } = everyone.guesses[0];
    assert.deepEqual(rest, { n: 1, solved: 1, skill: 76, luck: 10, risk: 20 });
    near(left, (50 ** 4) ** (1 / 5));
    // one had solved it, so four made a second guess: too few for its skill
    assert.deepEqual(Object.keys(everyone.guesses[1]), ['n', 'solved', 'left']);
    near(everyone.guesses[1].left, (25 ** 3) ** (1 / 5));
    assert.equal(everyone.guesses[5].solved, 4);
    assert.deepEqual(friends.guesses.map((g) => g.solved), [1, 1, 2]);
    near(friends.guesses[0].left, 50 ** (1 / 2));
    assert.deepEqual(first, [['crane', 3]]);
  });
});

describe('trends', () => {
  test('give each player the same weight, in periods with enough of them', async () => {
    const [ana, bo, cy, di, ed] = await crowd('ana', 'bo', 'cy', 'di', 'ed');
    await befriend(ana, bo);
    await befriend(ana, cy);
    const yesterday = shift(today, -1);
    const one = (skill, more = {}) => game({ guesses: [guess(0, 'crane', { skill })], ...more });
    await send(bo, one(100), one(100), one(100), one(70, { day: yesterday }));
    await send(cy, one(60, { won: false }));
    for (const p of [ana, di, ed]) await send(p, one(80));
    const { everyone, friends } = await ana.get('trends', { from: `${yesterday},${today}`, day: today });
    assert.deepEqual([everyone[0], friends[0]], [null, null]);
    assert.equal(everyone[1].skill, 80);
    assert.deepEqual(friends[1], { players: 2, games: 2, won: 0.5, tries: 1, skill: 80, luck: 10, risk: 20 });
    const all = await ana.get('trends', { from: yesterday, day: today, lang: 'en', mode: 'classic' });
    assert.equal(all.friends[0].players, 2);
    assert.equal((await ana.get('trends', { from: yesterday, day: today, mode: 'blind' })).everyone[0], null);
    assert.equal((await ana.get('trends', { from: `${today},${yesterday}`, day: today })).status, 400);
    assert.equal((await ana.get('trends', { from: Array(51).fill(today).join(), day: today })).status, 400);
  });
});

const habits = { gambler: 5, maximiser: 62.4, eliminator: 10, closer: 70, prober: 8 };
const style = (more) => ({
  lang: 'en', mode: 'classic', style: 'maverick', games: 100, skill: 81.6, luck: 2, risk: 9, habits, ...more,
});

describe('playstyles', () => {
  const seen = {
    mode: 'classic', style: 'maverick', games: 100, skill: 82, luck: 2, risk: 9, habits: { ...habits, maximiser: 62 },
  };
  test('open for friends and shown names by ID, and never tell whose a hidden one is', async () => {
    const [ana, bo] = await crowd('ana', 'bo');
    const cy = await someone('cy', false);
    await bo.put('styles', style());
    await cy.put('styles', style());
    assert.deepEqual((await ana.get('styles', { id: bo.id, lang: 'en' })).styles, [seen]);
    assert.equal((await ana.get('styles', { id: cy.id, lang: 'en' })).error, 'no_player');
    await befriend(ana, cy);
    assert.equal((await ana.get('styles', { id: cy.id, lang: 'en' })).styles.length, 1);
    await bo.post('friends/block', { id: ana.id });
    assert.equal((await ana.get('styles', { id: bo.id, lang: 'en' })).error, 'no_player');
  });

  test('go with every line of a leaderboard, a hidden one with nothing else', async () => {
    const ana = await someone('ana');
    const cy = await someone('cy', false);
    await cy.put('styles', style());
    await cy.put('styles', style({ mode: 'blind', style: 'analyst', games: 12 }));
    for (const mode of ['classic', 'quartet', 'blind']) {
      await cy.post('results', result(3, { mode }));
      await ana.post('results', result(4, { mode }));
    }
    const line = async (mode) => (await ana.get('board', { lang: 'en', mode, day: today, days: 1 })).rows[0];
    const { player, ...rest } = await line('classic');
    assert.deepEqual(player, {});
    assert.deepEqual(rest.style, seen);
    assert.equal((await line('blind')).style.style, 'analyst');
    assert.equal((await line('quartet')).style.mode, 'classic'); // it has none of its own
    assert.ok(!JSON.stringify(await ana.get('board', { lang: 'en', mode: 'classic', day: today, days: 1 })).includes(cy.id));
  });

  test('are counted among who played of late', async () => {
    const all = await crowd('ana', 'bo', 'cy', 'di', 'ed', 'flo');
    for (const [i, p] of all.entries()) {
      await p.put('styles', style({ style: i < 2 ? 'analyst' : 'maverick' }));
      if (p.name !== 'flo') await send(p, solved(3));
    }
    await befriend(all[0], all[1]);
    const q = { lang: 'en', mode: 'classic' };
    assert.deepEqual(await all[0].get('styles', q), {
      status: 200, everyone: { maverick: 3, analyst: 2 }, friends: null,
    });
    await befriend(all[0], all[2]);
    assert.deepEqual((await all[0].get('styles', q)).friends, { analyst: 1, maverick: 1 });
    // in any language: each player once, with the one they played the most
    await all[0].put('styles', style({ lang: 'fr', style: 'sweeper', games: 190 }));
    await all[1].put('styles', style({ lang: 'fr', style: 'sweeper', games: 5 }));
    assert.deepEqual((await all[0].get('styles', q)).everyone, { maverick: 3, analyst: 2 });
    assert.deepEqual((await all[0].get('styles', { mode: 'classic' })).everyone, { maverick: 3, analyst: 1, sweeper: 1 });
  });

  test('are checked', async () => {
    const ana = await someone('ana');
    for (const bad of [{ style: 'A b' }, { skill: 101 }, { habits: {} }, { habits: null }, { games: -1 }, { lang: 'x' }]) {
      assert.equal((await ana.put('styles', style(bad))).status, 400);
    }
    assert.equal((await ana.put('styles', style({ style: null, skill: null }))).status, 200);
  });
});

test('achievements are counted among who played the language of late', async () => {
  const all = await crowd('ana', 'bo', 'cy', 'di', 'ed');
  await befriend(all[0], all[1]);
  for (const p of all) await p.put('medals', { lang: 'en', ids: p.name === 'ed' ? [] : ['wins', 'quick'] });
  for (const p of all.slice(0, 4)) await send(p, solved(3));
  assert.deepEqual(await all[0].get('medals', { lang: 'en' }), { status: 200, have: { quick: [1], wins: [1] } });
  await send(all[4], solved(3));
  assert.deepEqual(await all[0].get('medals', { lang: 'en' }), {
    status: 200, players: 5, have: { quick: [1, 4], wins: [1, 4] },
  });
  // in any language: each player once
  await all[1].put('medals', { lang: 'fr', ids: ['wins', 'slow'] });
  await send(all[1], solved(3, { lang: 'fr' }));
  assert.deepEqual((await all[0].get('medals', { lang: 'fr' })).have, { slow: [1], wins: [1] });
  assert.deepEqual(await all[0].get('medals', {}), {
    status: 200, players: 5, have: { quick: [1, 4], slow: [1, 1], wins: [1, 4] },
  });
  assert.equal((await all[0].put('medals', { lang: 'en', ids: ['A!'] })).status, 400);
});
