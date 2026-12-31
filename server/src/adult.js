// Whether a player is 18 or over, for the words for adults. Google is asked once,
// with the player's own permission, when they switch those words on. What is kept
// is yes or no: never the token, the age range or a birthday.

const PEOPLE = 'https://people.googleapis.com/v1/people/me?personFields=ageRanges,metadata';
const GROWN = ['EIGHTEEN_TO_TWENTY', 'TWENTY_ONE_OR_OLDER'];

export const adults = {
  'GET /v1/adult': async ({ account, env }) => ({ adult: await isAdult(account, env) }),
  'POST /v1/adult': check,
  'DELETE /v1/adult': forget,
};

export async function isAdult(account, env) {
  const row = await env.DB.prepare('SELECT adult FROM accounts WHERE id = ?').bind(account).first();
  return row?.adult === 1;
}

/** Asks Google with the permission the player just gave, as `{accessToken}`. */
async function check({ account, body, env, refuse }) {
  const { accessToken } = body;
  if (typeof accessToken !== 'string' || !/^[\x21-\x7e]{1,4096}$/.test(accessToken)) {
    refuse(400, 'bad_google_token');
  }
  let res;
  let person;
  try {
    res = await fetch(PEOPLE, {
      headers: { authorization: `Bearer ${accessToken}` },
      signal: AbortSignal.timeout(10_000),
    });
    person = await res.json();
  } catch {
    refuse(502, 'google');
  }
  if (!res.ok) {
    const off = person?.error?.details?.some((d) => d?.reason === 'SERVICE_DISABLED');
    if (off) refuse(503, 'age_not_set_up');
    // (401 or 403: the player left the permission out. Not our own 401, which
    // would sign the app out)
    if (res.status === 401 || res.status === 403) refuse(403, 'age_not_shared');
    refuse(502, 'google');
  }
  // the one Google asked about has to be the one signed in here
  const { google } = await env.DB.prepare('SELECT google FROM accounts WHERE id = ?')
    .bind(account)
    .first();
  const ids = [
    person?.resourceName?.replace?.(/^people\//, ''),
    ...(person?.metadata?.sources ?? []).filter((s) => s?.type === 'PROFILE').map((s) => s.id),
  ];
  if (!ids.includes(google)) refuse(403, 'other_account');

  const adult = grown(person.ageRanges);
  if (!adult) return forget({ account, env });
  await env.DB.prepare('UPDATE accounts SET adult = 1 WHERE id = ?').bind(account).run();
  return { adult };
}

/** Only a clear yes: an age that Google does not know, or does not give, is none. */
const grown = (ranges) =>
  Array.isArray(ranges) && ranges.length > 0 && ranges.every((r) => GROWN.includes(r?.ageRange));

/** Switches the words off, and leaves the versus games of them not finished. */
async function forget({ account, env }) {
  await env.DB.batch([
    env.DB.prepare('UPDATE accounts SET adult = 0 WHERE id = ?').bind(account),
    env.DB.prepare(
      `DELETE FROM match_players WHERE account = ? AND done IS NULL
         AND match IN (SELECT id FROM matches WHERE adult)`,
    ).bind(account),
  ]);
  return { adult: false };
}
