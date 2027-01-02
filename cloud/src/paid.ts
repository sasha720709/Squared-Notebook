import { createHash, X509Certificate } from 'node:crypto';

// Who pays. Apple takes the money, and signs what it says about a subscription: the app brings that along, and Apple sends it here
// itself when something changes. No name and no number of a card comes with it.

/** What Apple says about a subscription. `id` is ours, made of Apple's: always the same for the same subscription. */
export type Deal = {
  id: string;
  /** This one payment. */
  payment: string;
  until: number;
  /** When Apple signed this. */
  at: number;
  /** The money was given back, or it was taken out of the family. */
  ended?: number;
  /** Paid with play money, in TestFlight or by who checks the app at Apple. */
  play?: true;
};
type Apple = { APPLE_ROOT: string; APPLE_APPS: string; PLANS: string };

/** The marks that Apple puts on the two certificates that sign what is sold in the App Store: 1.2.840.113635.100.6.11.1 and …6.2.1. */
const marks = ['060a2a864886f76364060b01', '060a2a864886f76364060201'].map((mark) => Buffer.from(mark, 'hex'));

/** What it says, if it really comes from Apple. */
async function signed(text: unknown, { APPLE_ROOT }: Apple): Promise<any> {
  if (typeof text !== 'string' || text.length > 60_000) return null;
  const [head, body, sign, more] = text.split('.');
  if (!sign || more !== undefined) return null;
  try {
    const [about, said] = [head, body].map((part) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8')));
    if (about.alg !== 'ES256' || !Array.isArray(about.x5c) || about.x5c.length !== 3) return null;
    // Each one is vouched for by the next, and the last is Apple's own.
    const chain = about.x5c.map((one: string) => new X509Certificate(Buffer.from(one, 'base64'))) as X509Certificate[], [leaf, middle, root] = chain, at = said.signedDate;
    if (root.fingerprint256.replaceAll(':', '') !== APPLE_ROOT.replaceAll(':', '').toUpperCase()) return null;
    if (!middle.ca || middle.issuer !== root.subject || leaf.issuer !== middle.subject || !middle.verify(root.publicKey) || !leaf.verify(middle.publicKey)) return null;
    if (![leaf, middle].every((one, n) => one.raw.includes(marks[n]))) return null;
    if (typeof at !== 'number' || at > Date.now() + 10 * 60_000 || !chain.every((one) => Date.parse(one.validFrom) <= at && at <= Date.parse(one.validTo))) return null;
    const curve = { name: 'ECDSA', namedCurve: 'P-256' }, key = await crypto.subtle.importKey('spki', leaf.publicKey.export({ type: 'spki', format: 'der' }) as Uint8Array<ArrayBuffer>, curve, false, ['verify']);
    return await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, key, Buffer.from(sign, 'base64url'), new TextEncoder().encode(`${head}.${body}`)) ? said : null;
  } catch { return null; }
}

/** A subscription of ours, as the app has it from Apple. Who tries the app out in TestFlight, and who checks it at Apple, pays with play money: that counts too. */
export async function deal(text: unknown, env: Apple): Promise<Deal | null> {
  const said = await signed(text, env);
  if (!said || !env.APPLE_APPS.split(' ').includes(said.bundleId) || !env.PLANS.split(' ').includes(said.productId)) return null;
  if (typeof said.originalTransactionId !== 'string' || typeof said.transactionId !== 'string' || typeof said.expiresDate !== 'number') return null;
  const hash = (what: string) => createHash('sha256').update(`${said.environment}:${what}`).digest('hex').slice(0, 32);
  return { id: hash(said.originalTransactionId), payment: hash(said.transactionId), until: said.expiresDate, at: said.signedDate, ...said.environment !== 'Production' && { play: true }, ...typeof said.revocationDate === 'number' && { ended: said.revocationDate } };
}

/** What Apple sends by itself: it was renewed, it ended, or the money was given back. Nothing if it isn't from Apple. */
export async function news(text: unknown, env: Apple): Promise<{ deal: Deal | null } | null> {
  const said = await signed(text, env);
  if (!said) return null;
  const about = await deal(said.data?.signedTransactionInfo, env);
  if (!about) return { deal: null };
  // The card didn't work, and Apple tries it again for a while: until then everything goes on.
  const late = (await signed(said.data.signedRenewalInfo, env))?.gracePeriodExpiresDate;
  return { deal: typeof late === 'number' && !about.ended ? { ...about, until: Math.max(about.until, late) } : about };
}
