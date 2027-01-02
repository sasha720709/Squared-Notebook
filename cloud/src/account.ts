import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import type { Device, Key } from './lock';

// Accounts. Each device that signed in has a key ring of its own: the account, a number of its own and a sign that only this cloud can
// make. So nothing has to be looked up to know who asks.

/** Our own secret. Everything that is kept for accounts can be opened only with it. */
type Ours = { MASTER?: string };
const made = (ours: string, what: string) => createHmac('sha256', ours).update(what).digest('base64url');
const lock = (ours: string, account: string): Key => made(ours, 'lock:' + account);

export const ring = ({ MASTER }: Ours, account: string, device: string) => `${account}.${device}.${made(MASTER!, `device:${account}.${device}`)}`;

export function opened({ MASTER }: Ours, token: string): { id: string; device: Device } | null {
  const [, account, device, sign] = token.match(/^([0-9a-f]{32})\.([0-9a-f]{16})\.([A-Za-z0-9_-]{43})$/) ?? [];
  if (!MASTER || !sign || !timingSafeEqual(Buffer.from(sign), Buffer.from(made(MASTER, `device:${account}.${device}`)))) return null;
  return { id: account, device: { key: lock(MASTER, account), account: true, name: device } };
}
export const keyFor = ({ MASTER }: Ours, account: string) => lock(MASTER!, account);

type Claims = { iss?: string; aud?: string; sub?: string; exp?: number; nonce?: string };
type Lock = JsonWebKey & { kid?: string };
/** Somebody who can say who a person is: where their keys are, what they call themselves, and for which apps of ours it has to be. */
export type Giver = { keys: string; names: string[]; apps: string };
const known = new Map<string, { at: number; keys: Lock[] }>();

async function keys(from: string, kid: string | undefined): Promise<Lock | undefined> {
  const mine = () => known.get(from)?.keys.find((one) => one.kid === kid), at = known.get(from)?.at ?? 0;
  // They change their keys now and then.
  if (at < Date.now() - 24 * 3600_000 || !mine() && at < Date.now() - 60_000) {
    const answer = await fetch(from);
    if (!answer.ok) throw new Error(`No keys from ${new URL(from).host}: ${answer.status}`);
    known.set(from, { at: Date.now(), keys: (await answer.json<{ keys: Lock[] }>()).keys });
  }
  return mine();
}

// Who comes in with Apple gives this app a permit there. When the account is deleted it has to be given back, which takes a key from
// Apple (the secrets APPLE_KEY, APPLE_KEY_ID and APPLE_TEAM). Without them everything else works all the same.

export type Permits = { APPLE_KEYS: string; APPLE_APPS: string; APPLE_KEY?: string; APPLE_KEY_ID?: string; APPLE_TEAM?: string };

async function atApple(env: Permits, what: 'token' | 'revoke', more: Record<string, string>): Promise<Response | null> {
  if (!env.APPLE_KEY || !env.APPLE_KEY_ID || !env.APPLE_TEAM) return null;
  const [app] = env.APPLE_APPS.split(' '), now = Math.floor(Date.now() / 1000), curve = { name: 'ECDSA', namedCurve: 'P-256' };
  const text = [{ alg: 'ES256', kid: env.APPLE_KEY_ID.trim() }, { iss: env.APPLE_TEAM.trim(), iat: now, exp: now + 300, aud: 'https://appleid.apple.com', sub: app }].map((part) => Buffer.from(JSON.stringify(part)).toString('base64url')).join('.');
  const key = await crypto.subtle.importKey('pkcs8', Buffer.from(env.APPLE_KEY.replace(/-----[^-]+-----|\s/g, ''), 'base64'), curve, false, ['sign']);
  const sign = Buffer.from(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(text))).toString('base64url');
  return fetch(new URL(what, env.APPLE_KEYS), { method: 'POST', body: new URLSearchParams({ client_id: app, client_secret: `${text}.${sign}`, ...more }) });
}

/** The permit, for the code that the app got when somebody signed in. It works once and for five minutes. */
export async function permit(code: string, env: Permits): Promise<string | null> {
  const answer = await atApple(env, 'token', { grant_type: 'authorization_code', code });
  return answer?.ok ? (await answer.json<{ refresh_token?: string }>()).refresh_token ?? null : null;
}

/** Given back: the app is gone from the list in their Apple Account. */
export async function giveBack(permit: string, env: Permits) {
  for (let n = 0; n < 3; n++) {
    try { if ((await atApple(env, 'revoke', { token: permit, token_type_hint: 'refresh_token' }))?.ok !== false) return; } catch { /* Apple can't be reached. */ }
    await new Promise((done) => setTimeout(done, 2000));
  }
}

/** Who somebody is, as Apple or Google says it: always the same for the same person in our apps, and nothing else. Nothing if they didn't say it. */
export async function said(token: string, nonce: string, by: Giver): Promise<string | null> {
  const [head, body, sign, more] = token.split('.');
  if (!sign || more !== undefined) return null;
  let about: { kid?: string; alg?: string }, claims: Claims;
  try { [about, claims] = [head, body].map((part) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8'))); } catch { return null; }
  if (about.alg !== 'RS256') return null;
  const theirs = await keys(by.keys, about.kid);
  if (!theirs) return null;
  const rsa = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
  const right = await crypto.subtle.verify(rsa, await crypto.subtle.importKey('jwk', theirs, rsa, false, ['verify']), Buffer.from(sign, 'base64url'), new TextEncoder().encode(`${head}.${body}`));
  const fits = by.names.includes(claims.iss ?? '') && !!claims.aud && by.apps.split(' ').includes(claims.aud) && (claims.exp ?? 0) * 1000 > Date.now() && claims.nonce === createHash('sha256').update(nonce).digest('hex');
  return right && fits && claims.sub ? claims.sub : null;
}
