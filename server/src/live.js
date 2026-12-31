// A live versus: two players on one puzzle at the same moment, each seeing the
// other's colours as they come. One of these objects (a Durable Object) runs
// for each game. It keeps the clock and passes on what each one does; how the
// game went is sent like any other (`POST /v1/versus/result`).
//
// A player says, as JSON:
//   {"typed": 3}               tiles filled in the row being typed
//   {"row": "gyxxg", "word": "crane", "n": 0}
//     the colours of row n and its guess; sent again, it changes nothing. An app
//     older than this leaves the guess out
//   {"done": true}             finished, and the result is sent
// and is told:
//   {"now", "starts", "ends", "you": {rows, done}, "them": {rows, typed, done, here}}
//     on every connection, so one that was lost carries on where it was
//   {"starts", "ends", "now"}  both are here
//   {"them": {…}}              what changed for the other one
//     with "words", their guesses, only to a player whose own result the server has
//   {"over": true}             the time is up, to play or to wait for the other
// "ping" is answered with "pong".

import { SHARED, versusOf } from './players.js';

const COUNTDOWN = 3_000;

/**
 * Connects a player to a live versus they are in. A browser cannot send headers
 * with a WebSocket, so the token comes as its second protocol: never in the
 * address, which could end up in a log.
 */
export async function openLive({ account, id, request, env, refuse }) {
  if (request.headers.get('upgrade') !== 'websocket') refuse(426, 'not_a_websocket');
  const versus = await versusOf(account, id, env, refuse);
  if (!versus.live || versus.puzzle === undefined) refuse(409, 'not_in_it');
  if (versus.over) refuse(409, 'over');
  return env.LIVE.get(env.LIVE.idFromName(id)).fetch(
    new Request('https://live/', {
      headers: { upgrade: 'websocket', 'x-account': account, 'x-match': id, 'x-ends': versus.ends },
    }),
  );
}

export const LATE = 5_000; // for a result sent in the last second to arrive
const ROWS = 60; // (a mode with no limit of tries)
const WORD = 40; // the letters of a guess, at most

export class LiveVersus {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    this.typed = {}; // (not kept: the next key sends it again)
    if (globalThis.WebSocketRequestResponsePair) {
      ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'));
    }
  }

  /** Only the server's own code gets here, with a player it has checked. */
  async fetch(request) {
    const { 0: client, 1: server } = new WebSocketPair();
    await this.join(
      server,
      request.headers.get('x-account'),
      request.headers.get('x-match'),
      Number(request.headers.get('x-ends')),
    );
    return new Response(null, {
      status: 101,
      webSocket: client,
      headers: { 'sec-websocket-protocol': 'lexodle' },
    });
  }

  /** [waits]: until when the match waits for both to come. */
  async join(socket, account, match, waits) {
    // (one device at a time: the newest)
    for (const old of this.ctx.getWebSockets(account)) old.close(4000, 'elsewhere');
    this.ctx.acceptWebSocket(socket, [account]);
    socket.serializeAttachment({ account });

    const game = await this.game();
    game.match = match;
    game.players[account] ??= { rows: [], words: [], done: false };
    await this.reads(game, account);
    const both = Object.keys(game.players).length === 2 && this.others(account).length > 0;
    const starting = game.starts === null && both;
    if (starting) {
      game.starts = Date.now() + COUNTDOWN;
      game.ends = game.starts + SHARED.liveMinutes * 60_000;
    }
    // (when nobody else comes, the alarm clears what is kept here too)
    await this.ctx.storage.setAlarm(game.starts === null ? waits : game.ends + LATE);
    await this.ctx.storage.put('game', game);
    const { starts, ends } = game;
    // (told again if it failed the first time: a player who connects tries it)
    if (starts !== null && !(await this.ctx.storage.get('told'))) {
      await this.env.DB.prepare('UPDATE matches SET starts = ?, ends = ? WHERE id = ?')
        .bind(starts, ends + LATE, match)
        .run();
      await this.ctx.storage.put('told', true);
    }

    const now = Date.now();
    const me = game.players[account];
    const other = Object.keys(game.players).find((id) => id !== account);
    const them = game.players[other];
    send(socket, {
      now,
      starts,
      ends,
      you: { rows: me.rows, done: me.done },
      them: them
        ? {
            rows: them.rows,
            ...(me.reads && { words: them.words }),
            typed: this.typed[other] ?? 0,
            done: them.done,
            here: this.others(account).length > 0,
          }
        : { rows: [], typed: 0, done: false, here: false },
    });
    this.tell(account, { them: { here: true } });
    if (starting) this.tell(account, { now, starts, ends });
  }

  async webSocketMessage(socket, text) {
    let said;
    try {
      said = JSON.parse(text);
    } catch {
      return; // (nothing a player's app sends)
    }
    const { account } = socket.deserializeAttachment();
    const game = await this.game();
    const now = Date.now();
    if (game.starts === null || now < game.starts || now > game.ends + LATE) return;
    const me = game.players[account];
    if (!me || me.done) return;

    if (Number.isInteger(said?.typed) && said.typed >= 0 && said.typed <= ROWS) {
      this.typed[account] = said.typed;
      this.tell(account, { them: { typed: said.typed } });
    } else if (typeof said?.row === 'string') {
      const next = said.n === me.rows.length && me.rows.length < ROWS;
      // (colours only: g, y, x and - for a tile, | between boards)
      if (!next || !/^[gyx|-]{1,60}$/.test(said.row)) return;
      const { word } = said;
      me.rows.push(said.row);
      me.words.push(typeof word === 'string' && word.length <= WORD ? word : '');
      this.typed[account] = 0;
      await this.ctx.storage.put('game', game);
      const other = Object.keys(game.players).find((id) => id !== account);
      const reads = game.players[other]?.reads;
      this.tell(account, {
        them: { rows: me.rows, ...(reads && { words: me.words }), typed: 0 },
      });
    } else if (said?.done === true) {
      me.done = true;
      await this.reads(game, account);
      await this.ctx.storage.put('game', game);
      this.tell(account, { them: { done: true } });
      const other = Object.keys(game.players).find((id) => id !== account);
      if (me.reads && other) send(socket, { them: { words: game.players[other].words } });
    }
  }

  webSocketClose(socket) {
    const { account } = socket.deserializeAttachment();
    const left = this.ctx.getWebSockets(account).filter((s) => s !== socket);
    if (left.length === 0) this.tell(account, { them: { here: false } });
  }

  webSocketError(socket) {
    this.webSocketClose(socket);
  }

  /**
   * Whether [account] may read the other's guesses: once the server has how
   * their own game went, which nothing can change after. What an app says of
   * itself is not enough.
   */
  async reads(game, account) {
    const me = game.players[account];
    if (!me.done || me.reads) return;
    const kept = await this.env.DB.prepare(
      'SELECT 1 FROM match_players WHERE match = ? AND account = ? AND done IS NOT NULL',
    )
      .bind(game.match, account)
      .first();
    if (kept) me.reads = true;
  }

  /** The time is up, to play or to wait: nothing of the game stays here. */
  async alarm() {
    const { match, starts, ends, players } = await this.game();
    // who left in the middle has not solved it: their guesses are kept, for the
    // other one to see (not those of an app that never told them)
    for (const [account, { words }] of starts === null ? [] : Object.entries(players)) {
      if (words.length === 0 || words.includes('')) continue;
      await this.env.DB.prepare(
        'UPDATE match_players SET done = ?, game = ? WHERE match = ? AND account = ? AND done IS NULL',
      )
        .bind(ends, JSON.stringify({ g: words }), match, account)
        .run();
    }
    for (const socket of this.ctx.getWebSockets()) {
      send(socket, { over: true });
      socket.close(1000, 'over');
    }
    await this.ctx.storage.deleteAll();
  }

  async game() {
    const game = (await this.ctx.storage.get('game')) ?? {
      match: null,
      starts: null,
      ends: null,
      players: {},
    };
    // (a game begun before guesses were told has none)
    for (const p of Object.values(game.players)) p.words ??= p.rows.map(() => '');
    return game;
  }

  others(account) {
    return this.ctx
      .getWebSockets()
      .filter((s) => s.deserializeAttachment()?.account !== account);
  }

  tell(account, value) {
    for (const socket of this.others(account)) send(socket, value);
  }
}

function send(socket, value) {
  try {
    socket.send(JSON.stringify(value));
  } catch {
    // (it is closing: the player connects again and is told all of it)
  }
}
