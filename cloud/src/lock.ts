import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';

/** What is kept for longer than a moment lies here locked. The keys come along with every request, from the app or with Claude's key. */
export type Key = string;
/** Who asks: a device with the key made of its own secret, or an account with the one made of ours. `name`: which device of the account. */
export type Device = { key: Key; account: boolean; name?: string };

export const newKey = (): Key => randomBytes(32).toString('base64url');
/** The key that only this device has. */
export const keyOf = (secret: string): Key => createHash('sha256').update('open-write-lock:' + secret).digest('base64url');

export function seal(key: Key, what: string | Uint8Array): ArrayBuffer {
  const start = randomBytes(12), lock = createCipheriv('aes-256-gcm', Buffer.from(key, 'base64url'), start);
  const body = Buffer.concat([start, lock.update(typeof what === 'string' ? Buffer.from(what, 'utf8') : what), lock.final(), lock.getAuthTag()]);
  return body.buffer.slice(body.byteOffset, body.byteOffset + body.byteLength) as ArrayBuffer;
}

export function unseal(key: Key, sealed: ArrayBuffer): Buffer {
  const all = Buffer.from(sealed), lock = createDecipheriv('aes-256-gcm', Buffer.from(key, 'base64url'), all.subarray(0, 12));
  lock.setAuthTag(all.subarray(-16));
  return Buffer.concat([lock.update(all.subarray(12, -16)), lock.final()]);
}

/** Rows from before anything was locked are plain text. */
export const read = (key: Key, value: ArrayBuffer | string) => typeof value === 'string' ? value : unseal(key, value).toString('utf8');
