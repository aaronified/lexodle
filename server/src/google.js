// Checks the ID token that Google gives a player's device at sign-in, as
// https://developers.google.com/identity/gsi/web/guides/verify-google-id-token
// asks: the signature by Google's own keys, who it is from, who it is for, and
// that it has not run out.

const KEYS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
const ISSUERS = ['https://accounts.google.com', 'accounts.google.com'];
const LEEWAY = 60; // seconds a clock may be off

// Google's public keys, until they run out. They are the same for every
// request, so they may outlive one.
let keys = { byId: new Map(), until: 0 };

async function keyFor(kid, now) {
  if (now >= keys.until || !keys.byId.has(kid)) {
    // (a new key is fetched early, but a made-up key ID must not make every
    // request fetch: at most once a minute)
    if (now >= keys.until || now >= keys.fetched + 60_000) {
      const res = await fetch(KEYS_URL);
      if (!res.ok) throw new Error('google keys');
      const age = /max-age=(\d+)/.exec(res.headers.get('cache-control') ?? '');
      const { keys: list } = await res.json();
      keys = {
        byId: new Map(list.map((k) => [k.kid, k])),
        until: now + Number(age?.[1] ?? 300) * 1000,
        fetched: now,
      };
    }
  }
  return keys.byId.get(kid);
}

const bytes = (part) =>
  Uint8Array.from(atob(part.replaceAll('-', '+').replaceAll('_', '/')), (c) =>
    c.charCodeAt(0),
  );
const json = (part) => JSON.parse(new TextDecoder().decode(bytes(part)));

/**
 * The player's permanent Google ID, or null when the token is not a good one
 * for `clientId`. Throws only when Google's keys cannot be had.
 */
export async function googleId(token, clientId, now = Date.now()) {
  if (typeof token !== 'string' || token.length > 4096) return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  let head, claims, signature;
  try {
    head = json(parts[0]);
    claims = json(parts[1]);
    signature = bytes(parts[2]);
  } catch {
    return null;
  }
  if (head?.alg !== 'RS256' || typeof head.kid !== 'string') return null;
  if (!ISSUERS.includes(claims?.iss) || claims.aud !== clientId) return null;
  if (!(claims.exp > now / 1000 - LEEWAY)) return null;
  if (typeof claims.sub !== 'string' || !claims.sub) return null;

  const jwk = await keyFor(head.kid, now);
  if (!jwk) return null;
  const algorithm = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
  const key = await crypto.subtle.importKey(
    'jwk',
    { kty: jwk.kty, n: jwk.n, e: jwk.e },
    algorithm,
    false,
    ['verify'],
  );
  const signed = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
  const good = await crypto.subtle.verify(algorithm, key, signature, signed);
  return good ? claims.sub : null;
}
