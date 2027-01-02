import { env as settings, waitUntil, WorkerEntrypoint } from 'cloudflare:workers';
import { AuthorizationError, CimdFetchError, OAuthProvider, type ConsentDescription, type OAuthHelpers } from '@cloudflare/workers-oauth-provider';
import { about, listed, tools, trouble } from './tools';
import { giveBack, keyFor, opened, permit, ring, said, type Giver, type Permits } from './account';
import { keyOf, type Device, type Key } from './lock';
import { codes, inside, stranger, type Answer, type Outcome, type Page, type Shot } from './person';
import { deal, news } from './paid';
import { kinds, type Kind } from './vault';
export { Codes, Person } from './person';

type Env = Cloudflare.Env & Permits & { OAUTH_PROVIDER: OAuthHelpers };
const origin = settings.ORIGIN, sold: string = settings.SOLD;

// Claude

type Call = { jsonrpc?: string; id?: string | number | null; method?: string; params?: Record<string, any> };
const versions = ['2025-11-25', '2025-06-18', '2025-03-26'];

/** The connector: every request is one message with one answer. */
export class Connector extends WorkerEntrypoint<Env, { person: string; key?: Key }> {
  override async fetch(request: Request): Promise<Response> {
    if (request.method !== 'POST') return new Response(null, { status: 405, headers: { Allow: 'POST' } });
    if (large(request, 900_000)) return new Response(null, { status: 413 });
    let call: Call | Call[];
    try { call = await request.json(); } catch { return Response.json(wrong(null, -32700, 'This is not JSON.'), { status: 400 }); }
    if (Array.isArray(call)) {
      const all = (await Promise.all(call.slice(0, 20).map((one) => this.hear(one)))).filter((one) => one !== null);
      return all.length ? Response.json(all) : new Response(null, { status: 202 });
    }
    const said = await this.hear(call);
    return said ? Response.json(said) : new Response(null, { status: 202 });
  }

  private async hear(call: Call): Promise<object | null> {
    if (!call || typeof call !== 'object' || typeof call.method !== 'string') return wrong(null, -32600, 'This is not a request.');
    const id = call.id;
    // Something that is only told needs no answer.
    if (id === undefined || id === null) return null;
    const right = (result: object) => ({ jsonrpc: '2.0', id, result });
    switch (call.method) {
      case 'initialize': {
        const asked = call.params?.protocolVersion;
        return right({
          protocolVersion: versions.includes(asked) ? asked : versions[0],
          capabilities: { tools: {} },
          serverInfo: { name: 'open-write', title: 'Open Write', version: '1.0.0' },
          instructions: about,
        });
      }
      case 'ping': return right({});
      case 'tools/list': return right({ tools: listed });
      case 'tools/call': {
        const tool = tools.find((one) => one.name === call.params?.name);
        if (!tool) return wrong(id, -32602, 'There is no such tool.');
        const input = call.params?.arguments ?? {}, wrongly = trouble(tool, input);
        if (wrongly) return right({ content: [{ type: 'text', text: wrongly }], isError: true });
        // The types of calls between the two can't say what the app keeps in `sight`.
        const who = this.ctx.props.person, me = await settled(this.env, who);
        // Whoever was connected before there were keys has none. The one of an account can be made here.
        const key = this.ctx.props.key ?? (this.env.MASTER ? await me.opens({ key: keyFor(this.env, who), account: true }) : undefined);
        const outcome = (await me.act({ app: tool.app, waits: tool.waits, title: tool.title }, input, key)) as unknown as Outcome;
        return right({
          content: [
            { type: 'text', text: outcome.said },
            ...outcome.shots.flatMap((shot) => [{ type: 'text', text: `The picture “${shot.name}”:` }, { type: 'image', data: shot.picture, mimeType: 'image/jpeg' }]),
          ],
          isError: outcome.failed ?? false,
        });
      }
      default: return wrong(id, -32601, 'This is not known here.');
    }
  }
}

/** More than anybody needs. */
const large = (request: Request, most: number) => Number(request.headers.get('Content-Length') ?? 0) > most;
const wrong = (id: string | number | null, code: number, message: string) => ({ jsonrpc: '2.0', id, error: { code, message } });
const person = (env: Env, id: string) => { const space = inside(env.PERSON, env.PLACE); return space.get(space.idFromName(id)); };

/** Who was connected before 2027 was kept outside the European Union: the connection moves in. Can go once nobody has an app from then. */
async function settled(env: Env, id: string) {
  const me = person(env, id);
  if (!env.PLACE || await me.isLinked()) return me;
  const before = env.PERSON.get(env.PERSON.idFromName(id));
  if (await before.isLinked()) { await me.link(false); await before.forget(); }
  return me;
}

// The app

/** Who asks. A device without an account has a long secret that only it knows: who somebody is follows from it, and nothing else is known about them. */
async function known(request: Request, env: Env): Promise<{ id: string; device: Device } | null> {
  const token = request.headers.get('Authorization')?.match(/^Bearer ([A-Za-z0-9_.-]{43,120})$/)?.[1];
  if (!token) return null;
  if (token.includes('.')) return opened(env, token);
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode('open-write:' + token)));
  return { id: hex(hash.slice(0, 16)), device: { key: keyOf(token), account: false } };
}
const hex = (bytes: Uint8Array) => [...bytes].map((byte) => byte.toString(16).padStart(2, '0')).join('');
const fine = (shot: any): shot is Shot => typeof shot?.name === 'string' && shot.name.length <= 40 && typeof shot.picture === 'string';
/** Whether one can subscribe in the app that asks. Those from before there was anything to buy don't say. */
const sells = (request: Request) => { const said = request.headers.get('X-Sells'); return said === null ? undefined : said === '1'; };
const empty = (status: number) => new Response(null, { status });
const body = async (request: Request) => { try { return await request.json<any>(); } catch { return null; } };

async function app(request: Request, env: Env, path: string): Promise<Response> {
  const who = await known(request, env);
  try {
    if (path === '/app/account' && request.method === 'POST') return await signIn(request, env, who);
    if (!who) return empty(401);
    return path.startsWith('/app/cloud') ? await cloud(request, env, path, who.id, who.device) : await claude(request, env, path, who.id, who.device);
  } catch (error) {
    if (String(error).includes(stranger)) return empty(401);
    throw error;
  }
}

/** Claude's keys stop working. */
async function revoke(env: Env, id: string) {
  let cursor: string | undefined;
  do {
    const grants = await env.OAUTH_PROVIDER.listUserGrants(id, { cursor });
    for (const grant of grants.items) await env.OAUTH_PROVIDER.revokeGrant(grant.id, id);
    cursor = grants.cursor;
  } while (cursor);
}

const givers = (env: Env): Record<string, Giver> => ({
  apple: { keys: env.APPLE_KEYS, names: ['https://appleid.apple.com'], apps: env.APPLE_APPS },
  google: { keys: env.GOOGLE_KEYS, names: ['https://accounts.google.com', 'accounts.google.com'], apps: env.GOOGLE_APPS },
});

/**
 * The first time this makes the account. If Claude is connected to this device already, it stays so. Who is signed in already gets another
 * way into the same account.
 */
async function signIn(request: Request, env: Env, who: { id: string; device: Device } | null): Promise<Response> {
  if (!env.MASTER || !env.FILES) return empty(501);
  const sent = await body(request), by = ['apple', 'google'].find((one) => sent?.[one]), proof = by && sent[by];
  if (!by || typeof proof.token !== 'string' || proof.token.length > 8000 || typeof proof.nonce !== 'string' || proof.nonce.length < 20) return empty(400);
  const sub = await said(proof.token, proof.nonce, givers(env)[by]);
  if (!sub) return empty(403);
  const door = `${by}:` + hex(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${by}:${sub}`))));
  const answer = (account: string, key: Key) => {
    // Nobody has to wait for that, and without it everything works all the same.
    if (by === 'apple' && typeof proof.code === 'string' && proof.code.length < 2000) waitUntil(permit(proof.code, env).then((one) => one ? person(env, account).permitted({ key: keyFor(env, account), account: true }, one) : undefined).catch(() => {}));
    return Response.json({ account, key, token: ring(env, account, hex(crypto.getRandomValues(new Uint8Array(8)))) });
  };
  // An account that was deleted meanwhile doesn't count.
  const key = who?.device.account && await person(env, who.id).opens(who.device);
  if (who && key) {
    // It leads into another account, with notebooks of its own. Two accounts never become one by themselves.
    return await codes(env).door(door, who.id) === who.id ? answer(who.id, key) : empty(409);
  }
  const before = who && !who.device.account && await (await settled(env, who.id)).isLinked() ? who : null, fresh = before?.id ?? hex(crypto.getRandomValues(new Uint8Array(16)));
  const account = await codes(env).door(door, fresh), lock = await person(env, account).enroll(keyFor(env, account), before?.id === account ? before.device : undefined);
  // This device was connected by itself before, and the account is another one: Claude has to be connected to that.
  if (before && before.id !== account) { await person(env, before.id).forget(); await revoke(env, before.id); }
  return answer(account, lock);
}

// Whole notebooks

const isId = (id: unknown): id is string => typeof id === 'string' && /^[A-Za-z0-9-]{1,60}$/.test(id);
const isBlob = (id: unknown): id is string => typeof id === 'string' && /^[0-9a-f]{32}$/.test(id);
const isKind = (kind: unknown): kind is Kind => kinds.includes(kind as Kind);
const base64 = (part: ArrayBuffer | Uint8Array) => Buffer.from(part as ArrayBuffer).toString('base64');
const unpacked = (text: unknown) => typeof text === 'string' ? new Uint8Array(Buffer.from(text, 'base64')) : undefined;

async function cloud(request: Request, env: Env, path: string, id: string, device: Device): Promise<Response> {
  if (!device.account || !env.FILES) return empty(403);
  const me = person(env, id), ask = new URL(request.url).searchParams, [, , , what, kind, thing] = path.split('/'), number = (name: string) => Math.max(Number(ask.get(name)) || 0, 0), paid = () => me.paid(sells(request));
  switch (`${request.method} ${what ?? ''}`) {
    case 'GET ': {
      const { rev, more, things } = await me.things(device, number('since'));
      return Response.json({ rev, more, linked: await me.isLinked(), paid: await paid(), things: things.map((one) => ({ ...one, value: one.value && base64(one.value) })) });
    }
    case 'DELETE ': {
      const permit = await me.permit(device);
      await codes(env).close(id);
      await me.leave(device);
      await revoke(env, id);
      if (permit) waitUntil(giveBack(permit, env));
      return empty(204);
    }
    case 'POST missing': {
      const blobs = (await body(request))?.blobs;
      if (!Array.isArray(blobs) || blobs.length > 20_000 || !blobs.every(isBlob)) return empty(400);
      return Response.json({ missing: await me.lacks(device, blobs) });
    }
    case 'PUT blob': {
      const size = Number(request.headers.get('Content-Length'));
      if (!isBlob(kind) || !request.body || !(size > 0)) return empty(400);
      if (size > 95_000_000) return empty(413);
      if (await me.holds(device, kind)) return empty(204);
      if (!await paid()) return empty(402);
      if (!await me.fits(device, size)) return empty(507);
      // It goes through as it is, and is locked already.
      await env.FILES.put(`${id}/${kind}`, request.body);
      await me.arrived(device, kind, size);
      return empty(204);
    }
    case 'GET blob': {
      if (!isBlob(kind) || !await me.holds(device, kind)) return empty(404);
      // Often only some of what lies in it is needed.
      const [, from, to] = request.headers.get('Range')?.match(/^bytes=(\d{1,12})-(\d{1,12})$/)?.map(Number) ?? [], part = from !== undefined && to >= from ? { offset: from, length: to - from + 1 } : undefined;
      const found = await env.FILES.get(`${id}/${kind}`, { range: part });
      return found ? new Response(found.body, { status: part ? 206 : 200, headers: { 'Content-Type': 'application/octet-stream', 'Cache-Control': 'no-store', ...part && { 'Content-Range': `bytes ${from}-${Math.min(to, found.size - 1)}/${found.size}` } } }) : empty(404);
    }
    case 'PUT thing': {
      if (large(request, 12_000_000)) return empty(413);
      const sent = await body(request), head = unpacked(sent?.head), value = unpacked(sent?.value), pages = unpacked(sent?.pages);
      if (!isKind(kind) || !isId(thing) || !head || !value || !Array.isArray(sent.blobs) || !sent.blobs.every(isBlob)) return empty(400);
      if (value.length > 1_800_000 || head.length > 20_000) return empty(413);
      if (!await paid()) return empty(402);
      const done = await me.put(device, kind, thing, { base: number('base'), head, value, blobs: sent.blobs, pages });
      return Response.json(done, { status: 'rev' in done ? 200 : 'now' in done ? 409 : 422 });
    }
    case 'DELETE thing': {
      if (!isKind(kind) || !isId(thing)) return empty(400);
      const done = await me.remove(device, kind, thing, number('base'));
      return Response.json(done, { status: 'now' in done ? 409 : 200 });
    }
    case 'GET older': {
      if (!isKind(kind) || thing !== undefined && !isId(thing)) return empty(400);
      return Response.json({ versions: (await me.older(device, kind, thing)).map((one) => ({ ...one, value: base64(one.value) })) });
    }
    // What the app has from Apple. It brings it after signing in, and whenever there is something new.
    case 'POST paid': {
      const about = await deal((await body(request))?.proof, env);
      if (!about) return empty(403);
      if (!await me.opens(device)) return empty(401);
      const owner = await codes(env).owner(about.id, id);
      // The same person came in another way before: the app says which one.
      if (owner !== id) return Response.json({ ways: await codes(env).ways(owner) }, { status: 409 });
      await me.pays(about);
      return Response.json({ paid: await paid() });
    }
    case 'POST even': {
      await me.even(device, number('since'));
      return empty(204);
    }
    default: return empty(404);
  }
}

// What the app does for Claude

async function claude(request: Request, env: Env, path: string, id: string, device: Device): Promise<Response> {
  if (large(request, 4_000_000)) return empty(413);
  const me = path === '/app/socket' || path === '/app/state' ? await settled(env, id) : person(env, id);
  switch (`${request.method} ${path}`) {
    case 'POST /app/code':
      // Connecting Claude is for subscribers.
      if (device.account ? !await me.paid(sells(request)) : sold === 'yes' || sold && sells(request)) return empty(402);
      return Response.json({ code: await codes(env).make(id, await me.invite(device)), seconds: 600, connector: `${origin}/mcp` });
    case 'GET /app/socket': {
      if (request.headers.get('Upgrade') !== 'websocket') return new Response(null, { status: 426 });
      if (await me.shallCheck() && !(await env.OAUTH_PROVIDER.listUserGrants(id, { limit: 1 })).items.length) await me.unlink();
      const passed = new Request(request);
      passed.headers.set('X-Device', JSON.stringify(device));
      return me.fetch(passed);
    }
    case 'GET /app/state': return Response.json({ linked: await me.isLinked(), account: device.account, ...device.account && { ways: await codes(env).ways(id), paid: await me.paid(sells(request)) } });
    case 'PUT /app/page': {
      const page = await body(request) as Page | null;
      if (typeof page?.said !== 'string' || (page.shot && !fine(page.shot)) || !['string', 'undefined'].includes(typeof page.library) || !['string', 'undefined'].includes(typeof page.setup)) return new Response(null, { status: 400 });
      return new Response(null, { status: await me.keep(device, { said: page.said, shot: page.shot, library: page.library, setup: page.setup }) });
    }
    case 'POST /app/answer': {
      const answer = await body(request) as Answer | null;
      if (typeof answer?.id !== 'string' || typeof answer.said !== 'string' || !(answer.shots ?? []).every(fine)) return new Response(null, { status: 400 });
      await me.answer(device, { id: answer.id, said: answer.said, shots: answer.shots });
      return new Response(null, { status: 204 });
    }
    case 'DELETE /app': {
      await me.forget();
      await revoke(env, id);
      return new Response(null, { status: 204 });
    }
    default: return new Response(null, { status: 404 });
  }
}

/** Apple says by itself what becomes of a subscription, also when nobody opens the app. It asks for no key: what it sends is signed. */
async function apple(request: Request, env: Env): Promise<Response> {
  if (request.method !== 'POST' || large(request, 200_000)) return empty(400);
  const said = await news((await body(request))?.signedPayload, env);
  if (!said) return empty(403);
  // Nobody has brought it yet: then the app does.
  const account = said.deal && await codes(env).whose(said.deal.id);
  if (account) await person(env, account).pays(said.deal!);
  return empty(200);
}

// Connecting: the page where the code is typed

const escape = (text: string) => text.replace(/[&<>"']/g, (sign) => `&#${sign.charCodeAt(0)};`);

const sheet = (inside: string) => `<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Open Write</title>
<style>
  :root { color-scheme: light dark; --ground: #f7f3ee; --card: #fff; --ink: #1d1b19; --quiet: #6d665f; --line: #d9d2ca }
  @media (prefers-color-scheme: dark) { :root { --ground: #171614; --card: #232120; --ink: #f2eeea; --quiet: #a39c94; --line: #45413d } }
  * { box-sizing: border-box } body { margin: 0; min-height: 100dvh; display: grid; place-items: center; padding: 24px; background: var(--ground); color: var(--ink); font: 17px/1.5 -apple-system, system-ui, sans-serif }
  main { width: 100%; max-width: 420px; background: var(--card); border-radius: 24px; padding: 32px 28px } h1 { font-size: 24px; line-height: 1.25; margin: 0 0 12px } p { margin: 0 0 16px } .quiet { color: var(--quiet); font-size: 15px }
  a { color: inherit } .wrong { color: #c2412f; font-weight: 600 } label { display: block; font-weight: 600; margin: 20px 0 8px }
  input[name=code] { width: 100%; font: 600 26px/1 ui-monospace, monospace; letter-spacing: .12em; text-align: center; text-transform: uppercase; padding: 16px 8px; border-radius: 14px; border: 1.5px solid var(--line); background: transparent; color: inherit }
  button { width: 100%; font: inherit; font-weight: 600; min-height: 50px; border-radius: 14px; border: 0; margin-top: 12px; background: var(--ink); color: var(--card); cursor: pointer } button.no { background: transparent; color: var(--quiet) }
</style><main>${inside}</main></html>`;

function ask(details: ConsentDescription, handle: string, trouble = ''): string {
  const name = escape(details.clientName), from = details.clientDomain ? ` (${escape(details.clientDomain)})` : '';
  return sheet(`<h1>Connect ${name} to Open Write</h1>
<p>${name}${from} will see the page you have open and your notebooks, and can point at places, make, rename and move things, change how the app is set up, and put notebooks into the trash. It can never change your handwriting.</p>
<p class="quiet">Access goes to <b>${escape(details.redirectHost)}</b>. You can end it at any time in Open Write. <a href="https://open-write.app/privacy/">Privacy policy</a></p>
${details.redirectIsLoopback ? '<p class="wrong">This gives access to a program on this computer. Go on only if you have just started this there.</p>' : ''}
${trouble ? `<p class="wrong" role="alert">${escape(trouble)}</p>` : ''}
<form method="post"><input type="hidden" name="handle" value="${escape(handle)}">
<label for="code">The code from “Connect to Claude” in the app</label>
<input id="code" name="code" autocomplete="one-time-code" autocapitalize="characters" spellcheck="false" maxlength="12" placeholder="XXXX-XXXX" autofocus>
<button name="decision" value="yes">Connect</button><button class="no" name="decision" value="no" formnovalidate>Not now</button></form>
<script>let sent = false; onsubmit = (event) => { if (sent) event.preventDefault(); sent = true; }; onpageshow = () => { sent = false; };</script>`);
}

const show = (html: string, headers = new Headers(), status = 200) => {
  headers.set('Content-Type', 'text/html; charset=utf-8');
  // The only script is ours: a second tap doesn't send the page twice.
  const ours = crypto.randomUUID();
  headers.append('Content-Security-Policy', `default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-${ours}'; base-uri 'none'`);
  return new Response(html.replace('<script>', `<script nonce="${ours}">`), { status, headers });
};

async function authorize(request: Request, env: Env): Promise<Response> {
  const oauth = env.OAUTH_PROVIDER;
  try {
    const page = async (trouble?: string) => {
      const asked = await oauth.parseAuthRequest(new Request(request.url, { headers: request.headers })), details = await oauth.describeConsent(asked), consent = await oauth.beginConsent(asked);
      return show(ask(details, consent.handle, trouble), consent.headers);
    };
    if (request.method === 'GET') return await page();
    if (request.method !== 'POST') return new Response(null, { status: 405 });
    const form = await request.formData(), handle = String(form.get('handle'));
    if (form.get('decision') !== 'yes') return new Response(null, { status: 302, headers: (await oauth.denyConsent(request, handle)).headers });
    // First that the page is really ours, then the code: it works only once.
    const approved = await oauth.approveConsent(request, handle), { clientId, codeChallenge, state } = approved.request;
    const found = await codes(env).take(String(form.get('code')), request.headers.get('CF-Connecting-IP') ?? 'here', JSON.stringify([clientId, codeChallenge, state]));
    if (!found.person) return await page(found.tooMany ? 'That was too often. Wait ten minutes and try again.' : 'This code isn’t right, or it is older than ten minutes. Take a new one in the app.');
    const { redirectTo } = await oauth.completeAuthorization({ request: approved.request, userId: found.person, metadata: {}, scope: approved.request.scope, props: { person: found.person, key: found.key } });
    await person(env, found.person).link();
    approved.headers.set('Location', redirectTo);
    return new Response(null, { status: 302, headers: approved.headers });
  } catch (error) {
    if (error instanceof AuthorizationError && error.redirectTo) return Response.redirect(error.redirectTo, 302);
    if (error instanceof AuthorizationError || error instanceof CimdFetchError) return show(sheet('<h1>That didn’t work</h1><p>This page is too old or was opened in another way. Go back to Claude and connect again.</p>'), undefined, 400);
    throw error;
  }
}

const pages: ExportedHandler<Env> = {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === '/authorize') return authorize(request, env);
    if (path === '/app' || path.startsWith('/app/')) return app(request, env, path);
    if (path === '/apple') return apple(request, env);
    if (path === '/') return show(sheet('<h1>Open Write</h1><p>This is where Claude and the app Open Write meet. You turn it on in the app: in its settings, tap “Your AI”, then “In your Claude app”.</p>'));
    return new Response(null, { status: 404 });
  },
};

/** One for each address: Claude wants to find exactly the address that it was given. */
const entrance = (origin: string) => new OAuthProvider<Env>({
  apiRoute: '/mcp',
  apiHandler: Connector,
  defaultHandler: pages as any,
  authorizeEndpoint: '/authorize',
  tokenEndpoint: '/oauth/token',
  // Claude names itself by a document. Others may still register.
  clientRegistrationEndpoint: '/oauth/register',
  clientIdMetadataDocumentEnabled: true,
  scopesSupported: ['notebooks', 'offline_access'],
  requiredScopes: ['notebooks'],
  resourceMetadata: { resource: `${origin}/mcp`, authorization_servers: [origin], resource_name: 'Open Write' },
  // Whoever uses it stays connected. After three months without it, it has to be connected again. Each renewal is written down twice, and
  // only so much may be written in a day. Ending it in the app still counts at once: `act` looks each time.
  accessTokenTTL: 7 * 24 * 3600,
  // Whoever was connected before there were keys gets one here.
  async tokenExchangeCallback({ grantType, props, env }) {
    if (grantType !== 'refresh_token' || !props?.person || props.key) return;
    const key = await person(env, props.person).handOver();
    return key ? { newProps: { ...props, key } } : undefined;
  },
  refreshTokenTTL: 90 * 24 * 3600,
  refreshTokenIdleTTL: 90 * 24 * 3600,
});

const main = entrance(settings.ORIGIN), before = settings.BEFORE ? entrance(settings.BEFORE) : undefined;
export default {
  // Whoever connected Claude or got the app before there was an address of our own goes on with the one from then.
  // Each one puts its own helpers into `env`, but only if there are none yet: so it gets one of its own every time.
  fetch: (request, env, ctx) => (before && new URL(request.url).host === new URL(settings.BEFORE).host ? before : main).fetch(request, { ...env }, ctx),
} satisfies ExportedHandler<Env>;
