// What a request reads: only the games of the day when games come in, and what
// everyone adds up to once in a while and not for each request (src/shared.js).

import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { afterEach, beforeEach, describe, mock, test } from 'node:test';

import worker from '../src/index.js';
import { shared } from '../src/shared.js';
import { derive } from '../src/stats.js';
import { database } from './d1.js';

const MINUTE = 60_000;
const INDIA = 5.5 * 3_600_000;
const today = new Date(Date.now() + INDIA).toISOString().slice(0, 10);
const classic = { lang: 'en', mode: 'classic', day: today };

let env;
/** The queries put to the database, as they were written. */
let asked;
beforeEach(() => {
  const DB = database();
  asked = [];
  const { prepare } = DB;
  DB.prepare = (sql) => {
    asked.push(sql);
    return prepare(sql);
  };
  env = {
    DB,
    GOOGLE_CLIENT_ID: 'x',
    WEB_ORIGIN: 'https://x.test',
    MIN_VERSION: '0',
    WINDOWS: '{"board":5,"boardDays":30,"today":10,"slow":360}',
  };
  mock.timers.enable({ apis: ['Date'], now: Date.now() });
});
afterEach(() => mock.timers.reset());

const run = (sql, ...values) => env.DB.raw.prepare(sql).run(...values);
/** How many of the queries asked so far have `text` in them. */
const times = (text) => asked.filter((sql) => sql.includes(text)).length;
const later = (minutes) => mock.timers.tick(minutes * MINUTE);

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
async function befriend(a, b) {
  await a.post('friends', { id: b.id });
  await b.post('friends/accept', { id: a.id });
}
const went = (score) => ({
  ...classic,
  score,
  skill: 50,
  luck: 0,
  risk: 10,
  hinted: false,
  game: { g: [] },
});
const finish = async (p, score) => assert.equal((await p.post('results', went(score))).status, 200);
const board = (p, days = '1') => p.get('board', { ...classic, days });
const names = (b) => b.rows.map((r) => r.player.name ?? '');

describe('games that come in', () => {
  test('read the games of their days only, not all of the account', async () => {
    const statements = [];
    const fake = { DB: { prepare: (sql) => ({ bind: (...v) => statements.push([sql, v]) }) } };
    derive('a', [`${Date.now()}|en|classic|w`], fake);
    assert.equal(statements.length, 2);
    for (const [sql, values] of statements) {
      const plan = env.DB.raw
        .prepare(`EXPLAIN QUERY PLAN ${sql}`)
        .all(...values)
        .map((r) => r.detail);
      const games = plan.filter((d) => /\bg\b/.test(d) && d.includes('PRIMARY KEY'));
      assert.equal(games.length, 1, plan.join('\n'));
      assert.match(games[0], /account=\? AND id>\? AND id<\?/);
    }
  });

  test('still count the day they were played on', async () => {
    const a = await someone('a');
    const at = Date.now();
    const body = { at, lang: 'en', mode: 'classic', won: true, v: 6, guesses: [[0, 0, 'crane', 80, 10, 20, 100, 1]] };
    const old = { ...body, at: at - 40 * 24 * 60 * MINUTE };
    const sent = await a.post('games', {
      games: [
        { id: `${at}|en|classic|w`, body },
        { id: `${old.at}|en|classic|w`, body: old },
      ],
    });
    assert.equal(sent.status, 200);
    const plays = env.DB.raw.prepare('SELECT day, games, won FROM plays ORDER BY day').all();
    assert.equal(plays.length, 2);
    assert.deepEqual({ ...plays[1] }, { day: today, games: 1, won: 1 });
  });
});

describe('a leaderboard with everyone kept for a while', () => {
  test('is worked out once for all who ask, and again when it is old', async () => {
    const all = await Promise.all(['a', 'b', 'c', 'd', 'e'].map((n) => someone(n)));
    for (const [i, p] of all.entries()) await finish(p, i + 1);
    later(6);
    asked.length = 0;
    for (const p of all) assert.equal((await board(p)).of, 5);
    for (const p of all) assert.equal((await p.get('stats', { ...classic, days: '1' })).everyone.players, 5);
    assert.equal(times('rank() OVER'), 1);
    assert.equal(env.DB.raw.prepare('SELECT count(*) n FROM snapshots').get().n, 1);
    later(6);
    await board(all[0]);
    await board(all[1]);
    assert.equal(times('rank() OVER'), 2);
  });

  test('has your own line and place at once, and your friends', async () => {
    const [a, b, c] = await Promise.all(['a', 'b', 'c'].map((n) => someone(n)));
    await finish(a, 4);
    assert.deepEqual(names(await board(a)), ['a']);
    // (inside the window: b is not yet among everyone for a)
    const standing = await b.post('results', went(2));
    assert.deepEqual([standing.place, standing.of], [1, 2]);
    const forB = await board(b);
    assert.equal(forB.of, 2);
    assert.deepEqual(forB.rows.map((r) => [r.player.name, r.place]), [['b', 1], ['a', 2]]);
    assert.equal(forB.rows[0].player.you, true);
    assert.deepEqual(names(await board(a)), ['a']);
    await befriend(a, b);
    const forA = await board(a);
    assert.deepEqual(forA.rows.map((r) => [r.player.name, r.place]), [['b', 1], ['a', 2]]);
    assert.equal(forA.of, 2);
    assert.equal((await a.get('stats', { ...classic, days: '1' })).friends, null);
    // (one who has not finished it is still turned away)
    assert.equal((await board(c)).status, 403);
    assert.equal((await c.get('stats', { ...classic, days: '1' })).status, 403);
    assert.equal((await c.get('results', classic)).status, 403);
    later(6);
    assert.deepEqual(names(await board(a)), ['b', 'a']);
  });

  test('of more days places a new result at once', async () => {
    const [a, b] = await Promise.all(['a', 'b'].map((n) => someone(n)));
    await finish(a, 4);
    assert.equal((await board(b, '7')).of, 1);
    await finish(b, 3);
    const forB = await board(b, '7');
    assert.deepEqual(forB.rows.map((r) => [r.player.name, r.place, r.mean]), [['b', 1, 3], ['a', 2, 4]]);
  });

  test('hides a name at once, and a block', async () => {
    const [a, b, c] = await Promise.all(['a', 'b', 'c'].map((n) => someone(n)));
    for (const p of [a, b, c]) await finish(p, 3);
    later(6);
    assert.deepEqual(names(await board(a)).sort(), ['a', 'b', 'c']);
    run('UPDATE players SET hidden = 1 WHERE id = ?', b.id);
    await c.post('friends/block', { id: a.id });
    asked.length = 0;
    assert.deepEqual(names(await board(a)).sort(), ['', '', 'a']);
    assert.equal(times('rank() OVER'), 0);
  });

  test('comes for all the days at once, each player once', async () => {
    const [a, b, c] = await Promise.all(['a', 'b', 'c'].map((n) => someone(n)));
    const all = (p) => p.get('board', classic);
    await finish(a, 4);
    await finish(b, 3);
    run("INSERT INTO results SELECT lang, mode, date(day, '-8 day'), account, 1, 1, 1, 1, 0, '{}' FROM results WHERE account = 'a'");
    later(31);
    asked.length = 0;
    const { players, boards } = await all(a);
    assert.equal(times('rank() OVER'), 2); // (today; 7 and 30 days together)
    assert.equal(times('theirs.state AS theirs'), 1);
    assert.equal(env.DB.raw.prepare('SELECT count(*) n FROM snapshots').get().n, 2);
    assert.deepEqual(players.map((p) => p.player.name).sort(), ['a', 'b']);
    // (the same lines as of each by itself, and those need nothing more)
    for (const days of ['1', '7', '30']) {
      const { status, ...alone } = await board(a, days);
      const rows = boards[days].rows.map(({ who, ...r }) => ({ ...r, ...players[who] }));
      assert.deepEqual({ of: boards[days].of, rows }, alone);
    }
    assert.deepEqual([boards[7].rows[0].solved, boards[30].rows[0].solved], [1, 2]);
    assert.equal(times('rank() OVER'), 2);

    // today is withheld until it is finished, and is there at once then
    const before = await all(c);
    assert.equal(before.status, 200);
    assert.deepEqual([before.boards[1], before.boards[7].of], [null, 2]);
    await finish(c, 2);
    const after = await all(c);
    assert.deepEqual(
      ['1', '7'].map((n) => after.boards[n].rows.map((r) => after.players[r.who].player.name)),
      [['c', 'b', 'a'], ['c', 'b', 'a']],
    );
    // a name that is changed or hidden is so at once
    await b.put('player', { name: 'bee', icon: 'cat', colour: 1 });
    const seen = async () => (await all(a)).players.map((p) => p.player.name).sort();
    assert.deepEqual(await seen(), ['a', 'bee']);
    run('UPDATE players SET hidden = 1 WHERE id = ?', b.id);
    assert.deepEqual(await seen(), ['', 'a']);
    assert.equal(times('rank() OVER'), 2);
    // today is made again sooner than the others
    later(6);
    await all(a);
    assert.equal(times('rank() OVER'), 3);
  });

  test('reads each result once for 7 and 30 days', async () => {
    const a = await someone('a');
    await finish(a, 3);
    asked.length = 0;
    await a.get('board', classic);
    const made = asked.filter((sql) => sql.includes('rank() OVER'));
    const own = asked.filter((sql) => sql.includes('INDEXED BY results_account'));
    assert.deepEqual([made.length, own.length], [1, 1]); // (today was made with the result)
    for (const sql of [...made, ...own]) {
      const plan = env.DB.raw.prepare(`EXPLAIN QUERY PLAN ${sql}`).all().map((r) => r.detail);
      assert.equal(plan.filter((d) => /\b(SEARCH|SCAN) r\b/.test(d)).length, 1, plan.join('\n'));
      const results = plan.findIndex((d) => /SEARCH r USING (PRIMARY KEY|INDEX)/.test(d));
      assert.ok(results >= 0 && results < plan.findIndex((d) => d.startsWith('SCAN s ')), plan.join('\n'));
    }
  });

  test('drops what is kept when an account is deleted', async () => {
    const [a, b] = await Promise.all(['a', 'b'].map((n) => someone(n)));
    await finish(a, 3);
    await finish(b, 4);
    later(6);
    assert.equal((await board(a)).of, 2);
    assert.equal((await b.delete('account')).status, 200);
    assert.equal(env.DB.raw.prepare('SELECT count(*) n FROM snapshots').get().n, 0);
    assert.equal((await board(a)).of, 1);
  });
});

/** `n` who finished the daily of today, with the score `at(i)`; put in directly. */
function strangers(n, at) {
  for (let i = 0; i < n; i++) {
    const account = `s${String(i).padStart(4, '0')}`;
    run('INSERT INTO accounts (id, google, created) VALUES (?, ?, 0)', account, account);
    run('INSERT INTO players (account, id, name) VALUES (?, ?, ?)', account, `id${account}`, account);
    run("INSERT INTO results VALUES ('en', 'classic', ?, ?, ?, ?, 0, 10, 0, '{}')", today, account, at(i), i % 101);
  }
}

describe('with a great many players', () => {
  test('a leaderboard has a hundred lines, you and all your friends', async () => {
    strangers(350, () => 3);
    const [a, b, c] = await Promise.all(['a', 'b', 'c'].map((n) => someone(n)));
    await befriend(a, b);
    await finish(a, 5);
    await finish(b, 6);
    for (const wait of [0, 6]) {
      later(wait);
      asked.length = 0;
      for (const days of ['1', '7']) {
        const { of, rows } = await board(a, days);
        assert.equal(of, 352);
        assert.equal(rows.length, 102);
        // (equals in the same order each time)
        assert.deepEqual(rows[99].player.name, 's0099');
        assert.ok(rows.slice(0, 100).every((r) => r.place === 1));
        assert.deepEqual(
          rows.slice(100).map((r) => [r.player.name, r.place]),
          [['a', 351], ['b', 352]],
        );
      }
      // (the lines, yours and your friends' are one query)
      assert.equal(times('theirs.state AS theirs'), 2);
    }
    // (one of the first is not there twice)
    await befriend(a, c);
    await finish(c, 1);
    const { rows } = await board(a);
    assert.deepEqual([rows.length, rows[0].player.name, rows[1].place], [103, 'c', 2]);
  });

  test('a result goes with the numbers of some that stand for all', async () => {
    // (the first by account are the best: two in ten solved it in 2, one did not)
    strangers(1000, (i) => (i < 200 ? 2 : i < 900 ? 4 : null));
    const a = await someone('a');
    const { place, of, everyone } = await a.post('results', went(3));
    assert.deepEqual([place, of], [201, 1001]);
    assert.ok(everyone.length >= 199 && everyone.length <= 200);
    const share = (score) => everyone.filter((r) => r[0] === score).length / everyone.length;
    for (const [score, part] of [[2, 0.2], [4, 0.7], [null, 0.1]]) {
      assert.ok(Math.abs(share(score) - part) < 0.02, `${score}: ${share(score)}`);
    }
    assert.ok(everyone.every((r) => r.length === 4));
  });
});

describe('the counts of everyone', () => {
  test('of the today tab have your own daily at once, and once', async () => {
    const all = await Promise.all(['a', 'b', 'c', 'd', 'e', 'f'].map((n) => someone(n)));
    const at = Date.now();
    const body = { at, lang: 'en', mode: 'classic', won: true, v: 6, daily: today, guesses: [[0, 0, 'crane', 80, 10, 20, 100, 1]] };
    const play = (p) => p.post('games', { games: [{ id: `${at}|en|classic|w`, body }] });
    const [a, b] = all;
    await befriend(a, b);
    for (const p of all.slice(2)) await play(p);
    const count = async () => {
      const t = await a.get('today', { lang: 'en', day: today });
      return [t.players, t.dailies.classic.done, t.dailies.classic.friends];
    };
    assert.deepEqual(await count(), [undefined, undefined, 0]);
    await play(a);
    assert.deepEqual(await count(), [5, 5, 0]);
    await play(b);
    assert.deepEqual(await count(), [6, 6, 1]);
    later(11);
    assert.deepEqual(await count(), [6, 6, 1]);
  });

  test('of the today tab are kept, and a friend is counted at once', async () => {
    const [a, b] = await Promise.all(['a', 'b'].map((n) => someone(n)));
    await befriend(a, b);
    const day = { lang: 'en', day: today };
    assert.deepEqual((await a.get('today', day)).dailies, {});
    const at = Date.now();
    const body = { at, lang: 'en', mode: 'classic', won: true, v: 6, daily: today, guesses: [[0, 0, 'crane', 80, 10, 20, 100, 1]] };
    assert.equal((await b.post('games', { games: [{ id: `${at}|en|classic|w`, body }] })).status, 200);
    asked.length = 0;
    assert.deepEqual((await a.get('today', day)).dailies, { classic: { friends: 1 } });
    assert.equal(times('FROM plays WHERE day = ?'), 0);
    later(11);
    await a.get('today', day);
    assert.equal(times('FROM plays WHERE day = ?'), 1);
  });

  test('of achievements, playstyles and trends are asked for once', async () => {
    const [a, b] = await Promise.all(['a', 'b'].map((n) => someone(n)));
    for (const p of [a, b, a, b]) {
      assert.equal((await p.get('medals', { lang: 'en' })).status, 200);
      assert.equal((await p.get('styles', { lang: 'en', mode: 'classic' })).status, 200);
      assert.equal((await p.get('trends', { from: today, day: today })).status, 200);
    }
    assert.equal(times('SELECT count(*) AS n FROM (SELECT DISTINCT account FROM plays'), 1);
    // (everyone's and the friends' are the same query but for whose)
    assert.equal(times('row_number() OVER'), 4 + 1);
    assert.equal(times('WITH own AS'), 4 + 1);
  });

  test('are worked out for each request when nothing says how long to keep them', async () => {
    env.WINDOWS = '';
    const [a, b] = await Promise.all(['a', 'b'].map((n) => someone(n)));
    await finish(a, 4);
    await finish(b, 2);
    assert.deepEqual(names(await board(a)), ['b', 'a']);
    assert.equal(env.DB.raw.prepare('SELECT count(*) n FROM snapshots').get().n, 0);
  });

  test('places a player after a friend who finished since, as the leaderboard does', async () => {
    const [a, b, c] = await Promise.all(['a', 'b', 'c'].map((n) => someone(n)));
    await befriend(a, b);
    await finish(a, 5);
    assert.deepEqual([(await board(a)).of], [1]); // (kept from here on)
    await finish(b, 2);
    await finish(c, 1); // (not a friend: counted when it is made again)
    const after = await a.get('results', classic);
    assert.deepEqual([after.place, after.of], [2, 2]);
    assert.deepEqual(after.friends.map((f) => f.score), [2]);
    const shown = await board(a);
    assert.deepEqual([shown.of, names(shown)], [2, ['b', 'a']]);
    later(6);
    const made = await a.get('results', classic);
    assert.deepEqual([made.place, made.of], [3, 3]);
  });
});

describe('what is kept, while one request makes it again', () => {
  const key = 'k';
  const kept = () => env.DB.raw.prepare('SELECT made, claimed, body FROM snapshots').get();

  test('is the old answer for the others, and is not new to them after', async () => {
    let n = 0;
    assert.equal(await shared(env, key, 5, async () => ++n), 1);
    later(6);
    let meanwhile;
    const made = kept().made;
    // (another worker, with nothing in memory)
    const other = { ...env, DB: { ...env.DB } };
    const again = await shared(env, key, 5, async () => {
      meanwhile = await shared(other, key, 5, async () => ++n);
      assert.equal(kept().made, made);
      return ++n;
    });
    assert.deepEqual([meanwhile, again, n], [1, 2, 2]);
    assert.equal(kept().claimed, 0);
    // (the other has not kept the old one as new)
    assert.equal(await shared(other, key, 5, async () => ++n), 2);
    assert.equal(n, 2);
  });

  test('is made by the next request when the making failed', async () => {
    assert.equal(await shared(env, key, 5, async () => 1), 1);
    later(6);
    await assert.rejects(shared(env, key, 5, async () => Promise.reject(new Error('no'))));
    assert.deepEqual([kept().claimed, kept().body], [0, '1']);
    assert.equal(await shared(env, key, 5, async () => 2), 2);
  });

  test('is anyone\'s to make when a claim was left behind', async () => {
    assert.equal(await shared(env, key, 5, async () => 1), 1);
    later(6);
    run('UPDATE snapshots SET claimed = ?', Date.now());
    assert.equal(await shared(env, key, 5, async () => 2), 1);
    later(2);
    assert.equal(await shared(env, key, 5, async () => 2), 2);
  });
});
