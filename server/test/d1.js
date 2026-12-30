// The part of Cloudflare's database (D1) that the server uses, over the SQLite
// that comes with Node, so the tests run the real queries with nothing to
// install.

import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

export function database() {
  const db = new DatabaseSync(':memory:'); // (foreign keys are on, as in D1)
  const dir = new URL('../migrations/', import.meta.url);
  for (const file of readdirSync(dir).sort()) db.exec(readFileSync(new URL(file, dir), 'utf8'));

  const statement = (sql, values = []) => {
    const all = () => {
      const s = db.prepare(sql);
      if (s.columns().length) return { results: s.all(...values) };
      s.run(...values);
      return { results: [] };
    };
    return {
      bind: (...v) => {
        if (v.length > 100) throw new Error('D1 takes at most 100 values');
        return statement(sql, v);
      },
      all: async () => all(),
      run: async () => all(),
      first: async () => all().results[0] ?? null,
      now: all,
    };
  };
  return {
    prepare: (sql) => statement(sql),
    // one transaction: all of it or nothing
    batch: async (list) => {
      db.exec('BEGIN');
      try {
        const out = list.map((s) => s.now());
        db.exec('COMMIT');
        return out;
      } catch (e) {
        db.exec('ROLLBACK');
        throw e;
      }
    },
    raw: db,
  };
}
