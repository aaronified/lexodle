// What everyone adds up to, worked out once in a while and not for each
// request: a leaderboard's lines, how many finished a daily, how many have an
// achievement. See ../README.md.
//
// It is the same for whoever asks, so it is kept (in the table `snapshots`, and
// in this worker's memory) for a while, and each request adds only what is the
// asker's own: their line, their friends, who they blocked. How long is set in
// wrangler.jsonc (`WINDOWS`, minutes by name); with none, nothing is kept and
// every request works it out, as before.

const MINUTE = 60_000;
const DAY = 86_400_000;
const KEPT = 3 * DAY; // one not made again for this long is dropped
const IN_MEMORY = 200;
const CLAIM = MINUTE; // one that was not made again in this long is anyone's to make

/** What each database's worker has in memory: key -> { made, body }. */
const memory = new WeakMap();

/** The minutes `name` is kept for; 0 when it is not. */
export function windowOf(env, name) {
  try {
    const minutes = JSON.parse(env.WINDOWS || '{}')[name];
    return Number.isFinite(minutes) && minutes > 0 ? Math.min(minutes, 1440) : 0;
  } catch {
    return 0;
  }
}

/**
 * The answer of `build` (anything JSON can hold), at most `minutes` old. One
 * request makes it again when it is older; the others that come meanwhile are
 * answered from the old one, which none of them keeps as a new one.
 */
export async function shared(env, key, minutes, build) {
  if (!(minutes > 0)) return build();
  const now = Date.now();
  const fresh = (kept) => kept && now - kept.made < minutes * MINUTE;
  let mine = memory.get(env.DB);
  if (!mine) memory.set(env.DB, (mine = new Map()));
  if (fresh(mine.get(key))) return mine.get(key).body;
  const keep = (made, body) => {
    if (mine.size >= IN_MEMORY) mine.clear();
    mine.set(key, { made, body });
    return body;
  };

  const row = await env.DB.prepare('SELECT made, body FROM snapshots WHERE key = ?').bind(key).first();
  if (fresh(row)) return keep(row.made, JSON.parse(row.body));
  if (row) {
    // (whoever claims the row first makes it again; `made` stays as it is, so
    // the old answer is not taken for a new one meanwhile, here or elsewhere)
    const claimed = await env.DB.prepare(
      `UPDATE snapshots SET claimed = ?1
       WHERE key = ?2 AND made = ?3 AND claimed <= ?4 RETURNING 1 AS mine`,
    )
      .bind(now, key, row.made, now - CLAIM)
      .all();
    if (claimed.results.length === 0) return JSON.parse(row.body);
  }
  let body;
  try {
    body = await build();
  } catch (e) {
    // (the next request makes it, and does not wait for this one's claim)
    if (row) {
      await env.DB.prepare('UPDATE snapshots SET claimed = 0 WHERE key = ?1 AND claimed = ?2')
        .bind(key, now)
        .run()
        .catch(() => {});
    }
    throw e;
  }
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO snapshots (key, made, body) VALUES (?1, ?2, ?3)
       ON CONFLICT DO UPDATE SET made = excluded.made, body = excluded.body, claimed = 0`,
    ).bind(key, now, JSON.stringify(body)),
    env.DB.prepare('DELETE FROM snapshots WHERE made < ?').bind(now - KEPT),
  ]);
  return keep(now, body);
}

/**
 * Drops all that is kept, with what `first` does: an account that is deleted is
 * in none of it from then on (but in the memory of another worker, until that
 * is as old as it may be).
 */
export async function forget(env, first) {
  await env.DB.batch([first, env.DB.prepare('DELETE FROM snapshots')]);
  memory.delete(env.DB);
}
