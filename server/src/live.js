// A live versus: two players on one puzzle at the same moment, each seeing the
// other's colours as they come. One of these objects (a Durable Object) runs
// for each game. It keeps the clock and passes on what each one does; how the
// game went is sent like any other (`POST /v1/versus/result`).
//
// A player says, as JSON:
//   {"typed": 3}               tiles filled in the row being typed
//   {"row": "gyxxg", "n": 0}   the colours of row n; sent again, it changes nothing
//   {"done": true}             finished, and the result is sent
// and is told:
//   {"now", "starts", "ends", "you": {rows, done}, "them": {rows, typed, done, here}}
//     on every connection, so one that was lost carries on where it was
//   {"starts", "ends", "now"}  both are here
//   {"them": {…}}              what changed for the other one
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
    game.players[account] ??= { rows: [], done: false };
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
    const them = Object.entries(game.players).find(([id]) => id !== account);
    send(socket, {
      now,
      starts,
      ends,
      you: game.players[account],
      them: them
        ? { ...them[1], typed: this.typed[them[0]] ?? 0, here: this.others(account).length > 0 }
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
      me.rows.push(said.row);
      this.typed[account] = 0;
      await this.ctx.storage.put('game', game);
      this.tell(account, { them: { rows: me.rows, typed: 0 } });
    } else if (said?.done === true) {
      me.done = true;
      await this.ctx.storage.put('game', game);
      this.tell(account, { them: { done: true } });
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

  /** The time is up, to play or to wait: nothing of the game stays here. */
  async alarm() {
    for (const socket of this.ctx.getWebSockets()) {
      send(socket, { over: true });
      socket.close(1000, 'over');
    }
    await this.ctx.storage.deleteAll();
  }

  async game() {
    return (
      (await this.ctx.storage.get('game')) ?? { match: null, starts: null, ends: null, players: {} }
    );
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
