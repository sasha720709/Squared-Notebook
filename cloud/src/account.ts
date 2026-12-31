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
  return { id: account, device: { key: lock(MASTER, account), account: true } };
}
export const keyFor = ({ MASTER }: Ours, account: string) => lock(MASTER!, account);

type Claims = { iss?: string; aud?: string; sub?: string; exp?: number; nonce?: string };
let known: { at: number; keys: (JsonWebKey & { kid?: string })[] } | undefined;

/** Who somebody is, as Apple says it: always the same for the same person in our apps, and nothing else. Nothing if Apple didn't say it. */
export async function apple(token: string, nonce: string, from: string, apps: string[]): Promise<string | null> {
  const [head, body, sign, more] = token.split('.');
  if (!sign || more !== undefined) return null;
  let about: { kid?: string; alg?: string }, claims: Claims;
  try { [about, claims] = [head, body].map((part) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8'))); } catch { return null; }
  if (about.alg !== 'RS256') return null;
  const key = async () => known?.keys.find((one) => one.kid === about.kid);
  // Apple changes its keys now and then.
  if (!known || known.at < Date.now() - 24 * 3600_000 || !await key() && known.at < Date.now() - 60_000) {
    const answer = await fetch(from + '/auth/keys');
    if (!answer.ok) throw new Error('Apple gives no keys: ' + answer.status);
    known = { at: Date.now(), keys: (await answer.json<{ keys: (JsonWebKey & { kid?: string })[] }>()).keys };
  }
  const theirs = await key();
  if (!theirs) return null;
  const rsa = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
  const right = await crypto.subtle.verify(rsa, await crypto.subtle.importKey('jwk', theirs, rsa, false, ['verify']), Buffer.from(sign, 'base64url'), new TextEncoder().encode(`${head}.${body}`));
  const fits = claims.iss === 'https://appleid.apple.com' && apps.includes(claims.aud ?? '') && (claims.exp ?? 0) * 1000 > Date.now() && claims.nonce === createHash('sha256').update(nonce).digest('hex');
  return right && fits && claims.sub ? claims.sub : null;
}
