import assert from 'node:assert/strict';
import { beforeEach, describe, mock, test } from 'node:test';

import { LATE, LiveVersus } from '../src/live.js';
import { played, SHARED } from '../src/players.js';
import { database } from './d1.js';

// ---- the parts of a Durable Object that it uses

class Socket {
  told = [];
  closed = null;
  send(text) {
    if (this.closed) throw new TypeError('closed');
    this.told.push(JSON.parse(text));
  }
  close(code) {
    this.closed = code;
  }
  serializeAttachment(v) {
    this.attachment = structuredClone(v);
  }
  deserializeAttachment() {
    return this.attachment;
  }
}

function context() {
  const kept = new Map();
  let sockets = [];
  return {
    kept,
    drop: (socket) => (sockets = sockets.filter((s) => s.socket !== socket)),
    acceptWebSocket: (socket, tags) => sockets.push({ socket, tags }),
    getWebSockets: (tag) =>
      sockets.filter((s) => !tag || s.tags.includes(tag)).map((s) => s.socket),
    storage: {
      get: async (k) => structuredClone(kept.get(k)),
      put: async (k, v) => void kept.set(k, structuredClone(v)),
      setAlarm: async (at) => void kept.set('alarm', at),
      deleteAll: async () => kept.clear(),
    },
  };
}

let env, ctx, live, now;
beforeEach(() => {
  now = 1_800_000_000_000;
  mock.method(Date, 'now', () => now);
  env = { DB: database() };
  ctx = context();
  live = new LiveVersus(ctx, env);
  for (const id of ['ana', 'bo']) {
    env.DB.raw.prepare('INSERT INTO accounts (id, google, created) VALUES (?, ?, 0)').run(id, id);
  }
});

const refuse = (status, code) => {
  throw Object.assign(new Error(code), { status });
};
const ask = (at, account, body) => played[at]({ account, body, env, refuse });
const word = { lang: 'en', mode: 'classic', puzzle: 'w=abc' };
const went = { score: 3, skill: 80, luck: 1, risk: 2, game: { g: ['crane'] } };

async function match() {
  const { id: bo } = await ask('GET /v1/player', 'bo', {});
  return (await ask('POST /v1/versus', 'ana', { ...word, live: true, with: [bo] })).id;
}
async function connect(account, id) {
  const socket = new Socket();
  const { ends } = env.DB.raw.prepare('SELECT ends FROM matches WHERE id = ?').get(id);
  await live.join(socket, account, id, ends);
  return socket;
}
const say = (socket, value) => live.webSocketMessage(socket, JSON.stringify(value));

describe('a live versus', () => {
  test('starts for both at one moment, when both are there', async () => {
    const id = await match();
    const ana = await connect('ana', id);
    assert.equal(ana.told[0].starts, null);
    assert.equal(ana.told[0].them.here, false);
    assert.equal((await ask('GET /v1/versus', 'ana', { id })).starts, null);
    await assert.rejects(ask('POST /v1/versus/result', 'ana', { id, ...went }), {
      message: 'not_started',
    });

    now += 20_000;
    const bo = await connect('bo', id);
    const starts = now + 3_000;
    assert.equal(bo.told[0].starts, starts);
    assert.equal(bo.told[0].them.here, true);
    assert.deepEqual(ana.told.slice(1), [
      { them: { here: true } },
      { now, starts, ends: starts + SHARED.liveMinutes * 60_000 },
    ]);
    const versus = await ask('GET /v1/versus', 'ana', { id });
    assert.equal(versus.starts, starts);
    assert.equal(versus.ends, starts + SHARED.liveMinutes * 60_000 + LATE);
  });

  test('shows the other one the colours as they come, and never a letter', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    await say(ana, { row: 'gyxxg', n: 0 }); // (before the start)
    now += 3_000;
    bo.told = [];
    await say(ana, { typed: 2 });
    await say(ana, { row: 'crane', n: 0 });
    await say(ana, { row: 'gyxxg', n: 0 });
    await say(ana, { row: 'gyxxg', n: 0 }); // (sent again after a lost connection)
    await say(ana, { row: 'ggggg', n: 5 });
    await live.webSocketMessage(ana, 'crane');
    await say(ana, null);
    await say(ana, { row: 'ggggg', n: 1 });
    await say(ana, { done: true });
    await say(ana, { typed: 1 });
    assert.deepEqual(bo.told, [
      { them: { typed: 2 } },
      { them: { rows: ['gyxxg'], typed: 0 } },
      { them: { rows: ['gyxxg', 'ggggg'], typed: 0 } },
      { them: { done: true } },
    ]);
  });

  test('gives the guesses only to a player whose own result is in', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    now += 3_000;
    const letters = (s) => /crane|slate|moist/.test(JSON.stringify(s.told));
    await say(ana, { row: 'gyxxg', word: 'crane', n: 0 });
    await say(ana, { row: 'xxxxx', word: 'moist', n: 1 });
    assert.deepEqual(bo.told.at(-1), { them: { rows: ['gyxxg', 'xxxxx'], typed: 0 } });
    // an app that only says it is done learns nothing, now or on a new line
    await say(bo, { done: true });
    await say(ana, { row: 'xxxxg', word: 'slate', n: 2 });
    const again = await connect('bo', id);
    assert.equal(letters(bo) || letters(again), false);

    await ask('POST /v1/versus/result', 'bo', { id, ...went });
    const back = await connect('bo', id);
    assert.deepEqual(back.told[0].them.words, ['crane', 'moist', 'slate']);
    assert.equal(back.told[0].you.words, undefined);
  });

  test('shows a player who is done the rows of the other as they come', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    now += 3_000;
    await say(ana, { row: 'gyxxg', word: 'crane', n: 0 });
    await ask('POST /v1/versus/result', 'bo', { id, ...went });
    bo.told = [];
    await say(bo, { done: true });
    await say(ana, { row: 'xxxxx', n: 1 }); // (an older app)
    await say(ana, { row: 'xxxxg', word: 'x'.repeat(41), n: 2 });
    assert.deepEqual(bo.told, [
      { them: { words: ['crane'] } },
      { them: { rows: ['gyxxg', 'xxxxx'], words: ['crane', ''], typed: 0 } },
      { them: { rows: ['gyxxg', 'xxxxx', 'xxxxg'], words: ['crane', '', ''], typed: 0 } },
    ]);
    assert.deepEqual(ana.told.at(-1), { them: { done: true } });
  });

  test('keeps the rows of a player who left', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    now += 3_000;
    await say(ana, { row: 'gyxxg', word: 'crane', n: 0 });
    await say(bo, { row: 'gyxxg', n: 0 }); // (an older app tells no guess)
    ctx.drop(ana);
    now = ctx.kept.get('alarm');
    await live.alarm();
    const { over, players } = await ask('GET /v1/versus', 'bo', { id });
    assert.equal(over, true);
    assert.equal(players[0].done, false);
    assert.equal(players[1].done, true);
    assert.equal(players[1].score, null);
    assert.deepEqual(players[1].game, { g: ['crane'] });
  });

  test('carries on after a lost connection, and the clock does not wait', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    now += 60_000;
    await say(ana, { row: 'gyxxg', n: 0 });
    ctx.drop(ana);
    live.webSocketClose(ana);
    assert.deepEqual(bo.told.at(-1), { them: { here: false } });
    await say(bo, { row: 'xxxxx', n: 0 });
    now += 60_000;
    live = new LiveVersus(ctx, env); // (the object slept meanwhile)
    const back = await connect('ana', id);
    assert.deepEqual(back.told, [
      {
        now,
        starts: bo.told[0].starts,
        ends: bo.told[0].ends,
        you: { rows: ['gyxxg'], done: false },
        them: { rows: ['xxxxx'], done: false, typed: 0, here: true },
      },
    ]);
    assert.deepEqual(bo.told.at(-1), { them: { here: true } });
  });

  test('is on one device at a time', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    await connect('ana', id);
    assert.equal(ana.closed, 4000);
    bo.told = [];
    live.webSocketClose(ana);
    assert.deepEqual(bo.told, []); // (still here, on the other device)
  });

  test('ends on time, and who was not done has not solved it', async () => {
    const id = await match();
    const [ana, bo] = [await connect('ana', id), await connect('bo', id)];
    const { id: boId } = await ask('GET /v1/player', 'bo', {});
    await ask('POST /v1/friends', 'ana', { id: boId });
    const { id: anaId } = await ask('GET /v1/player', 'ana', {});
    await ask('POST /v1/friends', 'bo', { id: anaId });
    now += 100_000;
    await ask('POST /v1/versus/result', 'ana', { id, ...went });
    const day = '2027-01-15';
    assert.equal((await ask('GET /v1/friends', 'ana', { day })).friends[0].wins, 0);

    now = ctx.kept.get('alarm');
    await live.alarm();
    assert.deepEqual([ana, bo].map((s) => [s.told.at(-1), s.closed]), [
      [{ over: true }, 1000],
      [{ over: true }, 1000],
    ]);
    assert.equal(ctx.kept.size, 0);
    await assert.rejects(ask('POST /v1/versus/result', 'bo', { id, ...went }), { message: 'over' });
    const { over, players } = await ask('GET /v1/versus', 'bo', { id });
    assert.equal(over, true);
    assert.equal(players[1].score, 3);
    assert.equal((await ask('GET /v1/friends', 'ana', { day })).friends[0].wins, 1);
    assert.equal((await ask('GET /v1/friends', 'bo', { day })).friends[0].losses, 1);
  });

  test('keeps nothing when the other one never comes', async () => {
    const id = await match();
    const { ends } = await ask('GET /v1/versus', 'ana', { id });
    const first = await connect('ana', id);
    assert.equal(ctx.kept.get('alarm'), ends);
    ctx.drop(first);
    now += 60_000;
    const ana = await connect('ana', id); // (coming back does not make it longer)
    assert.equal(ctx.kept.get('alarm'), ends);
    now = ends;
    await live.alarm();
    assert.deepEqual([ana.told.at(-1), ana.closed], [{ over: true }, 1000]);
    assert.equal(ctx.kept.size, 0);
  });

  test('waits no longer once both are there', async () => {
    const id = await match();
    await connect('ana', id);
    const waits = ctx.kept.get('alarm');
    const bo = await connect('bo', id);
    const ends = bo.told[0].ends + LATE;
    assert.notEqual(ends, waits);
    assert.equal(ctx.kept.get('alarm'), ends);
    await connect('ana', id); // (a lost connection leaves the end as it is)
    assert.equal(ctx.kept.get('alarm'), ends);
  });

  test('is for two, and goes when they never both came', async () => {
    const id = await match();
    env.DB.raw.prepare("INSERT INTO accounts (id, google, created) VALUES ('cy', 'cy', 0)").run();
    await assert.rejects(ask('POST /v1/versus/join', 'cy', { id }), { message: 'full' });
    assert.equal((await ask('GET /v1/versus', 'bo', {})).versus.length, 1);
    now += SHARED.liveWaits * 60_000;
    assert.equal((await ask('GET /v1/versus', 'bo', {})).versus.length, 0);
  });
});
