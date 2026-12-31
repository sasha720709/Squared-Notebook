import { env as settings, WorkerEntrypoint } from 'cloudflare:workers';
import { AuthorizationError, CimdFetchError, OAuthProvider, type ConsentDescription, type OAuthHelpers } from '@cloudflare/workers-oauth-provider';
import { about, listed, tools } from './tools';
import { keyOf, type Key } from './lock';
import type { Whole } from './library';
import type { Leaf } from './copy';
import type { Answer, Outcome, Page, Shot } from './person';
export { Codes, Person } from './person';

type Env = Cloudflare.Env & { OAUTH_PROVIDER: OAuthHelpers };
const origin = settings.ORIGIN;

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
        const input = call.params?.arguments ?? {}, missing = (tool.required ?? []).filter((key) => input[key] === undefined);
        if (missing.length) return right({ content: [{ type: 'text', text: `Missing: ${missing.join(', ')}.` }], isError: true });
        // The types of calls between the two can't say what the app keeps in `sight`.
        const outcome = (await person(this.env, this.ctx.props.person).act({ app: tool.app, waits: tool.waits, title: tool.title }, input, this.ctx.props.key)) as unknown as Outcome;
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
const person = (env: Env, id: string) => env.PERSON.get(env.PERSON.idFromName(id));
const codes = (env: Env) => env.CODES.get(env.CODES.idFromName('all'));

// The app

/** Each device has a long secret that only it knows. Who somebody is follows from it, and nothing else is known about them. */
async function known(request: Request): Promise<{ id: string; device: Key } | null> {
  const secret = request.headers.get('Authorization')?.match(/^Bearer ([A-Za-z0-9_-]{43,86})$/)?.[1];
  if (!secret) return null;
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode('open-write:' + secret)));
  return { id: [...hash.slice(0, 16)].map((byte) => byte.toString(16).padStart(2, '0')).join(''), device: keyOf(secret) };
}

const fine = (shot: any): shot is Shot => typeof shot?.name === 'string' && shot.name.length <= 40 && typeof shot.picture === 'string';

const isId = (id: unknown): id is string => typeof id === 'string' && /^[A-Za-z0-9-]{1,60}$/.test(id);
const isLeaf = (leaf: any) => isId(leaf?.id) && [leaf.stamp, leaf.about, leaf.text, leaf.found].every((one) => one === undefined || typeof one === 'string');
const isWhole = (whole: any): whole is Whole => [whole?.folders, whole?.books, whole?.files].every((all) => Array.isArray(all) && all.length <= 20_000 && all.every((one) => isId(one?.id) && typeof one.name === 'string'))
  && [...whole.books, ...whole.files].every((one) => typeof one.stamp === 'string') && (whole.open === undefined || isId(whole.open?.book) && Number.isInteger(whole.open.page));

async function app(request: Request, env: Env, path: string): Promise<Response> {
  const who = await known(request);
  if (!who) return new Response(null, { status: 401 });
  const { id, device } = who;
  if (large(request, path.startsWith('/app/book/') ? 8_000_000 : 4_000_000)) return new Response(null, { status: 413 });
  const me = person(env, id), body = async () => { try { return await request.json<any>(); } catch { return null; } };
  const [, , kind, book, leaf] = path.split('/');
  if (request.method === 'PUT' && kind === 'book' && isId(book) && leaf === undefined) {
    const sent = await body() as { stamp: string; pages: Leaf[] } | null;
    if (typeof sent?.stamp !== 'string' || !Array.isArray(sent.pages) || !sent.pages.every(isLeaf)) return new Response(null, { status: 400 });
    const wants = await me.takeBook(device, book, sent.stamp, sent.pages);
    return wants === 'full' ? new Response(null, { status: 507 }) : wants ? Response.json({ wants }) : new Response(null, { status: 409 });
  }
  if (request.method === 'PUT' && kind === 'leaf' && isId(book) && isId(leaf)) {
    const ask = new URL(request.url).searchParams, sight = ask.get('sight') ?? 'null', picture = new Uint8Array(await request.arrayBuffer());
    try { JSON.parse(sight); } catch { return new Response(null, { status: 400 }); }
    if (!picture.length || picture.length > 400_000) return new Response(null, { status: 413 });
    return new Response(null, { status: await me.takeLeaf(device, book, leaf, ask.get('stamp') ?? '', sight, picture) });
  }
  switch (`${request.method} ${path}`) {
    case 'PUT /app/library': {
      const whole = await body() as Whole | null;
      if (!isWhole(whole)) return new Response(null, { status: 400 });
      const wants = await me.takeLibrary(device, whole);
      return wants ? Response.json({ wants }) : new Response(null, { status: 409 });
    }
    case 'DELETE /app/copy':
      await me.dropCopy();
      return new Response(null, { status: 204 });
    case 'POST /app/code':
      return Response.json({ code: await codes(env).make(id, await me.invite(device)), seconds: 600, connector: `${origin}/mcp` });
    case 'GET /app/socket': {
      if (request.headers.get('Upgrade') !== 'websocket') return new Response(null, { status: 426 });
      if (await me.shallCheck() && !(await env.OAUTH_PROVIDER.listUserGrants(id, { limit: 1 })).items.length) await me.unlink();
      const inside = new Request(request);
      inside.headers.set('X-Device', device);
      return me.fetch(inside);
    }
    case 'GET /app/state': return Response.json({ linked: await me.isLinked() });
    case 'PUT /app/page': {
      const page = await body() as Page | null;
      if (typeof page?.said !== 'string' || (page.shot && !fine(page.shot)) || !['string', 'undefined'].includes(typeof page.library)) return new Response(null, { status: 400 });
      return new Response(null, { status: await me.keep(device, { said: page.said, shot: page.shot, library: page.library }) });
    }
    case 'POST /app/answer': {
      const answer = await body() as Answer | null;
      if (typeof answer?.id !== 'string' || typeof answer.said !== 'string' || !(answer.shots ?? []).every(fine)) return new Response(null, { status: 400 });
      await me.answer(device, { id: answer.id, said: answer.said, shots: answer.shots });
      return new Response(null, { status: 204 });
    }
    case 'DELETE /app': {
      await me.forget();
      // Claude's keys stop working too.
      let cursor: string | undefined;
      do {
        const grants = await env.OAUTH_PROVIDER.listUserGrants(id, { cursor });
        for (const grant of grants.items) await env.OAUTH_PROVIDER.revokeGrant(grant.id, id);
        cursor = grants.cursor;
      } while (cursor);
      return new Response(null, { status: 204 });
    }
    default: return new Response(null, { status: 404 });
  }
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
  .wrong { color: #c2412f; font-weight: 600 } label { display: block; font-weight: 600; margin: 20px 0 8px }
  input[name=code] { width: 100%; font: 600 26px/1 ui-monospace, monospace; letter-spacing: .12em; text-align: center; text-transform: uppercase; padding: 16px 8px; border-radius: 14px; border: 1.5px solid var(--line); background: transparent; color: inherit }
  button { width: 100%; font: inherit; font-weight: 600; min-height: 50px; border-radius: 14px; border: 0; margin-top: 12px; background: var(--ink); color: var(--card); cursor: pointer } button.no { background: transparent; color: var(--quiet) }
</style><main>${inside}</main></html>`;

function ask(details: ConsentDescription, handle: string, trouble = ''): string {
  const name = escape(details.clientName), from = details.clientDomain ? ` (${escape(details.clientDomain)})` : '';
  return sheet(`<h1>Connect ${name} to Open Write</h1>
<p>${name}${from} will see the page you have open and your notebooks, and can point at places, make, rename and move things, and put notebooks into the trash. It can never change your handwriting.</p>
<p class="quiet">Access goes to <b>${escape(details.redirectHost)}</b>. You can end it at any time in the settings of Open Write.</p>
${details.redirectIsLoopback ? '<p class="wrong">This gives access to a program on this computer. Go on only if you have just started this there.</p>' : ''}
${trouble ? `<p class="wrong" role="alert">${escape(trouble)}</p>` : ''}
<form method="post"><input type="hidden" name="handle" value="${escape(handle)}">
<label for="code">The code from Settings, “Connect to Claude”, in the app</label>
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
    if (path === '/') return show(sheet('<h1>Open Write</h1><p>This is where Claude and the app Open Write meet. You turn it on in the settings of the app, under “Connect to Claude”.</p>'));
    return new Response(null, { status: 404 });
  },
};

export default new OAuthProvider<Env>({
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
  // Whoever uses it stays connected. After three months without it, it has to be connected again.
  accessTokenTTL: 12 * 3600,
  // Whoever was connected before there were keys gets one here.
  async tokenExchangeCallback({ grantType, props, env }) {
    if (grantType !== 'refresh_token' || !props?.person || props.key) return;
    const key = await person(env, props.person).handOver();
    return key ? { newProps: { ...props, key } } : undefined;
  },
  refreshTokenTTL: 90 * 24 * 3600,
  refreshTokenIdleTTL: 90 * 24 * 3600,
});
