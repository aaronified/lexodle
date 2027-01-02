import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { beforeEach, describe, test } from 'node:test';

import worker from '../src/index.js';
import { SHARED } from '../src/players.js';
import { database } from './d1.js';

const DAY = 86_400_000;
const date = (ms) => new Date(ms).toISOString().slice(0, 10);
const today = date(Date.now());
const ago = (days) => date(Date.now() - days * DAY);

let env;
beforeEach(() => {
  env = { DB: database(), GOOGLE_CLIENT_ID: 'x', WEB_ORIGIN: 'https://x.test', MIN_VERSION: '0' };
});
const run = (sql, ...values) => env.DB.raw.prepare(sql).run(...values);
const count = (table) => env.DB.raw.prepare(`SELECT count(*) n FROM ${table}`).get().n;

/** A signed-in player: calls the server as them. */
function signedIn(account) {
  const token = account.padEnd(43, '_');
  const hash = createHash('sha256').update(token).digest('base64url');
  run('INSERT INTO accounts (id, google, created) VALUES (?, ?, 0)', account, account);
  run('INSERT INTO sessions VALUES (?, ?, 0, ?)', hash, account, Date.now());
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
  return {
    get: (path, query) => call('GET', path, query),
    post: (path, body) => call('POST', path, body),
    put: (path, body) => call('PUT', path, body),
    delete: (path, body) => call('DELETE', path, body),
  };
}

/** One who has a profile, with the name shown or not. */
async function someone(name, named = true) {
  const p = signedIn(name.replace(/\W/g, 'a'));
  const { id } = await p.put('player', { name, icon: 'cat', colour: 2, named });
  return { ...p, name, id };
}

async function befriend(a, b) {
  await a.post('friends', { id: b.id });
  assert.equal((await b.post('friends/accept', { id: a.id })).state, 'friend');
}

const classic = { lang: 'en', mode: 'classic', day: today };
const went = (score, extra = {}) => ({
  ...classic,
  score,
  skill: 80,
  luck: -5.5,
  risk: 30,
  hinted: false,
  game: { g: ['crane', 'slate'] },
  ...extra,
});

describe('the profile', () => {
  test('has the same ID every time, and hides the name at first', async () => {
    const p = signedIn('ana');
    const first = await p.get('player');
    assert.match(first.id, /^[a-z2-9]{8}$/);
    assert.equal(first.named, true);
    const now = await p.put('player', { name: 'Ana', icon: 'cat', colour: 1, named: true });
    assert.deepEqual(now, { ...first, name: 'Ana', icon: 'cat', colour: 1, named: true });
  });

  test('gets an ID that nobody else has', async (t) => {
    const [ana, bo] = [signedIn('ana'), signedIn('bo')];
    const { id } = await ana.get('player');
    // the first eight random numbers give ana's ID again
    const abc = 'abcdefghjkmnpqrstuvwxyz23456789';
    const again = [...id].map((c) => abc.indexOf(c));
    const real = crypto.getRandomValues.bind(crypto);
    t.mock.method(crypto, 'getRandomValues', (to) => {
      if (to.length !== 1 || again.length === 0) return real(to);
      to[0] = again.shift();
      return to;
    });
    const other = await bo.get('player');
    assert.equal(again.length, 0);
    assert.notEqual(other.id, id);
    assert.equal((await ana.get('player')).id, id);
  });

  test('keeps a name others can read', async () => {
    const p = signedIn('ana');
    const name = async (name) =>
      (await p.put('player', { name, icon: 'cat', colour: 1, named: true })).name;
    assert.equal(await name('  a\u202e\u0000  b\n '), 'a b');
    assert.equal(await name('Слово'), 'Слово');
    assert.equal(await name('🐈'.repeat(30)), '🐈'.repeat(SHARED.name));
    for (const bad of [
      { name: 7 },
      { name: 'x'.repeat(300) },
      { icon: '<b>' },
      { colour: -1 },
    ]) {
      const body = { name: 'a', icon: 'cat', colour: 1, named: true, ...bad };
      assert.equal((await p.put('player', body)).status, 400);
    }
  });
});

describe('the search', () => {
  const find = async (p, q) =>
    (await p.get('players', { q })).players.map((f) => [f.id, f.name, f.friend]);

  test('finds a shown name by its start, whatever its letters, friends first', async () => {
    const [ana, ash, zoe] = [await someone('ana'), await someone('Ash'), await someone('Ásha')];
    const other = await someone('Ashar');
    await someone('Natasha');
    await befriend(ana, other);
    assert.deepEqual(await find(ana, 'ash'), [
      [other.id, 'Ashar', true],
      [ash.id, 'Ash', undefined],
      [zoe.id, 'Ásha', undefined],
    ]);
    assert.deepEqual(await find(ana, ' ÁSHA '), [
      [other.id, 'Ashar', true],
      [zoe.id, 'Ásha', undefined],
    ]);
    assert.deepEqual(await find(ana, '%%'), []);
    assert.deepEqual(await find(ana, 'ana'), []); // (not yourself)
    assert.equal((await ana.get('players', { q: 'a' })).error, 'too_short');
    assert.equal((await ana.get('players')).error, 'too_short');
  });

  test('finds one who sent named: false, and a name taken down by its ID only', async () => {
    // (named: false is what a released app sends of a player who chose to hide)
    const [ana, bo] = [await someone('ana'), await someone('bobby', false)];
    assert.deepEqual(await find(ana, 'bobby'), [[bo.id, 'bobby', undefined]]);
    run('UPDATE players SET hidden = 1 WHERE id = ?', bo.id);
    assert.deepEqual(await find(ana, 'bobby'), []);
    const typed = ` #${bo.id.slice(0, 4).toUpperCase()}-${bo.id.slice(4)}`;
    assert.deepEqual(await find(ana, typed), [[bo.id, '', undefined]]);
    assert.deepEqual(await find(ana, bo.id.slice(0, 7)), []);
    await befriend(ana, bo);
    assert.deepEqual(await find(ana, 'bob'), []);
    assert.deepEqual(await find(ana, bo.id), [[bo.id, '', true]]);
    // its own player is still told it
    assert.equal((await bo.get('player')).name, 'bobby');
  });

  test('never finds a player when one of the two blocked the other', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await ana.post('friends/block', { id: bo.id });
    for (const q of ['ana', ana.id]) assert.deepEqual(await find(bo, q), []);
    for (const q of ['bo', bo.id]) assert.deepEqual(await find(ana, q), []);
  });
});

describe('a daily', () => {
  test('gives the place, the numbers of all with no names, and the games of friends', async () => {
    const [ana, bo, cy] = [await someone('ana'), await someone('bo', false), await someone('cy')];
    await befriend(ana, bo);
    await bo.post('results', went(3, { hinted: true }));
    await cy.post('results', went(null));
    const got = await ana.post('results', went(4));
    assert.equal(got.place, 2);
    assert.equal(got.of, 3);
    assert.deepEqual(got.everyone.toSorted(), [
      [null, 80, -5.5, 30],
      [3, 80, -5.5, 30],
    ]);
    // (friends see the name of one who hides it from the leaderboard, and hints)
    assert.deepEqual(got.friends, [
      {
        player: { id: bo.id, name: 'bo', icon: 'cat', colour: 2 },
        score: 3,
        skill: 80,
        luck: -5.5,
        risk: 30,
        hinted: true,
        game: { g: ['crane', 'slate'] },
      },
    ]);
    assert.deepEqual(await ana.get('results', classic), got);
  });

  test('says nothing before it is finished', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await befriend(ana, bo);
    await bo.post('results', went(3));
    assert.equal((await ana.get('results', classic)).error, 'not_finished');
    assert.equal((await ana.get('board', { ...classic, days: 1 })).error, 'not_finished');
    await ana.post('results', went(3, { lang: 'fr' }));
    assert.equal((await ana.get('results', classic)).error, 'not_finished');
  });

  test('counts once: what was sent first stays', async () => {
    const ana = await someone('ana');
    const bo = await someone('bo');
    await ana.post('results', went(5));
    await ana.post('results', went(1));
    assert.deepEqual((await bo.post('results', went(4))).everyone, [[5, 80, -5.5, 30]]);
    assert.equal(count('results'), 2);
  });

  test('is taken from a day that is on somewhere, or was just now', async () => {
    const ana = await someone('ana');
    const status = async (day) => (await ana.post('results', went(3, { day }))).status;
    assert.equal(await status(today), 200);
    assert.equal(await status(ago(SHARED.lateDays)), 200);
    assert.equal(await status(ago(SHARED.lateDays + 2)), 400);
    assert.equal(await status(ago(-2)), 400);
    for (const day of ['2026-02-30', '2026-1-1', '', null, `${today} `]) {
      assert.equal(await status(day), 400);
    }
  });

  test('that is not one is refused', async () => {
    const ana = await someone('ana');
    const bad = [
      { lang: 'english' },
      { mode: 'a b' },
      { score: 0 },
      { score: 2.5 },
      { score: '3' },
      { skill: 101 },
      { luck: -101 },
      { risk: 'x' },
      { hinted: 1 },
      { game: null },
      { game: undefined },
      { game: { g: 'x'.repeat(SHARED.game) } },
    ];
    for (const b of bad) assert.equal((await ana.post('results', went(3, b))).status, 400);
    assert.equal(count('results'), 0);
    assert.equal((await ana.get('results')).status, 400);
  });
});

describe('the leaderboard', () => {
  test('of a day: fewest tries first, and the same tries share a place', async () => {
    const all = {};
    for (const [name, score] of Object.entries({ ana: 4, bo: 3, cy: 4, di: null, ed: 5 })) {
      all[name] = await someone(name);
      await all[name].post('results', went(score));
    }
    const { of, rows } = await all.ana.get('board', { ...classic, days: 1 });
    assert.equal(of, 5);
    assert.deepEqual(
      rows.map((r) => [r.place, r.player.name, r.score]),
      [
        [1, 'bo', 3],
        [2, 'ana', 4], // (you before those with the same)
        [2, 'cy', 4],
        [4, 'ed', 5],
        [5, 'di', null],
      ],
    );
    assert.equal(rows[1].player.you, true);
  });

  test('of blitz: the most words first', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    const mode = 'blitz';
    await ana.post('results', went(3, { mode }));
    assert.equal((await bo.post('results', went(9, { mode }))).place, 1);
    const { rows } = await ana.get('board', { ...classic, mode, days: 1 });
    assert.deepEqual(rows.map((r) => r.score), [9, 3]);
    const week = await ana.get('board', { ...classic, mode, days: 7 });
    assert.deepEqual(week.rows.map((r) => r.mean), [9, 3]);
  });

  test('of more days: most solved first, then the fewest tries', async () => {
    const [ana, bo, cy] = [await someone('ana'), await someone('bo'), await someone('cy')];
    await ana.post('results', went(2));
    await ana.post('results', went(null, { day: ago(1) }));
    for (const day of [today, ago(1)]) {
      await bo.post('results', went(5, { day }));
      await cy.post('results', went(day === today ? 4 : 5, { day }));
    }
    run("INSERT INTO results SELECT lang, mode, ?, account, 1, 1, 1, 1, 0, '{}' FROM results WHERE day = ? AND account = 'ana'", ago(8), today);
    const { rows } = await ana.get('board', { ...classic, days: 7 });
    assert.deepEqual(
      rows.map((r) => [r.place, r.player.name, r.solved, r.mean]),
      [
        [1, 'cy', 2, 4.5],
        [2, 'bo', 2, 5],
        [3, 'ana', 1, 2],
      ],
    );
    assert.equal((await ana.get('board', { ...classic, days: 30 })).rows[2].solved, 2);
    assert.equal((await ana.get('board', { ...classic, days: 9999 })).status, 400);
  });

  test('names everyone, and shows hints to friends only', async () => {
    const [ana, bo, cy, di] = [
      await someone('ana'),
      await someone('bo', false),
      await someone('cy', false),
      await someone('di'),
    ];
    await befriend(ana, bo);
    for (const p of [ana, bo, cy, di]) await p.post('results', went(3, { hinted: true }));
    const rows = (await ana.get('board', { ...classic, days: 1 })).rows;
    assert.deepEqual(rows[0].player, { id: ana.id, name: 'ana', icon: 'cat', colour: 2, you: true });
    assert.equal(rows[1].player.name, 'bo');
    assert.deepEqual(rows.map((r) => r.hinted), [true, true, undefined, undefined]);
    // (cy sent named: false, as a released app does)
    assert.deepEqual(rows.slice(2).map((r) => r.player.name).toSorted(), ['cy', 'di']);

    // a name taken down by hand, and one of a player who blocked the other
    const seen = async (p) => JSON.stringify((await p.get('board', { ...classic, days: 1 })).rows);
    assert.ok((await seen(ana)).includes('"di"'));
    await di.post('friends/block', { id: ana.id });
    assert.ok(!(await seen(ana)).includes('"di"'));
    assert.ok(!(await seen(di)).includes('"ana"'));
    assert.ok((await seen(cy)).includes('"di"'));
    run("UPDATE players SET hidden = 1 WHERE name = 'di'");
    assert.ok(!(await seen(cy)).includes('"di"'));
    // (a friend is not told it either, and the line keeps its ID and picture)
    run("UPDATE players SET hidden = 1 WHERE name = 'bo'");
    const line = (await ana.get('board', { ...classic, days: 1 })).rows[1].player;
    assert.deepEqual(line, { id: bo.id, name: '', icon: 'cat', colour: 2, friend: true });
  });

  test('past its length still has you and your friends', async () => {
    const { board } = SHARED;
    SHARED.board = 2;
    try {
      const all = [];
      for (const [i, name] of ['ana', 'bo', 'cy', 'di', 'ed'].entries()) {
        all.push(await someone(name));
        await all[i].post('results', went(i + 1));
      }
      await befriend(all[4], all[3]);
      const { of, rows } = await all[4].get('board', { ...classic, days: 1 });
      assert.equal(of, 5);
      assert.deepEqual(rows.map((r) => r.player.name), ['ana', 'bo', 'di', 'ed']);
    } finally {
      SHARED.board = board;
    }
  });
});

describe('friends', () => {
  const list = async (p) => {
    const { status, ...all } = await p.get('friends', { day: today });
    assert.equal(status, 200);
    return Object.fromEntries(Object.entries(all).map(([k, v]) => [k, v.map((f) => f.id)]));
  };
  const none = { friends: [], requests: [], asked: [], blocked: [] };

  test('are made by an ID and a yes', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo', false)];
    const id = `#${bo.id.toUpperCase()}`;
    assert.equal((await ana.post('friends', { id })).state, 'asked');
    assert.deepEqual(await list(ana), { ...none, asked: [bo.id] });
    assert.deepEqual(await list(bo), { ...none, requests: [ana.id] });
    // the name shows before the yes, until it is taken down by hand
    const asked = async () => JSON.stringify(await ana.get('friends', { day: today }));
    assert.ok((await asked()).includes('"bo"'));
    run('UPDATE players SET hidden = 1 WHERE id = ?', bo.id);
    assert.ok(!(await asked()).includes('"bo"'));
    // asking again does not make it a yes
    assert.equal((await ana.post('friends', { id })).state, 'asked');
    assert.equal((await ana.post('friends/accept', { id: bo.id })).status, 404);
    assert.equal((await bo.post('friends/accept', { id: ana.id })).state, 'friend');
    assert.deepEqual(await list(ana), { ...none, friends: [bo.id] });
    assert.deepEqual(await list(bo), { ...none, friends: [ana.id] });
    assert.equal((await ana.post('friends', { id })).state, 'friend');
  });

  test('are made too when both ask', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await ana.post('friends', { id: bo.id });
    assert.equal((await bo.post('friends', { id: ana.id })).state, 'friend');
    assert.deepEqual(await list(ana), { ...none, friends: [bo.id] });
  });

  test('need a real ID, of someone else', async () => {
    const ana = await someone('ana');
    assert.equal((await ana.post('friends', { id: 'nope' })).error, 'no_player');
    assert.equal((await ana.post('friends', {})).error, 'no_player');
    assert.equal((await ana.post('friends', { id: ana.id })).error, 'yourself');
    assert.equal((await ana.post('friends/block', { id: ana.id })).error, 'yourself');
    assert.equal((await ana.delete('friends', { id: 'nope' })).error, 'no_player');
  });

  test('end for both, and a request can be turned down', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await befriend(ana, bo);
    await ana.delete('friends', { id: bo.id });
    assert.deepEqual([await list(ana), await list(bo)], [none, none]);
    await ana.post('friends', { id: bo.id });
    await bo.delete('friends', { id: ana.id });
    assert.deepEqual([await list(ana), await list(bo)], [none, none]);
  });

  test('blocked cannot ask again, and are not told', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await befriend(ana, bo);
    await ana.post('friends/block', { id: bo.id });
    assert.deepEqual(await list(bo), none);
    assert.equal((await bo.post('friends', { id: ana.id })).state, 'asked');
    await bo.delete('friends', { id: ana.id });
    await bo.post('friends', { id: ana.id });
    assert.deepEqual(await list(ana), { ...none, blocked: [bo.id] });
    // (the one they asked has no name or picture of their own for them)
    const { asked } = await bo.get('friends', { day: today });
    assert.deepEqual(asked, [{ id: ana.id, name: '', icon: 'ghost', colour: 0 }]);
    // taken off again, the request waits as any other
    await ana.delete('friends', { id: bo.id });
    assert.deepEqual(await list(ana), none);
    await bo.post('friends', { id: ana.id });
    assert.deepEqual(await list(ana), { ...none, requests: [bo.id] });
  });

  test('are not without end', async () => {
    const { friends } = SHARED;
    SHARED.friends = 1;
    try {
      const [ana, bo, cy] = [await someone('ana'), await someone('bo'), await someone('cy')];
      await befriend(ana, bo);
      assert.equal((await ana.post('friends', { id: cy.id })).error, 'too_many');
      assert.equal((await ana.post('friends', { id: bo.id })).state, 'friend');
    } finally {
      SHARED.friends = friends;
    }
  });

  test("show how each one's day goes", async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await befriend(ana, bo);
    const day = async () => {
      const [{ done, plays, streak }] = (await ana.get('friends', { day: today })).friends;
      return { done, plays, streak };
    };
    assert.deepEqual(await day(), { done: 0, plays: 0, streak: 0 });
    // (the days need not be sent in order)
    await bo.post('results', went(3, { day: ago(1), mode: 'blind' }));
    assert.deepEqual(await day(), { done: 0, plays: 1, streak: 1 });
    await bo.post('results', went(3));
    await bo.post('results', went(3, { day: ago(2) }));
    assert.deepEqual(await day(), { done: 1, plays: 2, streak: 3 });
    // a streak that has ended
    run('UPDATE results SET day = date(day, ?)', '-9 days');
    run("UPDATE players SET last = date(last, ?) WHERE name = 'bo'", '-9 days');
    assert.deepEqual(await day(), { done: 0, plays: 0, streak: 0 });
    assert.equal((await ana.get('friends')).status, 400);
  });
});

test("a friend's day shows how a daily went once you finished it too", async () => {
  const [ana, bo, cy] = [await someone('ana'), await someone('bo'), await someone('cy')];
  await befriend(ana, bo);
  await bo.post('results', went(3, { hinted: true }));
  await bo.post('results', went(null, { mode: 'duo' }));
  await bo.post('results', went(5, { lang: 'fr' }));
  await ana.post('results', went(4));
  const day = (p, extra) => p.get('friends/day', { id: bo.id, lang: 'en', day: today, ...extra });
  assert.deepEqual((await day(ana)).dailies, [
    { mode: 'classic', score: 3, hinted: true },
    { mode: 'duo' },
  ]);
  assert.deepEqual((await day(ana, { day: ago(1) })).dailies, []);
  assert.equal((await day(cy)).error, 'no_player');
  assert.equal((await day(ana, { day: 'x' })).status, 400);
});

describe('a versus', () => {
  const word = { lang: 'en', mode: 'classic', puzzle: 'length=5&w=abc' };
  const result = (id, score) => ({ id, ...went(score) });

  test('is the same puzzle for all, its scores kept back until you finish', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await befriend(ana, bo);
    const { id } = await ana.post('versus', { ...word, with: [bo.id] });
    await ana.post('versus/result', result(id, 3));

    const [waiting] = (await bo.get('versus')).versus;
    assert.equal(waiting.puzzle, word.puzzle);
    assert.equal(waiting.over, false);
    assert.deepEqual(
      waiting.players.map(({ player, ...rest }) => [player.name, rest]),
      [
        ['bo', { done: false }],
        ['ana', { done: true }],
      ],
    );
    const end = await bo.post('versus/result', result(id, 3));
    assert.equal(end.over, true);
    assert.deepEqual(end.players[1], {
      player: { id: ana.id, name: 'ana', icon: 'cat', colour: 2, friend: true },
      done: true,
      score: 3,
      skill: 80,
      luck: -5.5,
      risk: 30,
      game: { g: ['crane', 'slate'] },
    });
    assert.equal((await ana.get('versus')).versus[0].players[1].score, 3);
  });

  test('can be with a player who is no friend, who may turn it down', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    const { id } = await ana.post('versus', { ...word, with: [`#${bo.id}`] });
    assert.equal((await bo.get('versus')).versus.length, 1);
    await bo.delete('versus', { id });
    assert.equal((await bo.get('versus')).versus.length, 0);
  });

  test('is joined by its link, and looked at before', async () => {
    const [ana, bo, cy] = [await someone('ana'), await someone('bo', false), await someone('cy')];
    const { id, over } = await ana.post('versus', word);
    assert.equal(over, false);
    const seen = await bo.get('versus', { id });
    assert.equal(seen.puzzle, undefined);
    assert.deepEqual((await bo.get('versus')).versus, []);
    assert.equal((await bo.post('versus/result', result(id, 2))).error, 'not_in_it');
    assert.equal((await bo.post('versus/join', { id })).puzzle, word.puzzle);
    await bo.post('versus/join', { id });
    await cy.post('versus/join', { id });
    assert.equal(count('match_players'), 3);
    const { players } = await ana.get('versus', { id });
    assert.deepEqual(players.map((p) => p.player.name), ['ana', 'bo', 'cy']);
    assert.equal((await bo.post('versus/join', { id: 'nope' })).error, 'no_versus');
  });

  test('takes ten players', async () => {
    const all = [];
    for (let i = 0; i <= SHARED.versusPlayers; i++) all.push(await someone(`p${i}`));
    const { id } = await all[0].post('versus', word);
    const joined = [];
    for (const p of all.slice(1)) joined.push((await p.post('versus/join', { id })).status);
    assert.deepEqual(joined, [...Array(SHARED.versusPlayers - 1).fill(200), 409]);
  });

  test('counts the first result, and none after it ends', async () => {
    const [ana, bo, cy] = [await someone('ana'), await someone('bo'), await someone('cy')];
    const { id } = await ana.post('versus', word);
    await bo.post('versus/join', { id });
    await ana.post('versus/result', result(id, 5));
    const again = await ana.post('versus/result', result(id, 1));
    assert.equal(again.players[0].score, 5);
    run('UPDATE matches SET ends = ?', Date.now() - 1);
    assert.equal((await bo.post('versus/result', result(id, 1))).error, 'over');
    assert.equal((await ana.post('versus/result', result(id, 1))).status, 200);
    assert.equal((await cy.post('versus/join', { id })).error, 'over');
    // over, it shows how it went to one who did not finish too
    const seen = await bo.get('versus', { id });
    assert.equal(seen.over, true);
    assert.equal(seen.players[1].score, 5);
  });

  test('adds up between friends, ties as ties', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    await befriend(ana, bo);
    const play = async (mode, a, b) => {
      const { id } = await ana.post('versus', { ...word, mode, with: [bo.id] });
      if (a !== undefined) await ana.post('versus/result', result(id, a));
      if (b !== undefined) await bo.post('versus/result', result(id, b));
    };
    await play('classic', 3, 4);
    await play('classic', 4, 4);
    await play('classic', null, null);
    await play('classic', null, 6);
    await play('blitz', 9, 4);
    await play('classic', 1);
    const [one] = (await ana.get('friends', { day: today })).friends;
    assert.deepEqual([one.wins, one.ties, one.losses], [2, 2, 1]);
    const [other] = (await bo.get('friends', { day: today })).friends;
    assert.deepEqual([other.wins, other.ties, other.losses], [1, 2, 2]);
  });

  test('can be left before it is finished', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    const { id } = await ana.post('versus', word);
    await bo.post('versus/join', { id });
    await ana.post('versus/result', result(id, 3));
    await bo.delete('versus', { id });
    await ana.delete('versus', { id });
    assert.deepEqual((await bo.get('versus')).versus, []);
    assert.equal((await ana.get('versus')).versus.length, 1);
  });

  test('that is not one, or with someone who blocked you, is refused', async () => {
    const [ana, bo] = [await someone('ana'), await someone('bo')];
    const start = async (extra) => (await ana.post('versus', { ...word, ...extra })).status;
    await bo.post('friends/block', { id: ana.id });
    assert.equal(await start({ with: [bo.id] }), 404);
    assert.equal(await start({ with: ['nope'] }), 404);
    assert.equal(await start({ with: [ana.id] }), 404);
    assert.equal(await start({ live: 1 }), 400);
    assert.equal(await start({ live: true, with: [bo.id, ana.id] }), 400);
    assert.equal(await start({ with: 'x' }), 400);
    assert.equal(await start({ with: [7] }), 400);
    assert.equal(await start({ puzzle: '' }), 400);
    assert.equal(await start({ puzzle: 'x'.repeat(SHARED.puzzle + 1) }), 400);
    assert.equal(await start({ mode: undefined }), 400);
    assert.equal(count('matches'), 0);
  });
});

test('deleting the account takes all of it from the others too', async () => {
  const [ana, bo] = [await someone('ana'), await someone('bo')];
  await befriend(ana, bo);
  for (const p of [ana, bo]) await p.post('results', went(3));
  const { id } = await ana.post('versus', { lang: 'en', mode: 'classic', puzzle: 'x', with: [bo.id] });
  await ana.post('versus/result', { id, ...went(3) });
  assert.equal((await ana.delete('account')).status, 200);
  const left = { players: 1, results: 1, friends: 0, match_players: 1 };
  for (const [table, n] of Object.entries(left)) assert.equal(count(table), n, table);
  assert.equal((await bo.get('results', classic)).of, 1);
  assert.equal((await bo.get('versus', { id })).players.length, 1);
});

test('all of it needs a session and an app that is not too old', async () => {
  const { played } = await import('../src/players.js');
  const status = async (at, headers = {}) => {
    const [method, path] = at.split(' ');
    const body = method === 'GET' ? undefined : '{}';
    const request = new Request(`https://server.test${path}`, { method, headers, body });
    return (await worker.fetch(request, env)).status;
  };
  for (const at of Object.keys(played)) assert.equal(await status(at), 401, at);
  env.MIN_VERSION = '1.0.0';
  for (const at of Object.keys(played)) assert.equal(await status(at), 426, at);
});
