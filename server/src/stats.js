// The combined numbers of a player's friends and of everyone: never one
// person's. See ../README.md.
//
// They are added up from what players send to sync (`derive`), so the app sends
// nothing more for them but its playstyles and achievements. An average is
// given only for enough players that it is not one of them; the server decides
// that, and not the app.
//
// Everyone is the playerbase: who finished at least one game, of any kind, on
// the day or in the days that a number is about.

import { boardOf } from './players.js';
import { shared, windowOf } from './shared.js';

const DAY = 86_400_000;
const INDIA = 5.5 * 3_600_000; // the dailies change at midnight in India

export const STATS = {
  everyone: 5, // players, the one who asks among them
  friends: 2,
  word: 3, // who chose a first guess, before it is named
  words: 5, // first guesses named
  guesses: 12, // of a game, followed one by one
  periods: 50, // of a trend
  modes: 30,
  recent: 30, // days, for who has a playstyle or an achievement
  medals: 1000,
};

export const stats = {
  'GET /v1/today': today,
  'GET /v1/stats': boardStats,
  'GET /v1/analysis': analysis,
  'GET /v1/trends': trends,
  'GET /v1/styles': getStyles,
  'PUT /v1/styles': putStyle,
  'GET /v1/medals': getMedals,
  'PUT /v1/medals': putMedals,
};

const dayOf = (ms) => new Date(ms + INDIA).toISOString().slice(0, 10);

// ---- kept as games come in

/**
 * The queries that work out `plays` and `dailies` anew for the days of the games
 * just kept (their IDs start with when they ended). Sending a game again, or a
 * game that was scored again, therefore counts it once.
 */
export function derive(account, ids, env) {
  const days = [...new Set(ids.map((id) => dayOf(Number(id.slice(0, 13)))))].map((day) => {
    const from = Date.parse(day) - INDIA;
    return { day, from: String(from), to: String(from + DAY) };
  });
  // (the games of those days, each with its guesses that had a choice: with one
  // word left there is nothing to score. CROSS JOIN keeps the days first, so
  // that only their games are read, and not every game of the account)
  const games = `
    SELECT d.value ->> 'day' AS day, g.body, g.body ->> 'lang' AS lang, g.body ->> 'mode' AS mode,
      ifnull(g.body ->> 'unscored', 0) AS practice, ifnull(g.body ->> 'won', 0) AS won
    FROM json_each(?2) d CROSS JOIN games g ON g.account = ?1
      AND g.id >= d.value ->> 'from' AND g.id < d.value ->> 'to'
    WHERE length(g.body ->> 'lang') = 2 AND length(g.body ->> 'mode') BETWEEN 1 AND 20
      AND json_type(g.body, '$.guesses') = 'array'`;
  const list = JSON.stringify(days);
  return [
    env.DB.prepare(
      `WITH played AS (${games}), counted AS (
         SELECT p.day, p.lang, p.mode, p.practice, p.won,
           json_array_length(p.body, '$.guesses') AS tries,
           (SELECT json_array(count(s), ifnull(sum(s), 0), ifnull(sum(l), 0), count(r), ifnull(sum(r), 0))
            FROM (SELECT ${number('3', 0)} AS s, ${number('4', -100)} AS l, ${number('5', 0)} AS r
                  FROM json_each(p.body, '$.guesses') j WHERE j.value ->> 6 IS NOT 1)) AS n
         FROM played p
       )
       INSERT INTO plays (account, day, lang, mode, games, won, tries, scored, skill, luck, risky, risk)
       SELECT ?1, day, lang, mode, sum(NOT practice), sum(won AND NOT practice),
         sum(iif(won AND NOT practice, tries, 0)), sum(iif(practice, 0, n ->> 0)),
         sum(iif(practice, 0, n ->> 1)), sum(iif(practice, 0, n ->> 2)),
         sum(iif(practice, 0, n ->> 3)), sum(iif(practice, 0, n ->> 4))
       FROM counted WHERE true GROUP BY day, lang, mode
       ON CONFLICT DO UPDATE SET games = excluded.games, won = excluded.won, tries = excluded.tries,
         scored = excluded.scored, skill = excluded.skill, luck = excluded.luck,
         risky = excluded.risky, risk = excluded.risk`,
    ).bind(account, list),
    env.DB.prepare(
      `WITH played AS (${games})
       INSERT INTO dailies (lang, day, mode, account, won, guesses)
       SELECT lang, body ->> 'daily', mode, ?1, won, (
         SELECT json_group_array(json_array(
           substr(j.value ->> 2, 1, 40), j.value ->> 7, ${number('3', 0)}, ${number('4', -100)}, ${number('5', 0)}))
         FROM json_each(body, '$.guesses') j WHERE j.key < ${STATS.guesses})
       FROM played WHERE NOT practice AND ifnull(body ->> 'past', 0) = 0
         AND body ->> 'daily' GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
       ON CONFLICT DO UPDATE SET won = excluded.won, guesses = excluded.guesses`,
    ).bind(account, list),
  ];
}

/** The number at `at` of the guess j.value, or NULL when it is not one from `low` to 100. */
const number = (at, low) =>
  `iif(typeof(j.value ->> ${at}) IN ('integer', 'real') AND j.value ->> ${at} BETWEEN ${low} AND 100, j.value ->> ${at}, NULL)`;

// ---- the today tab

/** Enough of an account to tell it from the others of a day, in less room. */
const SHORT = 'substr(account, 1, 8)';

/**
 * How many finished each daily of a day so far, friends and of everyone, and how
 * many played at all. How it went is not told: that would say how hard it is.
 */
async function today({ account, body, env, refuse }) {
  const { lang, day } = body;
  if (!isLang(lang) || !isDay(day)) refuse(400, 'bad_daily');
  const [everyone, own] = await Promise.all([
    shared(env, `finished|${lang}|${day}`, windowOf(env, 'today'), async () => {
      const [players, done] = await env.DB.batch([
        env.DB.prepare(`SELECT json_group_array(DISTINCT ${SHORT}) AS who FROM plays WHERE day = ?`).bind(day),
        env.DB.prepare(
          `SELECT mode, json_group_array(${SHORT}) AS who FROM dailies
           WHERE lang = ?1 AND day = ?2 GROUP BY mode ORDER BY mode LIMIT ?3`,
        ).bind(lang, day, STATS.modes),
      ]);
      return {
        players: JSON.parse(players.results[0].who),
        done: done.results.map((d) => [d.mode, JSON.parse(d.who)]),
      };
    }),
    // (the player's and their friends', each found by the account and the day)
    env.DB.prepare(
      `SELECT d.mode, sum(d.account <> ?1) AS friends, json_group_array(substr(d.account, 1, 8)) AS who FROM (
         SELECT ?1 AS account UNION ALL
         SELECT other FROM friends WHERE account = ?1 AND state = 'friend'
       ) a CROSS JOIN dailies d ON d.account = a.account AND d.day = ?3 AND d.lang = ?2
       GROUP BY d.mode ORDER BY d.mode LIMIT ?4`,
    )
      .bind(account, lang, day, STATS.modes)
      .all(),
  ]);
  const mine = new Map(own.results.map((d) => [d.mode, d.friends]));
  // (who of them finished one since everyone was counted is one of everyone)
  const players = new Set(everyone.players);
  const done = new Map(everyone.done.map(([mode, who]) => [mode, new Set(who)]));
  for (const { mode, who } of own.results) {
    if (!done.has(mode)) done.set(mode, new Set());
    for (const one of JSON.parse(who)) {
      done.get(mode).add(one);
      players.add(one);
    }
  }
  const enough = players.size >= STATS.everyone;
  return {
    ...(enough && { players: players.size }),
    dailies: Object.fromEntries(
      [...done]
        .sort(([a], [b]) => (a < b ? -1 : 1))
        .map(([mode, who]) => [mode, { friends: mine.get(mode) ?? 0, ...(enough && { done: who.size }) }]),
    ),
  };
}

// ---- the leaderboard

/** What the results of a leaderboard add up to, for friends and for everyone. */
async function boardStats({ account, body, env, refuse }) {
  const { lang, mode, day } = daily(body, refuse);
  if (!['1', '7', '30'].includes(body.days)) refuse(400, 'bad_days');
  const { everyone, own } = await boardOf({ account, lang, mode, day, days: Number(body.days) }, env);
  if (body.days === '1' && !own.some((r) => r.account === account)) refuse(403, 'not_finished');
  return { everyone, friends: groupOf(own.filter((r) => r.account !== account), STATS.friends) };
}

/**
 * What a group's results add up to; null for fewer than `least` players. Each
 * has `scores`, the scores of their results.
 */
export function groupOf(group, least) {
  if (group.length < least) return null;
  const scores = group.flatMap((r) => r.scores);
  const solved = scores.filter((s) => s !== null);
  const spread = new Map();
  for (const s of scores) spread.set(s, (spread.get(s) ?? 0) + 1);
  return {
    players: group.length,
    played: scores.length,
    solved: solved.length,
    mean: mean(solved),
    // how many ended on each score; null is not solved
    scores: [...spread].sort(([a], [b]) => (a ?? 1000) - (b ?? 1000)),
    ...averages(group),
  };
}

const mean = (values) =>
  values.length === 0 ? null : values.reduce((a, b) => a + b, 0) / values.length;
/** Of each player's own averages, so that who plays the most counts as one. */
const averages = (group) =>
  Object.fromEntries(
    ['skill', 'luck', 'risk'].map((k) => [k, mean(group.map((r) => r[k]).filter((v) => v !== null))]),
  );

// ---- the analysis of a daily

/** A daily guess by guess, for a player who finished it. */
async function analysis({ account, body, env, refuse }) {
  const { lang, mode, day } = daily(body, refuse);
  const key = [account, lang, mode, day];
  // (who had solved it has one word left, and makes no more guesses; the words
  // left are averaged as times fewer, or one with thousands would drown the rest)
  const steps = (who) => `
    WITH RECURSIVE k (n) AS (SELECT 0 UNION ALL SELECT n + 1 FROM k WHERE n < ${STATS.guesses - 1}),
    d AS (SELECT t.account, t.won, t.guesses, json_array_length(t.guesses) AS made FROM dailies t
          LEFT JOIN friends f ON f.account = ?1 AND f.other = t.account AND f.state = 'friend'
          WHERE t.lang = ?2 AND t.mode = ?3 AND t.day = ?4 ${who})
    SELECT k.n + 1 AS n, count(*) AS players, sum(d.made > k.n) AS guessed,
      sum(d.won AND d.made <= k.n + 1) AS solved,
      exp(avg(ln(iif(d.made > k.n, max(ifnull(d.guesses ->> ('$[' || k.n || '][1]'), 1), 1), iif(d.won, 1, NULL))))) AS left,
      avg(d.guesses ->> ('$[' || k.n || '][2]')) AS skill,
      avg(d.guesses ->> ('$[' || k.n || '][3]')) AS luck,
      avg(d.guesses ->> ('$[' || k.n || '][4]')) AS risk
    FROM k JOIN d WHERE k.n < (SELECT max(made) FROM d) GROUP BY k.n ORDER BY k.n`;
  const [mine, everyone, friends, first] = await env.DB.batch([
    env.DB.prepare(
      'SELECT 1 FROM dailies WHERE account = ?1 AND lang = ?2 AND mode = ?3 AND day = ?4',
    ).bind(...key),
    env.DB.prepare(steps('')).bind(...key),
    env.DB.prepare(steps('AND f.other IS NOT NULL')).bind(...key),
    env.DB.prepare(
      `SELECT guesses ->> '$[0][0]' AS word, count(*) AS n FROM dailies
       WHERE lang = ? AND mode = ? AND day = ? GROUP BY word HAVING n >= ? ORDER BY n DESC, word LIMIT ?`,
    ).bind(lang, mode, day, STATS.word, STATS.words),
  ]);
  if (mine.results.length === 0) refuse(403, 'not_finished');
  const of = ({ results }, least) => {
    const players = results[0]?.players ?? 0;
    if (players < least) return null;
    return {
      players,
      guesses: results.map(({ n, guessed, solved, left, skill, luck, risk }) => ({
        n,
        solved,
        left,
        // (the numbers of a guess that few made are theirs, not a group's)
        ...(guessed >= least && { skill, luck, risk }),
      })),
    };
  };
  const all = of(everyone, STATS.everyone);
  return {
    everyone: all,
    friends: of(friends, STATS.friends),
    first: all ? first.results.map(({ word, n }) => [word, n]) : [],
  };
}

// ---- trends

/**
 * Each of up to 50 periods, given by the days they start on (`from`, in order)
 * and the last day of the last (`day`), of one language and mode or of all.
 */
async function trends({ account, body, env, refuse }) {
  const from = String(body.from ?? '').split(',');
  const { day, lang, mode } = body;
  const good =
    isDay(day) &&
    from.length <= STATS.periods &&
    from.every(isDay) &&
    from.every((d, i) => i === 0 || d > from[i - 1]) &&
    from.at(-1) <= day &&
    (lang === undefined || isLang(lang)) &&
    (mode === undefined || isMode(mode));
  if (!good) refuse(400, 'bad_periods');
  const periods = from.map((start, i) => ({
    i,
    start,
    end: i + 1 < from.length ? shift(from[i + 1], -1) : day,
  }));
  const only = [['lang', lang], ['mode', mode]].filter(([, value]) => value !== undefined);
  const values = [JSON.stringify(periods), ...only.map(([, value]) => value)];
  // (each player's own averages first, as above)
  const numbers = (whose) => `
    WITH own AS (
       SELECT w.value ->> 'i' AS i, sum(p.games) AS games, sum(p.won) AS won,
         sum(p.tries) * 1.0 / nullif(sum(p.won), 0) AS tries,
         sum(p.skill) / nullif(sum(p.scored), 0) AS skill,
         sum(p.luck) / nullif(sum(p.scored), 0) AS luck,
         sum(p.risk) / nullif(sum(p.risky), 0) AS risk
       FROM ${whose} p.day BETWEEN w.value ->> 'start' AND w.value ->> 'end'
         ${only.map(([column], i) => `AND p.${column} = ?${i + 3}`).join(' ')}
       GROUP BY i, p.account HAVING sum(p.games) > 0
     )
     SELECT i, count(*) AS players, avg(games) AS games, avg(won * 1.0 / games) AS won,
       avg(tries) AS tries, avg(skill) AS skill, avg(luck) AS luck, avg(risk) AS risk
     FROM own GROUP BY i`;
  const [everyone, friends] = await Promise.all([
    // (?1 is not used by everyone's)
    shared(env, `trends|${lang ?? ''}|${mode ?? ''}|${from.join()}|${day}`, windowOf(env, 'slow'), async () =>
      (
        await env.DB.prepare(numbers('json_each(?2) w JOIN plays p ON ?1 IS NULL AND'))
          .bind(null, ...values)
          .all()
      ).results,
    ),
    env.DB.prepare(
      numbers(`friends f CROSS JOIN json_each(?2) w CROSS JOIN plays p
        ON f.account = ?1 AND f.state = 'friend' AND p.account = f.other AND`),
    )
      .bind(account, ...values)
      .all(),
  ]);
  const answer = { everyone: from.map(() => null), friends: from.map(() => null) };
  for (const [group, rows] of [['everyone', everyone], ['friends', friends.results]]) {
    for (const { i, ...numbers } of rows) {
      if (numbers.players >= STATS[group]) answer[group][i] = numbers;
    }
  }
  return answer;
}

// ---- playstyles

const HABITS = ['gambler', 'maximiser', 'eliminator', 'closer', 'prober'];

/**
 * A playstyle as others see it: the numbers whole, and no name. It goes with
 * each line of a leaderboard too.
 */
export const STYLE = `json_object('mode', y.mode, 'style', y.style, 'games', y.games,
  'skill', round(y.skill), 'luck', round(y.luck), 'risk', round(y.risk), 'habits', json(y.habits))`;

async function putStyle({ account, body, env, refuse }) {
  const { lang, mode, style = null, games, skill = null, luck = null, risk = null, habits } = body;
  const good =
    isLang(lang) &&
    isMode(mode) &&
    (style === null || (typeof style === 'string' && /^[a-z]{1,20}$/.test(style))) &&
    Number.isInteger(games) &&
    games >= 0 &&
    games <= 1000 &&
    within(skill, 0, 100) &&
    within(luck, -100, 100) &&
    within(risk, 0, 100) &&
    habits !== null &&
    typeof habits === 'object' &&
    HABITS.every((h) => typeof habits[h] === 'number' && within(habits[h], 0, 100));
  if (!good) refuse(400, 'bad_style');
  await env.DB.prepare(
    `INSERT INTO styles (account, lang, mode, style, games, skill, luck, risk, habits)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT DO UPDATE SET style = excluded.style, games = excluded.games, skill = excluded.skill,
       luck = excluded.luck, risk = excluded.risk, habits = excluded.habits`,
  )
    .bind(
      account,
      lang,
      mode,
      style,
      games,
      skill,
      luck,
      risk,
      JSON.stringify(Object.fromEntries(HABITS.map((h) => [h, Math.round(habits[h])]))),
    )
    .run();
  return {};
}

/**
 * With an `id`, the playstyles of that player, unless one of the two blocked
 * the other. With a `mode`, how many have each playstyle: in one
 * language, or with no `lang` in the one each player played it in the most.
 */
async function getStyles({ account, body, env, refuse }) {
  const { id, lang, mode } = body;
  if (lang === undefined ? id !== undefined : !isLang(lang)) refuse(400, 'bad_style');
  if (id !== undefined) {
    const [who, theirs] = await env.DB.batch([
      env.DB.prepare(
        `SELECT 1 FROM players p
         LEFT JOIN friends mine ON mine.account = ?1 AND mine.other = p.account
         LEFT JOIN friends theirs ON theirs.account = p.account AND theirs.other = ?1
         WHERE p.id = ?2 AND (p.account = ?1 OR mine.state = 'friend'
           OR (mine.state IS NOT 'blocked' AND theirs.state IS NOT 'blocked'))`,
      ).bind(account, String(id)),
      env.DB.prepare(
        `SELECT ${STYLE} AS style FROM styles y JOIN players p ON p.account = y.account
         WHERE p.id = ? AND y.lang = ? ORDER BY y.games DESC, y.mode LIMIT ?`,
      ).bind(String(id), lang, STATS.modes),
    ]);
    if (who.results.length === 0) refuse(404, 'no_player');
    return { styles: theirs.results.map((r) => JSON.parse(r.style)) };
  }
  if (!isMode(mode)) refuse(400, 'bad_style');
  const since = shift(dayOf(Date.now()), -STATS.recent);
  // (?1 is the mode, ?2 the day, ?3 the language when there is one)
  const have = (whose) => `
    WITH rated AS (
       SELECT y.*, row_number() OVER (PARTITION BY y.account ORDER BY y.games DESC, y.lang) AS no
       FROM styles y WHERE y.mode = ?1 AND y.style IS NOT NULL ${lang === undefined ? '' : 'AND y.lang = ?3'}
         ${whose}
     )
     SELECT y.style, count(*) AS n FROM rated y
     WHERE y.no = 1 AND EXISTS (
       SELECT 1 FROM plays p WHERE p.account = y.account AND p.day > ?2)
     GROUP BY y.style ORDER BY n DESC, y.style`;
  const values = [mode, since, ...(lang === undefined ? [] : [lang])];
  const [everyone, friends] = await Promise.all([
    shared(env, `styles|${lang ?? ''}|${mode}|${since}`, windowOf(env, 'slow'), async () =>
      (await env.DB.prepare(have('')).bind(...values).all()).results,
    ),
    env.DB.prepare(
      have(`AND y.account IN (SELECT other FROM friends WHERE account = ?${values.length + 1} AND state = 'friend')`),
    )
      .bind(...values, account)
      .all(),
  ]);
  const of = (rows, least) =>
    rows.reduce((a, r) => a + r.n, 0) < least ? null : Object.fromEntries(rows.map((r) => [r.style, r.n]));
  return { everyone: of(everyone, STATS.everyone), friends: of(friends.results, STATS.friends) };
}

// ---- achievements

async function putMedals({ account, body, env, refuse }) {
  const { lang, ids } = body;
  const good =
    isLang(lang) &&
    Array.isArray(ids) &&
    ids.length <= STATS.medals &&
    ids.every((id) => typeof id === 'string' && /^[a-z0-9_]{1,40}$/.test(id));
  if (!good) refuse(400, 'bad_medals');
  await env.DB.prepare(
    'INSERT INTO medals (account, lang, ids) VALUES (?, ?, ?) ON CONFLICT DO UPDATE SET ids = excluded.ids',
  )
    .bind(account, lang, JSON.stringify([...new Set(ids)].sort()))
    .run();
  return {};
}

/**
 * How many have each achievement, of who played the language in the last 30 days;
 * with no `lang`, in any of them. The app sends one for each level of it.
 */
async function getMedals({ account, body, env, refuse }) {
  const { lang } = body;
  if (lang !== undefined && !isLang(lang)) refuse(400, 'bad_medals');
  const since = shift(dayOf(Date.now()), -STATS.recent);
  // (?1 is the day, ?2 the language when there is one)
  const inLang = (column) => (lang === undefined ? '' : `AND ${column} = ?2`);
  const values = [since, ...(lang === undefined ? [] : [lang])];
  const recent = `SELECT DISTINCT account FROM plays WHERE day > ?1 ${inLang('lang')}`;
  const [everyone, friends] = await Promise.all([
    shared(env, `medals|${lang ?? ''}|${since}`, windowOf(env, 'slow'), async () => {
      const [players, have] = await env.DB.batch([
        env.DB.prepare(`SELECT count(*) AS n FROM (${recent})`).bind(...values),
        env.DB.prepare(
          `SELECT j.value AS id, count(DISTINCT m.account) AS n FROM medals m JOIN json_each(m.ids) j
           WHERE m.account IN (${recent}) ${inLang('m.lang')} GROUP BY j.value`,
        ).bind(...values),
      ]);
      return { n: players.results[0].n, have: have.results.map((r) => [r.id, r.n]) };
    }),
    env.DB.prepare(
      `SELECT j.value AS id, count(DISTINCT m.account) AS n
       FROM friends f CROSS JOIN medals m ON m.account = f.other ${inLang('m.lang')}
       JOIN json_each(m.ids) j
       WHERE f.account = ?${values.length + 1} AND f.state = 'friend' AND EXISTS (
         SELECT 1 FROM plays p WHERE p.account = m.account AND p.day > ?1 ${inLang('p.lang')})
       GROUP BY j.value`,
    )
      .bind(...values, account)
      .all(),
  ]);
  const enough = everyone.n >= STATS.everyone;
  const mine = new Map(friends.results.map((r) => [r.id, r.n]));
  // (a friend who got one since everyone was counted is one of them)
  const have = new Map(everyone.have);
  for (const [id, n] of mine) have.set(id, Math.max(have.get(id) ?? 0, n));
  return {
    ...(enough && { players: everyone.n }),
    have: Object.fromEntries(
      [...have].map(([id, n]) => [id, enough ? [mine.get(id) ?? 0, n] : [mine.get(id) ?? 0]]),
    ),
  };
}

// ---- checks (as in players.js)

function daily({ lang, mode, day }, refuse) {
  if (!isLang(lang) || !isMode(mode) || !isDay(day)) refuse(400, 'bad_daily');
  return { lang, mode, day };
}

const within = (v, low, high) =>
  v === null || (typeof v === 'number' && v >= low && v <= high);
const isLang = (v) => typeof v === 'string' && /^[a-z]{2}$/.test(v);
const isMode = (v) => typeof v === 'string' && /^[a-zA-Z]{1,20}$/.test(v);
const isDay = (v) =>
  typeof v === 'string' && /^\d{4}-\d\d-\d\d$/.test(v) && !Number.isNaN(Date.parse(v)) && shift(v, 0) === v;
const shift = (day, days) =>
  new Date(Date.parse(day) + days * DAY).toISOString().slice(0, 10);
