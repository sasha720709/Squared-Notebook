// The cloud on this computer, for try/vault.swift: with an Apple that says that anybody is whoever they say, and with a
// Claude that does what the check asks for. `node more/vault.mjs cloud`
import { spawn } from 'node:child_process';
import { createHash, createSign, generateKeyPairSync, randomBytes } from 'node:crypto';
import { createServer } from 'node:http';
import { existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';

const here = 'http://localhost:8787', helper = 'http://localhost:8799', spot = '/tmp/vault';
rmSync(spot, { recursive: true, force: true });
mkdirSync(spot, { recursive: true });
const more = { ORIGIN: here, PLACE: '', APPLE_KEYS: helper, GOOGLE_KEYS: helper, GOOGLE_APPS: 'ours.apps.googleusercontent.com', MASTER: 'only-for-tries-0123456789abcdef0123456789' };
// Who pays: an Apple that signs what somebody has bought (since there is the page for the subscription).
const papers = existsSync('cloud/apple.mjs') ? new (await import('../cloud/apple.mjs')).Apple() : null;
if (papers) more.APPLE_ROOT = papers.root;
let log = '';
const start = () => {
  const server = spawn('npx', ['wrangler', 'dev', '--port', '8787', '--persist-to', spot + '/kept', ...Object.entries(more).flatMap(([name, value]) => ['--var', name + ':' + value])], { cwd: process.argv[2], detached: true, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } });
  for (const out of [server.stdout, server.stderr]) out.on('data', (data) => (log += data));
  return server;
};
let server = start();
const up = async () => { for (let i = 0; ; i++) { try { await fetch(here); break; } catch { if (i > 160) { console.log('the cloud does not start: ' + log.slice(-900)); end(1); } await wait(500); } } };
const wait = (time) => new Promise((done) => setTimeout(done, time));
const end = (code) => { try { process.kill(-server.pid); } catch { /* It is gone. */ } process.exit(code); };
setTimeout(() => { console.log('the cloud ran out of time: ' + log.slice(-600)); end(1); }, 900_000).unref();

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
/** `nonce` is its hash already, as in the app. */
const token = (by, sub, nonce) => {
  const part = (what) => Buffer.from(JSON.stringify(what)).toString('base64url'), [iss, aud] = by === 'google' ? ['https://accounts.google.com', more.GOOGLE_APPS] : ['https://appleid.apple.com', 'com.sasha.squarednotebook'];
  const text = part({ alg: 'RS256', kid: 'one' }) + '.' + part({ iss, aud, sub, exp: Date.now() / 1000 + 600, nonce });
  return text + '.' + createSign('RSA-SHA256').update(text).sign(privateKey, 'base64url');
};

class Claude {
  back = 'https://claude.ai/api/mcp/auth_callback';
  async begin() {
    const client = await (await fetch(here + '/oauth/register', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ client_name: 'Claude', redirect_uris: [this.back], token_endpoint_auth_method: 'none', grant_types: ['authorization_code', 'refresh_token'] }) })).json();
    this.id = client.client_id;
    this.proof = randomBytes(32).toString('base64url');
    const ask = new URLSearchParams({ response_type: 'code', client_id: this.id, redirect_uri: this.back, scope: 'notebooks offline_access', state: 'abc', resource: here + '/mcp', code_challenge: createHash('sha256').update(this.proof).digest('base64url'), code_challenge_method: 'S256' });
    this.page = here + '/authorize?' + ask;
    const answer = await fetch(this.page);
    this.html = await answer.text();
    this.cookie = answer.headers.getSetCookie().map((one) => one.split(';')[0]).filter((one) => !one.endsWith('=')).join('; ');
    this.handle = this.html.match(/name="handle" value="([^"]+)"/)?.[1];
  }
  async connect(code) {
    await this.begin();
    const answer = await fetch(this.page, { method: 'POST', redirect: 'manual', headers: { Cookie: this.cookie, Origin: here, 'Content-Type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams({ handle: this.handle, code, decision: 'yes' }) });
    if (answer.status !== 302) return answer.status;
    const got = await fetch(here + '/oauth/token', { method: 'POST', body: new URLSearchParams({ client_id: this.id, grant_type: 'authorization_code', code: new URL(answer.headers.get('Location')).searchParams.get('code'), redirect_uri: this.back, code_verifier: this.proof, resource: here + '/mcp' }) });
    this.key = (await got.json()).access_token;
    return got.status;
  }
  raw(method, params, id = 1) { return fetch(here + '/mcp', { method: 'POST', headers: { Authorization: 'Bearer ' + this.key, 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' }, body: JSON.stringify({ jsonrpc: '2.0', id, method, params }) }); }
  /** What comes back: the words, the pictures by their names, and how long it took. */
  async call(name, args = {}) {
    const answer = await this.raw('tools/call', { name, arguments: args });
    if (!answer.ok) return { status: answer.status, said: '', shots: [], failed: true };
    const { result, error } = await answer.json(), parts = result?.content ?? [];
    const shots = parts.flatMap((part, index) => part.type === 'image' ? [{ name: parts[index - 1]?.text.match(/“(.+)”/)?.[1], data: part.data }] : []);
    const said = parts[0]?.text ?? JSON.stringify(error);
    return { status: 200, said, shots, failed: result?.isError ?? true };
  }
}

let claude;
const does = {
  '/': () => ({ keys: [{ ...publicKey.export({ format: 'jwk' }), kid: 'one', alg: 'RS256', use: 'sig' }] }),
  '/token': (ask) => ({ token: token(ask.get('by'), ask.get('sub'), ask.get('nonce')) }),
  '/connect': async (ask) => ({ status: await (claude = new Claude()).connect(ask.get('code')) }),
  '/call': async (ask) => { const { said, shots, failed } = await claude.call(ask.get('name'), JSON.parse(ask.get('args') ?? '{}')); return { said, failed, shots: shots.map((one) => one.data) }; },
  // From now on it is sold.
  '/sold': async () => { process.kill(-server.pid); await wait(1500); more.SOLD = 'yes'; server = start(); await up(); return {}; },
  '/bought': (ask) => ({ proof: papers.bought({ originalTransactionId: ask.get('deal'), transactionId: ask.get('deal') + ask.get('month'), expiresDate: Number(ask.get('until')) }) }),
  // The money was given back, and Apple says so to the cloud.
  '/back': async (ask) => ({ status: (await fetch(here + '/apple', { method: 'POST', body: JSON.stringify({ signedPayload: papers.sign({ data: { signedTransactionInfo: papers.bought({ originalTransactionId: ask.get('deal'), transactionId: ask.get('deal') + ask.get('month'), expiresDate: Number(ask.get('until')), revocationDate: Date.now() - 9 * 24 * 3600_000 }) } }) }) })).status }),
  '/lines': () => ({ said: log.split('\n').filter((one) => /(paid|code|account|cloud|apple) \d/.test(one)).map((one) => one.replace(/^.*?info\] /, '').replace(/\u001b\[\d*m/g, '').replace(/ \(.*/, '')).slice(-45).join(', ') }),
  '/log': () => ({ said: log.slice(-1500) }),
  '/end': () => { setTimeout(() => end(0), 200); return {}; },
};
createServer(async (request, answer) => {
  const way = new URL(request.url, helper);
  try { answer.end(JSON.stringify(await does[way.pathname](way.searchParams))); } catch (error) { answer.writeHead(500); answer.end(String(error.stack)); }
}).listen(8799);
await up();
writeFileSync(spot + '/up', '');
