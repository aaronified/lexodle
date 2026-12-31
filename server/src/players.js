// What players share with each other: their profile, results of dailies,
// leaderboards, friends and versus games. See ../README.md.
//
// Each address is `({ account, body, env, refuse }) => answer`, for a player who
// is signed in. `body` is the JSON sent, or the query of a GET.

import { isAdult } from './adult.js';
import { STYLE } from './stats.js';

const DAY = 86_400_000;
const HOUR = 3_600_000;
const MINUTE = 60_000;

export const SHARED = {
  name: 16, // characters, as in the app (profileNameMax)
  lateDays: 2, // a daily played with no connection can still be sent
  found: 20, // players a search gives
  crowd: 200, // players whose numbers go with a result
  board: 100, // lines of a leaderboard, besides yours and your friends'
  friends: 100, // friends and people asked, together
  versusDays: 7,
  versusPlayers: 10,
  liveMinutes: 5,
  liveWaits: 60, // minutes for both to come
  versusOpen: 50, // versus games a player can be in and still start one
  versusListed: 50,
  puzzle: 1000, // characters
  game: 4000, // characters
};

export const played = {
  'GET /v1/player': ({ account, env }) => player(account, env),
  'PUT /v1/player': putPlayer,
  'GET /v1/players': findPlayers,
  'GET /v1/results': getResult,
  'POST /v1/results': putResult,
  'GET /v1/board': board,
  'GET /v1/friends': getFriends,
  'GET /v1/friends/day': friendDay,
  'POST /v1/friends': askFriend,
  'DELETE /v1/friends': removeFriend,
  'POST /v1/friends/accept': acceptFriend,
  'POST /v1/friends/block': blockFriend,
  'GET /v1/versus': getVersus,
  'POST /v1/versus': startVersus,
  'DELETE /v1/versus': leaveVersus,
  'POST /v1/versus/join': joinVersus,
  'POST /v1/versus/result': finishVersus,
};

// ---- the profile others see

/** The player's own profile, made with an ID of its own the first time. */
async function player(account, env) {
  const get = env.DB.prepare(
    'SELECT id, name, icon, colour, named FROM players WHERE account = ?',
  ).bind(account);
  let row = await get.first();
  while (!row) {
    // (nothing is made when the ID is someone's already: then it tries another)
    await env.DB.prepare('INSERT INTO players (account, id) VALUES (?, ?) ON CONFLICT DO NOTHING')
      .bind(account, code(8))
      .run();
    row = await get.first();
  }
  return { ...row, named: row.named === 1 };
}

async function putPlayer({ account, body, env, refuse }) {
  const { name, icon, colour, named } = body;
  const good =
    typeof name === 'string' &&
    name.length <= 200 &&
    typeof icon === 'string' &&
    /^[a-z0-9-]{1,40}$/.test(icon) &&
    whole(colour, 0, 99) &&
    typeof named === 'boolean';
  if (!good) refuse(400, 'bad_player');
  await player(account, env);
  await env.DB.prepare(
    'UPDATE players SET name = ?, search = ?, icon = ?, colour = ?, named = ? WHERE account = ?',
  )
    .bind(clean(name), simple(clean(name)), icon, colour, +named, account)
    .run();
  return player(account, env);
}

/** A name with nothing in it that is not seen, and no longer than the app's. */
const clean = (name) =>
  [...name.normalize('NFC').replace(/\p{C}/gu, '').replace(/\s+/gu, ' ').trim()]
    .slice(0, SHARED.name)
    .join('')
    .trim();

/** A name as it is searched: small letters, with no accents. */
const simple = (name) => name.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase();

/** An ID as it is kept, from one typed or pasted (`#7KQ4-M2XD`). */
const plainId = (id) => String(id ?? '').toLowerCase().replace(/[^a-z0-9]/g, '');

/**
 * Players by the start of their name, or by their whole ID. A name is found
 * when its player shows it, or is a friend; an ID always, though it does not
 * give the name of one who hides it. Neither finds a player when one of the two
 * blocked the other.
 */
async function findPlayers({ account, body, env, refuse }) {
  const text = simple(clean(String(body.q ?? '')));
  if ([...text].length < 2) refuse(400, 'too_short');
  const { results } = await env.DB.prepare(
    `SELECT p.account, ${FACE} FROM players p
     LEFT JOIN friends mine ON mine.account = ?1 AND mine.other = p.account
     LEFT JOIN friends theirs ON theirs.account = p.account AND theirs.other = ?1
     WHERE p.account <> ?1 AND mine.state IS NOT 'blocked' AND theirs.state IS NOT 'blocked'
       AND (p.id = ?2 OR (p.search >= ?3 AND p.search < ?3 || char(0x10FFFF)
         AND ((p.named AND NOT p.hidden) OR mine.state = 'friend')))
     ORDER BY p.id <> ?2, mine.state IS NOT 'friend', p.search, p.id LIMIT ?4`,
  )
    .bind(account, plainId(body.q), text, SHARED.found)
    .all();
  return { players: results.map((r) => ({ id: r.id, ...face(r, account) })) };
}

/**
 * The columns of [face], for the player `account` as player ?1 sees them:
 * what each of the two made of the other decides it.
 */
const FACE = `p.id, p.name, p.icon, p.colour, p.named AND NOT p.hidden AS shows,
  mine.state AS mine, theirs.state AS theirs`;
const faceOf = (account) => `
  LEFT JOIN players p ON p.account = ${account}
  LEFT JOIN friends mine ON mine.account = ?1 AND mine.other = ${account}
  LEFT JOIN friends theirs ON theirs.account = ${account} AND theirs.other = ?1`;

/**
 * A player as another sees them. The name, icon and colour are given only to
 * the player, their friends and, when the player shows the name, to everyone
 * neither of the two has blocked.
 */
function face(row, me) {
  const you = row.account === me;
  const friend = row.mine === 'friend';
  const blocked = row.mine === 'blocked' || row.theirs === 'blocked';
  if (!you && !friend && (!row.shows || blocked)) return {};
  return known(row, { ...(you && { you }), ...(friend && { friend }) });
}

const known = ({ id, name, icon, colour }, more) => ({ id, name, icon, colour, ...more });

// ---- dailies

/** Best first: the fewest tries, or in blitz the most words; not solved last. */
const order = (mode, score) => `ifnull(${mode === 'blitz' ? '-' : ''}${score}, 1000)`;

/** Keeps how a daily went, the first time it is sent, and answers as a GET does. */
async function putResult({ account, body, env, refuse }) {
  const { lang, mode, day } = daily(body, refuse);
  const numbers = outcome(body, refuse);
  if (typeof body.hinted !== 'boolean') refuse(400, 'bad_result');
  // a daily starts at midnight where the player is: up to 14 hours before UTC
  const now = Date.now();
  if (day > date(now + 14 * HOUR) || day < date(now - 12 * HOUR - SHARED.lateDays * DAY)) {
    refuse(400, 'bad_day');
  }
  await player(account, env);
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO results (lang, mode, day, account, score, skill, luck, risk, game, hinted)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING`,
    ).bind(lang, mode, day, account, ...numbers, +body.hinted),
    // the days in a row, back from the latest one
    env.DB.prepare(
      `WITH RECURSIVE run (day, n) AS (
         SELECT max(day), 1 FROM results WHERE account = ?1
         UNION ALL
         SELECT date(day, '-1 day'), n + 1 FROM run WHERE EXISTS (
           SELECT 1 FROM results r WHERE r.account = ?1 AND r.day = date(run.day, '-1 day')))
       UPDATE players SET streak = (SELECT max(n) FROM run), last = (SELECT max(day) FROM run)
       WHERE account = ?1`,
    ).bind(account),
  ]);
  return standing(account, { lang, mode, day }, env, refuse);
}

function getResult({ account, body, env, refuse }) {
  return standing(account, daily(body, refuse), env, refuse);
}

/**
 * How a daily went for the others, for a player who finished it: the place,
 * the numbers of everyone else with no names, and the games of friends.
 */
async function standing(account, { lang, mode, day }, env, refuse) {
  const key = [account, lang, mode, day];
  const where = 'r.lang = ?2 AND r.mode = ?3 AND r.day = ?4';
  const [mine, crowd, friends] = await env.DB.batch([
    env.DB.prepare(
      `SELECT count(*) AS n, count(*) FILTER (WHERE ${order(mode, 'r.score')} < ${order(mode, 'me.score')}) + 1 AS place
       FROM results me JOIN results r ON ${where}
       WHERE me.account = ?1 AND me.lang = ?2 AND me.mode = ?3 AND me.day = ?4`,
    ).bind(...key),
    env.DB.prepare(
      `SELECT r.score, r.skill, r.luck, r.risk FROM results r
       WHERE ${where} AND r.account <> ?1 LIMIT ?5`,
    ).bind(...key, SHARED.crowd),
    env.DB.prepare(
      `SELECT r.*, p.id, p.name, p.icon, p.colour
       FROM friends f
       JOIN results r ON ${where} AND r.account = f.other
       JOIN players p ON p.account = f.other
       WHERE f.account = ?1 AND f.state = 'friend' ORDER BY p.name, p.id`,
    ).bind(...key),
  ]);
  const { n, place } = mine.results[0];
  if (n === 0) refuse(403, 'not_finished');
  return {
    place,
    of: n,
    everyone: crowd.results.map((r) => [r.score, r.skill, r.luck, r.risk]),
    friends: friends.results.map((r) => ({
      player: known(r),
      ...result(r),
      hinted: r.hinted === 1,
      game: JSON.parse(r.game),
    })),
  };
}

const result = ({ score, skill, luck, risk }) => ({ score, skill, luck, risk });

/**
 * The leaderboard of a daily, or of the `days` dailies up to `day`. That of one
 * day is given only to who finished it.
 */
async function board({ account, body, env, refuse }) {
  const { lang, mode, day } = daily(body, refuse);
  if (!['1', '7', '30'].includes(body.days)) refuse(400, 'bad_days');
  const days = Number(body.days);
  const from = date(Date.parse(day) - (days - 1) * DAY);
  const { results } = await env.DB.prepare(
    `WITH sums AS (
       SELECT account, count(score) AS solved, avg(score) AS mean, max(score) AS score,
         avg(skill) AS skill, avg(luck) AS luck, avg(risk) AS risk, max(hinted) AS hinted
       FROM results WHERE lang = ?2 AND mode = ?3 AND day BETWEEN ?4 AND ?5 GROUP BY account
     ), places AS (
       SELECT *, rank() OVER (ORDER BY solved DESC, ${order(mode, 'mean')}) AS place,
         count(*) OVER () AS n
       FROM sums
     )
     SELECT s.*, ${FACE}, (
       -- the playstyle in this mode; a mode with none gives the one played most
       SELECT ${STYLE} FROM styles y WHERE y.account = s.account AND y.lang = ?2
       ORDER BY y.mode = ?3 DESC, y.style IS NULL, y.games DESC LIMIT 1) AS style
     FROM places s ${faceOf('s.account')}
     WHERE s.place <= ?6 OR s.account = ?1 OR mine.state = 'friend'
     ORDER BY s.place, s.account <> ?1, mine.state IS NOT 'friend', p.id LIMIT ?7`,
  )
    .bind(account, lang, mode, from, day, SHARED.board, 2 * SHARED.board + SHARED.friends)
    .all();
  if (days === 1 && !results.some((r) => r.account === account)) refuse(403, 'not_finished');
  return {
    of: results[0]?.n ?? 0,
    rows: results.map((r) => {
      const player = face(r, account);
      return {
        place: r.place,
        player,
        ...(days === 1 ? { score: r.score } : { solved: r.solved, mean: r.mean }),
        skill: r.skill,
        luck: r.luck,
        risk: r.risk,
        ...(r.style && { style: JSON.parse(r.style) }),
        // (a hint is shown to friends only)
        ...(days === 1 && (player.you || player.friend) && { hinted: r.hinted === 1 }),
      };
    }),
  };
}

// ---- friends

/** The friends and how their `day` goes, who asked, who was asked, who is blocked. */
async function getFriends({ account, body, env, refuse }) {
  if (!isDay(body.day)) refuse(400, 'bad_day');
  const [people, versus] = await env.DB.batch([
    env.DB.prepare(
      `SELECT f.state, 1 AS mine, p.*,
         (SELECT count(*) FROM results r WHERE r.account = p.account AND r.day = ?2) AS done,
         (SELECT count(DISTINCT lang || mode) FROM results r
          WHERE r.account = p.account AND r.day BETWEEN ?3 AND ?2) AS plays
       FROM friends f JOIN players p ON p.account = f.other WHERE f.account = ?1
       UNION ALL
       SELECT f.state, 0, p.*, 0, 0
       FROM friends f JOIN players p ON p.account = f.account
       WHERE f.other = ?1 AND f.state = 'asked' AND NOT EXISTS (
         SELECT 1 FROM friends b WHERE b.account = ?1 AND b.other = f.account AND b.state = 'blocked')
       ORDER BY name, id`,
    ).bind(account, body.day, date(Date.parse(body.day) - 6 * DAY)),
    // (a versus counts between two who both finished it, and a live one also
    // when the time was up before they did)
    env.DB.prepare(
      `SELECT them.account,
         ${versusOrder('me')} AS mine, ${versusOrder('them')} AS theirs
       FROM match_players me
       JOIN matches m ON m.id = me.match
       JOIN match_players them ON them.match = me.match
       JOIN friends f ON f.account = ?1 AND f.other = them.account AND f.state = 'friend'
       WHERE me.account = ?1 AND ((me.done IS NOT NULL AND them.done IS NOT NULL)
         OR (m.live AND m.starts IS NOT NULL AND m.ends <= ?2))`,
    ).bind(account, Date.now()),
  ]);
  const yesterday = date(Date.parse(body.day) - DAY);
  const answer = { friends: [], requests: [], asked: [], blocked: [] };
  for (const p of people.results) {
    if (!p.mine) {
      answer.requests.push(known(p));
    } else if (p.state === 'friend') {
      const against = versus.results.filter((v) => v.account === p.account);
      answer.friends.push({
        ...known(p),
        done: p.done, // dailies on that day, of those played in the week to it
        plays: p.plays,
        streak: p.last >= yesterday ? p.streak : 0,
        // as the player who asks sees them
        wins: against.filter((v) => v.mine < v.theirs).length,
        ties: against.filter((v) => v.mine === v.theirs).length,
        losses: against.filter((v) => v.mine > v.theirs).length,
      });
    } else {
      // (someone asked has not said yet that a hidden name may be seen)
      const seen = p.state === 'blocked' || (p.named && !p.hidden);
      answer[p.state].push(seen ? known(p) : { id: p.id });
    }
  }
  return answer;
}

/**
 * How a friend's dailies of a day went in one language. How one went is told
 * only to a player who finished it too; of the others, that it is done.
 */
async function friendDay({ account, body, env, refuse }) {
  if (!isDay(body.day) || !isLang(body.lang)) refuse(400, 'bad_day');
  const other = await byId(body.id, env, refuse);
  const [friend, theirs] = await env.DB.batch([
    env.DB.prepare(
      "SELECT 1 FROM friends WHERE account = ? AND other = ? AND state = 'friend'",
    ).bind(account, other),
    env.DB.prepare(
      `SELECT t.mode, t.score, t.hinted, me.account IS NOT NULL AS seen FROM results t
       LEFT JOIN results me
         ON me.lang = t.lang AND me.mode = t.mode AND me.day = t.day AND me.account = ?1
       WHERE t.account = ?2 AND t.lang = ?3 AND t.day = ?4 ORDER BY t.mode`,
    ).bind(account, other, body.lang, body.day),
  ]);
  if (friend.results.length === 0) refuse(404, 'no_player');
  return {
    dailies: theirs.results.map(({ mode, score, hinted, seen }) => ({
      mode,
      ...(seen && { score, hinted: hinted === 1 }),
    })),
  };
}

const versusOrder = (who) =>
  `ifnull(CASE m.mode WHEN 'blitz' THEN -${who}.score ELSE ${who}.score END, 1000)`;

/** Asks the player with this ID, or agrees if they asked first. */
async function askFriend({ account, body, env, refuse }) {
  const other = await byId(body.id, env, refuse);
  if (other === account) refuse(400, 'yourself');
  await player(account, env);
  return befriend(account, other, env, refuse);
}

async function acceptFriend({ account, body, env, refuse }) {
  const other = await byId(body.id, env, refuse);
  const asked = await env.DB.prepare(
    "SELECT 1 FROM friends WHERE account = ? AND other = ? AND state IN ('asked', 'friend')",
  )
    .bind(other, account)
    .first();
  if (!asked) refuse(404, 'no_request');
  return befriend(account, other, env, refuse);
}

async function befriend(account, other, env, refuse) {
  const { n } = await env.DB.prepare(
    "SELECT count(*) AS n FROM friends WHERE account = ? AND other <> ? AND state <> 'blocked'",
  )
    .bind(account, other)
    .first();
  if (n >= SHARED.friends) refuse(409, 'too_many');
  const [, , { results }] = await env.DB.batch([
    // (a row that is 'blocked' on the other side leaves this one at 'asked',
    // which they are not shown and which says nothing of the block)
    env.DB.prepare(
      `INSERT INTO friends (account, other, state)
       VALUES (?1, ?2, CASE WHEN EXISTS (
         SELECT 1 FROM friends WHERE account = ?2 AND other = ?1 AND state <> 'blocked')
         THEN 'friend' ELSE 'asked' END)
       ON CONFLICT DO UPDATE SET state = excluded.state`,
    ).bind(account, other),
    env.DB.prepare(
      "UPDATE friends SET state = 'friend' WHERE account = ?2 AND other = ?1 AND state = 'asked'",
    ).bind(account, other),
    env.DB.prepare('SELECT state FROM friends WHERE account = ? AND other = ?').bind(
      account,
      other,
    ),
  ]);
  return { state: results[0].state };
}

/** Ends whatever there is between the two, except a block by the other. */
async function removeFriend({ account, body, env, refuse }) {
  const other = await byId(body.id, env, refuse);
  await env.DB.batch([
    env.DB.prepare('DELETE FROM friends WHERE account = ? AND other = ?').bind(account, other),
    env.DB.prepare(
      "DELETE FROM friends WHERE account = ? AND other = ? AND state <> 'blocked'",
    ).bind(other, account),
  ]);
  return {};
}

async function blockFriend({ account, body, env, refuse }) {
  const other = await byId(body.id, env, refuse);
  if (other === account) refuse(400, 'yourself');
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO friends (account, other, state) VALUES (?, ?, 'blocked')
       ON CONFLICT DO UPDATE SET state = 'blocked'`,
    ).bind(account, other),
    env.DB.prepare(
      "DELETE FROM friends WHERE account = ? AND other = ? AND state <> 'blocked'",
    ).bind(other, account),
  ]);
  return {};
}

async function byId(id, env, refuse) {
  const row = await env.DB.prepare('SELECT account FROM players WHERE id = ?')
    .bind(plainId(id))
    .first();
  if (!row) refuse(404, 'no_player');
  return row.account;
}

// ---- versus

// The mode with the words for adults. A versus of another mode with those words
// says so (`adult`).
const AFTER_DARK = 'afterDark';

/**
 * Starts a versus with the players whose IDs are in `with`; others join by link.
 * A live one is for two. One with the words for adults is for players who
 * switched them on (`adult.js`): all of them, or nobody. Who is missing is not
 * said.
 */
async function startVersus({ account, body, env, refuse }) {
  const { lang, mode, live = false, adult = mode === AFTER_DARK } = body;
  const ids = body.with ?? [];
  const good =
    isLang(lang) &&
    isMode(mode) &&
    typeof body.puzzle === 'string' &&
    body.puzzle.length > 0 &&
    body.puzzle.length <= SHARED.puzzle &&
    Array.isArray(ids) &&
    typeof live === 'boolean' &&
    typeof adult === 'boolean' &&
    (adult || mode !== AFTER_DARK) &&
    ids.length < (live ? 2 : SHARED.versusPlayers) &&
    ids.every((id) => typeof id === 'string') &&
    new Set(ids).size === ids.length;
  if (!good) refuse(400, 'bad_versus');
  const now = Date.now();
  await player(account, env);
  const [others, open] = await env.DB.batch([
    env.DB.prepare(
      `SELECT p.account, a.adult FROM players p JOIN accounts a ON a.id = p.account
       WHERE p.id IN (SELECT value FROM json_each(?2)) AND p.account <> ?1 AND NOT EXISTS (
         SELECT 1 FROM friends f WHERE f.state = 'blocked'
           AND ((f.account = ?1 AND f.other = p.account) OR (f.account = p.account AND f.other = ?1)))`,
    ).bind(account, JSON.stringify(ids.map(plainId))),
    env.DB.prepare(
      `SELECT count(*) AS n FROM match_players mp JOIN matches m ON m.id = mp.match
       WHERE mp.account = ? AND m.ends > ?`,
    ).bind(account, now),
  ]);
  if (others.results.length !== ids.length) refuse(404, 'no_player');
  if (adult && !((await isAdult(account, env)) && others.results.every((p) => p.adult === 1))) {
    refuse(403, 'adults_only');
  }
  if (open.results[0].n >= SHARED.versusOpen) refuse(409, 'too_many');
  const id = code(12);
  const everyone = [account, ...others.results.map((p) => p.account)];
  await env.DB.batch([
    env.DB.prepare(
      'INSERT INTO matches (id, lang, mode, puzzle, live, adult, ends) VALUES (?, ?, ?, ?, ?, ?, ?)',
    ).bind(
      id,
      lang,
      mode,
      body.puzzle,
      +live,
      +adult,
      now + (live ? SHARED.liveWaits * MINUTE : SHARED.versusDays * DAY),
    ),
    env.DB.prepare(
      'INSERT INTO match_players (match, account, joined) SELECT ?, value, ? + key FROM json_each(?)',
    ).bind(id, now, JSON.stringify(everyone)),
  ]);
  return versusOf(account, id, env, refuse);
}

async function joinVersus({ account, body, env, refuse }) {
  const id = String(body.id ?? '');
  const now = Date.now();
  await player(account, env);
  const [, { results }] = await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO match_players (match, account, joined)
       SELECT id, ?2, ?3 FROM matches WHERE id = ?1 AND ends > ?3
         AND (NOT adult OR (SELECT adult FROM accounts WHERE id = ?2))
         AND (SELECT count(*) FROM match_players WHERE match = ?1) < iif(live, 2, ?4)
       ON CONFLICT DO NOTHING`,
    ).bind(id, account, now, SHARED.versusPlayers),
    env.DB.prepare(
      `SELECT ends, adult AND NOT (SELECT adult FROM accounts WHERE id = ?2) AS closed, EXISTS (SELECT 1 FROM match_players WHERE match = ?1 AND account = ?2) AS inside
       FROM matches WHERE id = ?1`,
    ).bind(id, account),
  ]);
  const match = results[0];
  if (!match) refuse(404, 'no_versus');
  if (match.closed) refuse(403, 'adults_only');
  if (!match.inside) refuse(409, match.ends > now ? 'full' : 'over');
  return versusOf(account, id, env, refuse);
}

/** Keeps how it went, the first time it is sent and before the versus ends. */
async function finishVersus({ account, body, env, refuse }) {
  const id = String(body.id ?? '');
  const now = Date.now();
  const kept = await env.DB.prepare(
    `UPDATE match_players SET done = ifnull(done, ?),
       score = iif(done IS NULL, ?, score), skill = iif(done IS NULL, ?, skill),
       luck = iif(done IS NULL, ?, luck), risk = iif(done IS NULL, ?, risk),
       game = iif(done IS NULL, ?, game)
     WHERE match = ? AND account = ? AND (done IS NOT NULL
       OR EXISTS (SELECT 1 FROM matches WHERE id = match AND ends > ? AND (starts <= ? OR NOT live)))
     RETURNING 1`,
  )
    .bind(now, ...outcome(body, refuse), id, account, now, now)
    .first();
  const versus = await versusOf(account, id, env, refuse);
  if (!kept) refuse(409, versus.puzzle === undefined ? 'not_in_it' : versus.over ? 'over' : 'not_started');
  return versus;
}

/** Leaves a versus not finished: one that was finished is the others' too. */
async function leaveVersus({ account, body, env }) {
  await env.DB.prepare('DELETE FROM match_players WHERE match = ? AND account = ? AND done IS NULL')
    .bind(String(body.id ?? ''), account)
    .run();
  return {};
}

/** One versus, by its ID, or those the player is in, the newest first. */
async function getVersus({ account, body, env, refuse }) {
  if (body.id !== undefined) return versusOf(account, body.id, env, refuse);
  return { versus: await versusList(account, null, env) };
}

export async function versusOf(account, id, env, refuse) {
  const [versus] = await versusList(account, id, env);
  if (!versus) refuse(404, 'no_versus');
  if (versus.adult && !(await isAdult(account, env))) refuse(403, 'adults_only');
  return versus;
}

/**
 * The scores of the others are kept back until the player has finished or it is
 * over, the puzzle from who has not joined, and the guesses from the list. One
 * with the words for adults is not in the list of who has them off.
 */
async function versusList(account, id, env) {
  const now = Date.now();
  const { results } = await env.DB.prepare(
    `SELECT m.id AS match, m.lang, m.mode, m.puzzle, m.live, m.adult, m.starts, m.ends, mp.account, mp.done, mp.score,
       mp.skill, mp.luck, mp.risk, mp.game, ${FACE}
     FROM matches m JOIN match_players mp ON mp.match = m.id ${faceOf('mp.account')}
     WHERE ${
       id === null
         ? `m.id IN (SELECT i.match FROM match_players i JOIN matches n ON n.id = i.match
              WHERE i.account = ?1
                AND (NOT n.adult OR (SELECT adult FROM accounts WHERE id = ?1))
              ORDER BY n.ends DESC LIMIT ?2)`
         : 'm.id = ?2'
     } AND NOT (m.live AND m.starts IS NULL AND m.ends <= ?3) -- (they never both came)
     ORDER BY m.ends DESC, m.id, mp.account <> ?1, mp.joined`,
  )
    .bind(account, id ?? SHARED.versusListed, now)
    .all();
  const all = new Map();
  for (const r of results) {
    if (!all.has(r.match)) all.set(r.match, []);
    all.get(r.match).push(r);
  }
  return [...all.values()].map((rows) => {
    const { match, lang, mode, puzzle, starts, ends } = rows[0];
    const live = rows[0].live === 1;
    const me = rows.find((r) => r.account === account);
    const over = ends <= now || (rows.length > 1 && rows.every((r) => r.done !== null));
    return {
      id: match,
      lang,
      mode,
      ...(live && { live, starts }),
      ...(rows[0].adult === 1 && { adult: true }),
      ends,
      over,
      ...(me && { puzzle }),
      players: rows.map((r) => ({
        player: face(r, account),
        done: r.done !== null,
        ...(me && r.done !== null && (me.done !== null || over) && {
          ...result(r),
          ...(id !== null && { game: JSON.parse(r.game) }),
        }),
      })),
    };
  });
}

// ---- checks

/** Which daily: its language, mode and day. */
function daily({ lang, mode, day }, refuse) {
  if (!isLang(lang) || !isMode(mode) || mode === AFTER_DARK) refuse(400, 'bad_daily');
  if (!isDay(day)) refuse(400, 'bad_day');
  return { lang, mode, day };
}

/** How a game went, as [score, skill, luck, risk, game]. */
function outcome({ score = null, skill = null, luck = null, risk = null, game }, refuse) {
  const within = (v, low, high) =>
    v === null || (typeof v === 'number' && v >= low && v <= high);
  const text = JSON.stringify(game);
  const good =
    (score === null || whole(score, 1, 999)) &&
    within(skill, 0, 100) &&
    within(luck, -100, 100) &&
    within(risk, 0, 100) &&
    game !== null &&
    typeof game === 'object' &&
    text.length <= SHARED.game;
  if (!good) refuse(400, 'bad_result');
  return [score, skill, luck, risk, text];
}

const whole = (v, low, high) => Number.isInteger(v) && v >= low && v <= high;
const isLang = (v) => typeof v === 'string' && /^[a-z]{2}$/.test(v);
// (no list of modes here: a new one needs no new server)
const isMode = (v) => typeof v === 'string' && /^[a-zA-Z]{1,20}$/.test(v);
const isDay = (v) =>
  typeof v === 'string' &&
  /^\d{4}-\d\d-\d\d$/.test(v) &&
  !Number.isNaN(Date.parse(v)) &&
  date(Date.parse(v)) === v;
const date = (ms) => new Date(ms).toISOString().slice(0, 10);

/** A random code with no letter or digit that is taken for another. */
function code(length) {
  const abc = 'abcdefghjkmnpqrstuvwxyz23456789'; // 31
  let text = '';
  while (text.length < length) {
    const [byte] = crypto.getRandomValues(new Uint8Array(1));
    if (byte < 248) text += abc[byte % 31];
  }
  return text;
}
