// Plays both sides, the app and Claude. `npm test` runs the cloud on this computer; with THERE=https://… it tries the real one.
import { execFileSync, spawn } from 'node:child_process';
import { createCipheriv, createDecipheriv, createHash, createHmac, createPrivateKey, createPublicKey, createSign, generateKeyPairSync, randomBytes, verify } from 'node:crypto';
import { createServer } from 'node:http';
import { deflateRawSync, inflateRawSync } from 'node:zlib';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import assert from 'node:assert/strict';
import { Apple } from './apple.mjs';

const here = process.env.THERE ?? 'http://localhost:8787', folder = mkdtempSync(tmpdir() + '/cloud-');
const apple = process.env.THERE ? null : new Apple(), bought = (...more) => apple.bought(...more);

const asked = generateKeyPairSync('ec', { namedCurve: 'P-256' });
let log = '';
const start = (...more) => {
  const server = spawn('npx', ['wrangler', 'dev', '--port', '8787', '--persist-to', folder, '--var', 'ORIGIN:' + here, '--var', 'BEFORE:' + here.replace('localhost', '127.0.0.1'), '--var', 'PLACE:', '--var', 'APPLE_KEYS:http://localhost:8799', '--var', 'GOOGLE_KEYS:http://localhost:8799', '--var', 'GOOGLE_APPS:somebody.else ours.apps.googleusercontent.com', '--var', 'ROOM:120000000', '--var', 'MASTER:' + master, '--var', 'APPLE_ROOT:' + apple.root, '--var', 'APPLE_TEAM:TEAM1', '--var', 'APPLE_KEY_ID:KEY1', '--var', 'APPLE_KEY:' + asked.privateKey.export({ type: 'pkcs8', format: 'pem' }), ...more], { cwd: import.meta.dirname, detached: true, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } });
  for (const out of [server.stdout, server.stderr]) out.on('data', (data) => (log += data));
  return server;
};
const up = async () => { for (let i = 0; ; i++) { try { await fetch(here); break; } catch { assert(i < 120, 'It does not start:\n' + log); await wait(500); } } };
const master = randomBytes(32).toString('hex');
let server = process.env.THERE ? null : start();
const wait = (time) => new Promise((done) => setTimeout(done, time));
const passed = (what) => console.log('✓', what);

/** Apple and Google, who say who somebody is. The real ones can't be played: against it, everything with accounts is left out,
 *  unless KEY is a file with a private key, and APPLE_KEYS and GOOGLE_KEYS there lead to its public half. That is for a
 *  copy of the cloud that is made for the test (SMALL: with a ROOM of 120000000), never for the real one. */
const privateKey = process.env.KEY ? createPrivateKey(readFileSync(process.env.KEY)) : generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey, publicKey = createPublicKey(privateKey);
const accounts = server || process.env.KEY, small = server || process.env.SMALL, people = server ? '' : randomBytes(8).toString('hex'), entered = [];
// Apple and Google: their keys, and Apple's permits, which are given out for a code and given back.
const permits = [], given = [];
const keys = server && createServer(async (request, answer) => {
  if (request.method === 'GET') return answer.end(JSON.stringify({ keys: [{ ...publicKey.export({ format: 'jwk' }), kid: 'one', alg: 'RS256', use: 'sig' }] }));
  let body = '';
  for await (const part of request) body += part;
  const { client_id, client_secret, code, token } = Object.fromEntries(new URLSearchParams(body)), [head, said, sign] = client_secret.split('.'), read = (part) => JSON.parse(Buffer.from(part, 'base64url')), { iss, sub, aud, exp } = read(said);
  const right = verify('sha256', Buffer.from(`${head}.${said}`), { key: asked.publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(sign, 'base64url')) && read(head).kid === 'KEY1' && iss === 'TEAM1' && sub === client_id && sub === 'com.sasha.squarednotebook' && aud === 'https://appleid.apple.com' && exp > Date.now() / 1000;
  if (!right || request.url === '/token' && !code.startsWith('code-')) return answer.writeHead(400).end('{"error":"invalid_grant"}');
  if (request.url === '/token') { permits.push('permit-' + code); return answer.end(JSON.stringify({ refresh_token: 'permit-' + code, id_token: 'x' })); }
  // The first time Apple isn't there.
  given.push(token);
  answer.writeHead(given.length === 1 ? 503 : 200).end();
}).listen(8799);
const sign = (sub, more = {}, by = 'apple') => {
  const nonce = randomBytes(16).toString('hex'), part = (what) => Buffer.from(JSON.stringify(what)).toString('base64url');
  const text = part({ alg: 'RS256', kid: 'one' }) + '.' + part({ iss: 'https://appleid.apple.com', aud: 'com.sasha.squarednotebook', sub: sub + people, exp: Date.now() / 1000 + 600, nonce: createHash('sha256').update(nonce).digest('hex'), ...more });
  return { [by]: { token: text + '.' + createSign('RSA-SHA256').update(text).sign(privateKey, 'base64url'), nonce } };
};

const google = (sub, more = {}) => sign(sub, { iss: 'https://accounts.google.com', aud: 'ours.apps.googleusercontent.com', ...more }, 'google');

/** As the app locks things: twelve bytes to begin with, what it is, and sixteen that prove it. */
const seal = (key, what) => { const start = randomBytes(12), lock = createCipheriv('aes-256-gcm', Buffer.from(key, 'base64url'), start); return Buffer.concat([start, lock.update(what), lock.final(), lock.getAuthTag()]); };
const unseal = (key, all) => { const lock = createDecipheriv('aes-256-gcm', Buffer.from(key, 'base64url'), all.subarray(0, 12)); lock.setAuthTag(all.subarray(-16)); return Buffer.concat([lock.update(all.subarray(12, -16)), lock.final()]); };
const shut = (key, what) => seal(key, deflateRawSync(JSON.stringify(what))).toString('base64');
const open = (key, text) => JSON.parse(inflateRawSync(unseal(key, Buffer.from(text, 'base64'))).toString());

/** An iPad. */
class App {
  secret = randomBytes(32).toString('base64url');
  jobs = []; linked = undefined; does = () => ({ said: 'Done.' }); hears = true;
  /** Whether one can subscribe in it. */
  sells;
  get heads() { return { Authorization: 'Bearer ' + this.secret, ...this.sells !== undefined && { 'X-Sells': this.sells ? '1' : '0' } }; }
  ask(path, method = 'GET', body) { return fetch(here + path, { method, headers: { ...this.heads, 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) }); }
  open() {
    this.line = new WebSocket(here.replace('http', 'ws') + '/app/socket' + (this.phone ? '?phone' : ''), { headers: { Authorization: 'Bearer ' + this.secret } });
    this.line.onmessage = async ({ data }) => {
      const message = JSON.parse(data);
      if ('linked' in message) return (this.linked = message.linked);
      if (!this.hears) return;
      this.jobs.push(message);
      this.line.send('got:' + message.id);
      const answer = await this.does(message);
      if (answer) await this.ask('/app/answer', 'POST', { id: message.id, ...answer });
    };
    return new Promise((done, not) => ((this.line.onopen = done), (this.line.onerror = not)));
  }
  close() { return new Promise((done) => { this.line.onclose = done; this.line.close(); }); }

  // With an account
  async enter(who) {
    const answer = await this.ask('/app/account', 'POST', who);
    if (answer.ok) entered.push((await answer.clone().json()).token);
    return answer;
  }
  async signIn(sub) {
    const answer = await this.enter(sign(sub));
    assert.equal(answer.status, 200, await answer.clone().text());
    const { account, key, token } = await answer.json();
    Object.assign(this, { account, lock: key, secret: token });
  }
  blob(id, method = 'GET', body, more) { return fetch(`${here}/app/cloud/blob/${id}`, { method, headers: { ...this.heads, ...more }, body }); }
  /** Several things in one piece, each locked by itself. Returns where each one lies. */
  async piece(...parts) {
    const sealed = parts.map((part) => seal(this.lock, part)), id = createHmac('sha256', Buffer.from(this.lock, 'base64url')).update(parts.join('\u0000')).digest('hex').slice(0, 32);
    assert.equal((await this.blob(id, 'PUT', Buffer.concat(sealed))).status, 204);
    let from = 0;
    return sealed.map((part) => { const spot = [id, from, part.length]; from += part.length; return [spot]; });
  }
  async put(kind, thing, base, { head, value = {}, blobs = [], pages }) {
    const answer = await this.ask(`/app/cloud/thing/${kind}/${thing}?base=${base}`, 'PUT', { head: shut(this.lock, { id: thing, ...head }), value: shut(this.lock, value), blobs, pages: pages && shut(this.lock, pages) });
    return { status: answer.status, ...await answer.json() };
  }
  async changes(since = 0) { return (await this.ask('/app/cloud?since=' + since)).json(); }
}

/** Claude. */
class Claude {
  back = 'https://claude.ai/api/mcp/auth_callback';
  async begin() {
    const client = await (await fetch(here + '/oauth/register', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ client_name: 'Claude <b>', redirect_uris: [this.back], token_endpoint_auth_method: 'none', grant_types: ['authorization_code', 'refresh_token'] }) })).json();
    this.id = client.client_id;
    this.proof = randomBytes(32).toString('base64url');
    const ask = new URLSearchParams({ response_type: 'code', client_id: this.id, redirect_uri: this.back, scope: 'notebooks offline_access', state: 'abc', resource: here + '/mcp', code_challenge: createHash('sha256').update(this.proof).digest('base64url'), code_challenge_method: 'S256' });
    this.page = here + '/authorize?' + ask;
    return this.take(await fetch(this.page));
  }
  async take(answer) {
    this.html = await answer.text();
    this.cookie = answer.headers.getSetCookie().map((one) => one.split(';')[0]).filter((one) => !one.endsWith('=')).join('; ');
    this.handle = this.html.match(/name="handle" value="([^"]+)"/)?.[1];
    return answer;
  }
  send(code, decision = 'yes') { return fetch(this.page, { method: 'POST', redirect: 'manual', headers: { Cookie: this.cookie, Origin: here, 'Content-Type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams({ handle: this.handle, code, decision }) }); }
  async keys(more) {
    const answer = await fetch(here + '/oauth/token', { method: 'POST', body: new URLSearchParams({ client_id: this.id, ...more }) }), keys = await answer.json();
    if (answer.ok) Object.assign(this, { key: keys.access_token, again: keys.refresh_token });
    return answer.status;
  }
  raw(method, params, id = 1) { return fetch(here + '/mcp', { method: 'POST', headers: { Authorization: 'Bearer ' + this.key, 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' }, body: JSON.stringify({ jsonrpc: '2.0', id, method, params }) }); }
  async call(name, args = {}) { return (await (await this.raw('tools/call', { name, arguments: args })).json()).result; }
}

try {
  await up();
  /** Claude's key opens nothing any more. */
  const out = async () => {
    if (server) return assert.equal((await claude.raw('tools/list')).status, 401);
    // There the old key is known everywhere only after a minute, but it opens nothing.
    const left = await claude.raw('tools/call', { name: 'see_open_page', arguments: {} });
    assert(left.status === 401 || (await left.json()).result.content[0].text.includes('isn’t connected any more'));
  };
  const app = new App(), claude = new Claude(), picture = Buffer.from('a picture').toString('base64');

  let answer = await fetch(here + '/mcp', { method: 'POST', body: '{}' });
  assert.equal(answer.status, 401);
  const about = answer.headers.get('WWW-Authenticate').match(/resource_metadata="([^"]+)"/)[1], told = await (await fetch(about)).json();
  assert.equal(told.resource, here + '/mcp');
  const ways = await (await fetch(here + '/.well-known/oauth-authorization-server')).json();
  assert(ways.client_id_metadata_document_supported && ways.token_endpoint_auth_methods_supported.includes('none') && ways.code_challenge_methods_supported.includes('S256'));
  if (server) {
    // The address from before names itself, and not the new one.
    const old = here.replace('localhost', '127.0.0.1'), there = (await fetch(old + '/mcp', { method: 'POST', body: '{}' })).headers.get('WWW-Authenticate').match(/resource_metadata="([^"]+)"/)[1];
    assert(there.startsWith(old));
    assert.equal((await (await fetch(there)).json()).resource, old + '/mcp');
    assert.equal((await (await fetch(old + '/.well-known/oauth-authorization-server')).json()).issuer, old);
  }
  passed('Claude finds out how to sign in');

  assert.equal((await fetch(here + '/app/code', { method: 'POST' })).status, 401);
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'secret' })).status, 409);
  passed('nothing is kept before Claude is connected');

  await app.open();
  let { code } = await (await app.ask('/app/code', 'POST')).json();
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'Page 1 of “Analysis”' })).status, 204);
  assert.match(code, /^[A-Z2-9]{8}$/);
  await claude.begin();
  assert(claude.html.includes('claude.ai') && !claude.html.includes('Claude <b>'), claude.html.slice(-600));
  // Both addresses ask for the code, whichever was used first.
  if (server) for (const page of [claude.page.replaceAll('localhost', '127.0.0.1'), claude.page]) assert.equal((await fetch(page, { redirect: 'manual' })).status, 200);
  answer = await claude.take(await claude.send('WRONGONE'));
  assert(answer.status === 200 && claude.html.includes('isn’t right'));
  // Tapped twice: whatever comes of the second one, it never says that the code is wrong.
  const [first, twice] = await Promise.all([0, 1].map(() => claude.send(code.slice(0, 4).toLowerCase() + '-' + code.slice(4))));
  assert(!(await twice.text()).includes('isn’t right'));
  answer = first.status === 302 ? first : twice;
  assert.equal(answer.status, 302, answer.status === 302 ? '' : (await answer.text()).slice(-900));
  const back = new URL(answer.headers.get('Location'));
  assert(back.href.startsWith(claude.back) && back.searchParams.get('state') === 'abc');
  assert.equal(await claude.keys({ grant_type: 'authorization_code', code: back.searchParams.get('code'), redirect_uri: claude.back, code_verifier: claude.proof, resource: here + '/mcp' }), 200);
  assert.equal(await claude.keys({ grant_type: 'refresh_token', refresh_token: claude.again }), 200);
  await wait(200);
  assert.equal(app.linked, true);
  passed('connecting with the code of the app');

  const other = new Claude();
  await other.begin();
  answer = await other.take(await other.send(code));
  assert(other.html.includes('isn’t right'));
  assert.equal((await other.send('', 'no')).headers.get('Location').includes('access_denied'), true);
  passed('a code works once, and “Not now” goes back');

  const hello = await (await claude.raw('initialize', { protocolVersion: '2025-06-18', capabilities: {} })).json();
  assert(hello.result.protocolVersion === '2025-06-18' && hello.result.instructions.includes('see_open_page'));
  assert.equal((await claude.raw('notifications/initialized', {}, null)).status, 202);
  assert.equal((await (await claude.raw('server/discover')).json()).error.code, -32601);
  const { tools } = (await (await claude.raw('tools/list')).json()).result;
  assert(tools.length > 10 && tools.every((tool) => tool.title && tool.name.length <= 64 && typeof tool.annotations.readOnlyHint === 'boolean'));
  assert.deepEqual(tools.filter((tool) => tool.annotations.destructiveHint).map((tool) => tool.name), ['organize_library', 'edit_pages', 'move_to_trash', 'change_settings', 'cancel_waiting']);
  for (const [name, input, says] of [
    ['read_pages', {}, 'Missing: item.'], ['read_pages', { item: 'n1', pages: 3 }, '“pages” is not known here. read_pages takes item, from, to.'], ['look_at_page', { item: 'n1', page: 'last' }, 'page has to be a number.'],
    ['edit_pages', { do: 'burn' }, 'do can\'t be “burn”.'], ['organize_library', { changes: [{ item: 'n1' }] }, 'Missing: changes[0].title.'], ['create_notebook', { name: 'A', folder: 'B' }, 'folder has to be a list.'], ['create_notebook', { name: 'A', cover: 'fur' }, 'cover can\'t be “fur”.'],
  ]) { const { content, isError } = await claude.call(name, input); assert(isError && content[0].text.startsWith(says), content[0].text); }
  passed(`${tools.length} tools`);

  app.does = ({ tool }) => tool === 'see' ? { said: 'Page 3 of “Analysis”', shots: [{ name: 'p1', picture, sight: { page: 'A', area: [0, 0, 840, 1188] } }] } : { said: 'Marked.' };
  let seen = await claude.call('see_open_page');
  assert(seen.content[0].text.startsWith('Page 3') && seen.content[2].data === picture && !seen.isError);
  const pointed = await claude.call('point_at_page', { picture: 'p1', places: [{ left: 1, top: 2, right: 3, bottom: 4, words: 'Sign', kind: 'mistake' }] });
  assert.equal(pointed.content[0].text, 'Marked.');
  assert.deepEqual(app.jobs.at(-1).sight, { page: 'A', area: [0, 0, 840, 1188] });
  assert((await claude.call('point_at_page', { picture: 'nope', places: [] })).isError);
  passed('“check” with the app open: the page, and marks in the same picture');

  assert.equal((await app.ask('/app/page', 'PUT', { said: 'Page 4 of “Analysis”', shot: { name: 'p2', picture, sight: 2 } })).status, 204);
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'x'.repeat(2_000_000) })).status, 413);
  await app.close();
  await wait(200);
  seen = await claude.call('see_open_page');
  assert(seen.content[0].text.includes('Page 4') && seen.content[0].text.includes('as it was left') && seen.content[2].data === picture);
  assert((await claude.call('point_at_page', { picture: 'p2', places: [] })).content[0].text.includes('as soon as it is opened'));
  assert((await claude.call('edit_pages', { do: 'add_last' })).isError);
  app.jobs = [];
  await app.open();
  await wait(500);
  assert(app.jobs.length === 1 && app.jobs[0].tool === 'point' && app.jobs[0].sight === 2);
  app.does = () => ({ said: 'A list' });
  assert.match((await claude.call('list_library')).content[0].text, /finished in the meantime[^]*Marked|finished in the meantime[^]*A list/);
  assert.equal((await claude.call('list_library')).content[0].text, 'A list');
  passed('“check” with the app closed: the page as it was left, and marks once it is open');

  app.hears = false;
  assert((await claude.call('see_open_page')).content[0].text.includes('Page 4'));
  assert((await claude.call('create_notebook', { name: 'New' })).content[0].text.includes('as soon as it is opened'));
  app.hears = true; app.jobs = [];
  await app.open();
  await wait(300);
  assert(app.jobs.length === 1 && app.jobs[0].tool === 'new');
  passed('an iPad that fell asleep without a word');

  await app.close();
  await wait(200);
  const says = async (name, args) => { const answer = await claude.call(name, args); return (answer.isError ? 'No: ' : '') + answer.content[0].text; };
  // An older version of the app sends no list.
  assert.match(await says('list_library'), /^(?!No)[^]*create_notebook/);
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'No page', library: '[n1] notebook “Quick note”' })).status, 204);
  assert.match(await says('find_in_notebooks', { words: 'graphs' }), /^(?!No)[^]*Quick note/);
  assert((await says('see_open_page')).includes('Page 4'), 'a list alone leaves the page as it was');
  assert.match(await says('see_settings'), /^(?!No)[^]*change_settings/);
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'No page', library: '[n1] notebook “Quick note”', setup: '- tabs: on' })).status, 204);
  assert.match(await says('see_settings'), /^(?!No)[^]*- tabs: on/);
  const set = (await says('change_settings', { settings: { tabs: false } })).match(/^Taken on, with the number (w\w{6})/)[1];
  assert.match(await says('see_settings'), new RegExp(`${set}[^]*tabs`));
  await says('cancel_waiting', { numbers: [set] });
  const taken = [];
  for (const [name, args] of [['create_notebook', { name: 'Algebra', folder: ['Monday'] }], ['create_notebook', { name: 'Twice' }], ['organize_library', { changes: [{ item: 'n1', title: 'Quick note', folder: ['Monday'] }] }], ['move_to_trash', { items: [{ item: 'n1', title: 'Quick note' }] }]]) taken.push((await says(name, args)).match(/^Taken on, with the number (w\w{6})/)[1]);
  assert.match(await says('cancel_waiting', { numbers: [taken[1]] }), new RegExp(`^Cancelled: ${taken[1]}[^]*Algebra[^]*Quick note`));
  assert.match(await says('cancel_waiting', { numbers: [taken[1]] }), /^No: Nothing/);
  assert(!(await says('list_library')).includes('Twice') && (await says('list_library')).includes(taken[0]));
  app.jobs = [];
  await app.open();
  await wait(500);
  assert.deepEqual(app.jobs.map((job) => job.tool), ['new', 'arrange', 'trash']);
  passed('with the app closed: made, moved and deleted in order once it is open, and one thing cancelled');

  // Whole notebooks.
  if (accounts) {
    const own = (kind, id) => ({ folder: 'f', notebook: 'n', document: 'd' })[kind] + createHash('sha256').update(`${kind}:${id}`).digest('hex').slice(0, 8);
    const [algebra, note, lectures, sheet] = ['A1B2C3D4-0000-4000-8000-000000000001', 'A1B2C3D4-0000-4000-8000-000000000002', 'A1B2C3D4-0000-4000-8000-000000000003', 'new-A1B2C3D4-0000-4000-8000-000000000004'];
    const before = app.secret;
    assert.equal((await app.ask('/app/cloud')).status, 403, 'only with an account');
    for (const wrong of [sign('ann', { aud: 'com.somebody.else' }), sign('ann', { exp: 1000 }), sign('ann', { nonce: 'x' }), { apple: { ...sign('ann').apple, nonce: 'n'.repeat(32) } }, { apple: { token: sign('ann').apple.token.replace(/.{8}$/, 'AAAAAAAA'), nonce: 'n'.repeat(32) } }]) assert.equal((await app.enter(wrong)).status, 403);
    await app.signIn('ann');
    assert.equal((await fetch(here + '/app/state', { headers: { Authorization: 'Bearer ' + before } })).status, 200);
    assert.equal((await fetch(here + '/app/code', { method: 'POST', headers: { Authorization: 'Bearer ' + before } })).status, 401, 'the old key opens nothing any more');
    assert.deepEqual(await (await app.ask('/app/state')).json(), { linked: true, account: true, ways: ['apple'], paid: true });
    assert.equal((await fetch(here + '/app/cloud', { headers: { Authorization: 'Bearer ' + app.secret.replace(/.$/, (sign) => sign === 'A' ? 'E' : 'A') } })).status, 401);
    const second = new App(), somebody = new App();
    await second.signIn('ann');
    await somebody.signIn('bob');
    assert(second.account === app.account && second.lock === app.lock && second.secret !== app.secret && somebody.account !== app.account && somebody.lock !== app.lock);
    // Another way into the same account.
    for (const wrong of [google('anna', { iss: 'https://appleid.apple.com' }), google('anna', { aud: '' }), google('anna', { aud: 'com.sasha.squarednotebook' }), { google: sign('ann').apple }]) assert.equal((await app.enter(wrong)).status, 403);
    const more = await (await app.enter(google('anna'))).json();
    assert(more.account === app.account && more.key === app.lock);
    assert.equal((await somebody.enter(google('anna'))).status, 409, 'it leads somewhere else already');
    assert.equal((await (await new App().enter(google('anna'))).json()).account, app.account);
    assert.notEqual((await (await new App().enter(google('ann'))).json()).account, app.account, 'Google and Apple may call two people the same');
    assert.deepEqual((await (await app.ask('/app/state')).json()).ways, ['apple', 'google']);
    passed('signing in: the same account on two devices, Claude stays connected, and nobody else gets in');

    const sight = { page: 'P2', area: [[0, 0], [840, 1188]], size: [1344, 1901] };
    const [ink, picture] = await app.piece('ink two', 'page two');
    const pages = [{ id: 'P1', about: 'Groups', text: 'A group has an inverse for each element.' }, { id: 'P2', about: 'Кольца | rings', text: 'Каждое кольцо — это группа. הטבעת' }];
    const book = { head: { name: 'Algebra', folder: lectures, pages: 2, used: 9, open: 2, cover: 'waves.sky', about: '1 Groups; 2 Rings' }, value: { files: { 'P2.ink': ink, 'P2.jpg': picture }, sights: { P2: sight } }, blobs: [ink[0][0]], pages };
    assert.deepEqual(await app.put('notebook', algebra, 0, { ...book, blobs: ['0'.repeat(32), ink[0][0]] }), { status: 422, missing: ['0'.repeat(32)] });
    assert.deepEqual(await (await app.ask('/app/cloud/missing', 'POST', { blobs: ['0'.repeat(32), ink[0][0]] })).json(), { missing: ['0'.repeat(32)] });
    assert.equal((await app.ask(`/app/cloud/thing/notebook/${encodeURIComponent('../x')}`, 'PUT', {})).status, 400);
    assert.deepEqual(await app.put('folder', lectures, 0, { head: { name: 'Lectures' } }), { status: 200, rev: 1 });
    assert.deepEqual(await app.put('notebook', algebra, 0, book), { status: 200, rev: 2 });
    assert.equal((await app.put('notebook', note, 0, { head: { name: 'Quick note', pages: 1, used: 5 }, pages: [{ id: 'Q1', text: 'Milk, bread' }] })).rev, 3);
    assert.equal((await app.put('file', sheet, 0, { head: { name: 'Sheet 1.pdf' }, pages: [{ id: '1', text: 'Exercise: show that every inverse is unique.' }] })).rev, 4);
    const came = await second.changes();
    assert(came.rev === 4 && !came.more);
    assert.deepEqual(came.things.map((one) => [one.kind, one.id, one.gone]), [['folder', lectures, false], ['notebook', algebra, false], ['notebook', note, false], ['file', sheet, false]]);
    const [[id, from, length]] = open(second.lock, came.things[1].value).files['P2.ink'];
    assert.equal(unseal(second.lock, Buffer.from(await (await second.blob(id)).arrayBuffer()).subarray(from, from + length)).toString(), 'ink two');
    const cut = await second.blob(id, 'GET', undefined, { Range: `bytes=${from}-${from + length - 1}` });
    assert.equal(cut.status, 206);
    assert.equal(unseal(second.lock, Buffer.from(await cut.arrayBuffer())).toString(), 'ink two');
    assert.equal((await somebody.blob(id)).status, 404);
    assert.deepEqual((await somebody.changes()).things, []);
    passed('whole notebooks: saved by one iPad, all there on another, and nowhere else');

    assert.deepEqual(await second.put('notebook', note, 3, { head: { name: 'Shopping', pages: 1, used: 6 }, pages: [{ id: 'Q1', text: 'Milk, bread, eggs' }] }), { status: 200, rev: 5 });
    assert.deepEqual(await app.put('notebook', note, 3, { head: { name: 'Mine' } }), { status: 409, now: 5 }, 'the other one was first');
    assert.deepEqual((await app.changes(4)).things.map((one) => one.id), [note]);
    const old = (await (await app.ask(`/app/cloud/older/notebook/${note}`)).json()).versions;
    assert(old.length === 1 && old[0].rev === 3);
    assert.equal((await app.ask(`/app/cloud/thing/notebook/${note}?base=3`, 'DELETE')).status, 409);
    assert.deepEqual(await (await app.ask(`/app/cloud/thing/notebook/${note}?base=5`, 'DELETE')).json(), { rev: 6 });
    assert.deepEqual((await second.changes(5)).things.map((one) => [one.id, one.gone, one.value]), [[note, true, null]]);
    assert.deepEqual((await (await app.ask('/app/cloud/older/notebook')).json()).versions.map((one) => [one.id, one.rev]), [[note, 5]], 'what was deleted can still be had');
    assert.equal((await app.put('notebook', note, 6, { head: { name: 'Quick note', pages: 1, used: 5 }, pages: [{ id: 'Q1', text: 'Milk, bread' }] })).rev, 7);
    passed('two iPads at once: nothing is written over, and older and deleted ones stay');

    // An iPad on the table, and an iPhone in the hand.
    const phone = second, jobs = () => [app, phone].map((one) => one.jobs.splice(0).map((job) => job.tool).join()).join(' | ');
    phone.phone = true;
    [app.does, phone.does] = ['the iPad', 'the iPhone'].map((name) => () => ({ said: name }));
    await app.open();
    await wait(300);
    await says('list_library');
    await phone.open();
    await wait(300);
    assert.equal(app.line.readyState, 1, 'the iPad keeps its line');
    jobs();
    assert.equal(await says('see_open_page'), 'the iPhone', 'the one that was opened last');
    app.line.send('here');
    await wait(100);
    assert.equal(await says('see_open_page'), 'the iPad', 'the one that was written on last');
    phone.line.send('here');
    await wait(100);
    assert.equal(await says('organize_library', { folders: [['Tuesday']] }), 'the iPhone');
    assert.equal(await says('change_settings', { settings: { theme: 'mint' } }), 'the iPhone');
    assert.equal(await says('change_settings', { settings: { theme: 'mint', tabs: false } }), 'the iPad', 'tabs are only there');
    assert.equal(await says('see_settings'), 'the iPad');
    assert.equal(jobs(), 'see,customize,setup | see,arrange,customize', 'each thing on one of them');
    // The iPhone falls asleep without a word: then it is the turn of the iPad, and only there.
    phone.hears = false;
    assert.equal(await says('create_notebook', { name: 'Once' }), 'the iPad');
    phone.hears = true;
    await phone.open();
    await wait(300);
    assert.equal(jobs(), 'new | ');
    // Only the iPhone is there.
    await app.close();
    await wait(200);
    assert.match(await says('change_settings', { buttons: [{ button: 'ruler', do: 'put' }] }), /^Taken on[^]*the screen of the iPad now/);
    assert.equal(await says('see_open_page'), 'the iPhone');
    await phone.close();
    assert.match(await says('type_up_notebook', { item: 'n1', name: 'Typed' }), /^Taken on/);
    jobs();
    await phone.open();
    await wait(300);
    await app.open();
    await wait(300);
    assert.equal(jobs(), 'customize | transcribe', 'what waited is done once, and the ruler comes to the iPad');
    await says('list_library');
    await Promise.all([app.close(), phone.close()]);
    await wait(200);
    assert.match(await says('list_library'), /“Algebra”/);
    [app.does, phone.does, phone.phone] = [() => ({ said: 'Done.' }), () => ({ said: 'Done.' }), false];
    await app.open();
    passed('an iPad and an iPhone at once: Claude asks the one used last, and nothing is done twice');

    await app.ask('/app/cloud/even?since=' + Date.now(), 'POST');
    await wait(5);
    app.does = () => ({ said: 'Done.' });
    // It was another line that had been opened with the old key.
    await app.close();
    await wait(200);
    await says('list_library');
    assert.match(await says('list_library'), new RegExp(`cloud[^]*\\[${own('folder', lectures)}\\] folder “Lectures”[^]*${own('notebook', algebra)}\\] notebook “Algebra”, 2 pages in “Lectures”, cover waves sky: 1 Groups[^]*${own('notebook', note)}[^]*Sheet 1`));
    assert.match(await says('find_in_notebooks', { words: 'inverse' }), new RegExp(`${own('notebook', algebra)}\\] page 1 of “Algebra”: Groups[^]*page 1 of “Sheet 1.pdf”|page 1 of “Sheet 1.pdf”[^]*page 1 of “Algebra”`));
    assert.match(await says('find_in_notebooks', { words: 'кольца' }), /page 2 of “Algebra”/);
    assert.match(await says('find_in_notebooks', { words: 'טבעת' }), /page 2 of “Algebra”/);
    assert.match(await says('find_in_notebooks', { words: 'lectures algebra' }), /notebook “Algebra”: Lectures/);
    assert.match(await says('find_in_notebooks', { words: 'zebra' }), /Nothing was found/);
    assert.match(await says('read_pages', { item: own('notebook', algebra) }), /## Page 1 of 2\nA group[^]*## Page 2 of 2\nКаждое/);
    assert(!(await says('read_pages', { item: own('notebook', algebra), from: 2 })).includes('A group'));
    assert.match(await says('read_pages', { item: own('document', sheet) }), /every inverse is unique/);
    assert.match(await says('read_pages', { item: 'n00000000' }), /^No: /);
    const looked = await claude.call('look_at_page', { item: own('notebook', algebra), page: 2 });
    assert.equal(Buffer.from(looked.content[2].data, 'base64').toString(), 'page two');
    assert(looked.content[0].text.includes('1344 × 1901'));
    assert.match(await says('look_at_page', { item: own('notebook', algebra), page: 3 }), /^No: It has pages 1 to 2/);
    assert.match(await says('look_at_page', { item: own('notebook', note), page: 1 }), /Milk[^]*no picture/);
    assert.match(await says('point_at_page', { picture: looked.content[1].text.match(/“(p\w+)”/)[1], places: [] }), /^Taken on/);
    passed('with the app closed: list, find in three languages, read and look');

    assert.match(await says('create_notebook', { name: 'Week 1', folder: ['Lectures', 'Monday'] }), /“Week 1” is made, in “Lectures \/ Monday”.* It has the cover waves sky, the one the user has most/);
    let list = await says('list_library');
    const week = list.match(/\[(n\w+)\] notebook “Week 1”, 1 pages in “Lectures › Monday”, not in the app yet/)[1], monday = list.match(/\[(f\w+)\] folder “Monday”/)[1];
    assert.match(await says('organize_library', { changes: [{ item: week, title: 'Week 1', name: 'Week one', folder: ['monday'], pin: true, colour: 'rose' }, { item: own('notebook', note), title: 'Quick note', folder: ['Lectures', 'Monday'] }, { item: own('notebook', algebra), title: 'Wrong', name: 'X' }], folders: [['Tuesday']] }), /“Week 1”: now “Week one” in “monday”, pinned, with the cover waves rose[^]*“Quick note”: now[^]*Lectures \/ Monday|“Wrong”: not done/);
    assert.match(await says('save_document', { name: 'Summary', text: 'Rings are \\textbf{groups}.', folder: ['Lectures'] }), /“Summary.pdf” is saved/);
    assert.match(await says('find_in_notebooks', { words: 'textbf' }), /Summary.pdf/);
    assert.match(await says('move_to_trash', { items: [{ item: own('notebook', algebra), title: 'Algebra' }] }), /goes to the trash/);
    assert.match(await says('move_to_trash', { items: [{ item: own('notebook', algebra), title: 'Algebra' }] }), /^No: “Algebra”: not done/);
    const tuesday = (await says('list_library')).match(/\[(f\w+)\] folder “Tuesday”/)[1];
    assert.match(await says('move_to_trash', { items: [{ item: tuesday, title: 'Tuesday' }] }), /goes to the trash, with everything in it/);
    list = await says('list_library');
    assert(!list.includes('“Algebra”') && !list.includes('“Tuesday”') && /“Week one”.*, cover waves rose/.test(list) && list.includes('Summary.pdf') && list.includes(monday), list);
    app.jobs = [];
    await app.open();
    await wait(500);
    assert.deepEqual(app.jobs.map((job) => job.tool), ['point', 'new', 'arrange', 'write', 'trash', 'trash']);
    const [, made, moved, saved] = app.jobs.map((job) => job.input), first = made.made.at(-1).id;
    assert.equal(own('notebook', made.id), week);
    assert.equal(own('folder', first), monday);
    assert.deepEqual([made.cover, made.colour, moved.changes[0].colour], ['waves', 'sky', 'rose']);
    assert.deepEqual(moved.changes[1].from, []);
    assert(moved.made.some((one) => one.way[0] === 'Tuesday') && saved.id);
    assert.deepEqual(app.jobs[0].sight, sight);
    // The app has done it all, and has sent only a part of it when it is closed.
    await app.put('folder', first, 0, { head: { name: 'Monday', parent: lectures } });
    await app.put('notebook', made.id, 0, { head: { name: 'Week one', pages: 1, used: 20 } });
    await app.close();
    await wait(200);
    await says('list_library');
    list = await says('list_library');
    assert(list.split('“Week one”').length === 2 && list.split('folder “Monday”').length === 2 && list.includes('Summary.pdf') && !list.includes('“Algebra”'), 'the rest still counts, and nothing twice: ' + list);
    await app.ask(`/app/cloud/thing/notebook/${algebra}?base=2`, 'DELETE');
    await app.ask('/app/cloud/even?since=' + Date.now(), 'POST');
    list = await says('list_library');
    assert(list.includes(week) && !list.includes('not in the app yet') && !list.includes('Summary.pdf') && !list.includes('Tuesday'), 'now only what the app sent counts: ' + list);
    assert.match(await says('find_in_notebooks', { words: 'inverse' }), /^(?![^]*Algebra)[^]*Sheet 1/);
    passed('with the app closed: Claude goes on with what it made, and the app gets the same ids');

    const third = new App();
    await third.signIn('cem');
    assert.equal((await somebody.blob('b'.repeat(32), 'PUT', randomBytes(100))).status, 204);
    if (small) assert.equal((await third.blob('c'.repeat(32), 'PUT', randomBytes(100))).status, 507);
    assert.equal((await app.blob('d'.repeat(32), 'PUT', randomBytes(100))).status, 204);
    if (small) passed('it stops before anything costs money');

    const lies = () => execFileSync('sh', ['-c', `cat $(find ${folder} -type f)`], { maxBuffer: 1e9 });
    if (server) {
    let all = lies();
    for (const word of ['Milk', 'Quick note', 'Monday', 'page two', 'ink two', 'Кольца']) assert(!all.includes(word), `“${word}” lies there unlocked`);
    assert(all.includes(algebra));
    passed('everything lies there locked');
    }

    // Claude is switched off, and the notebooks stay.
    assert.equal((await app.ask('/app', 'DELETE')).status, 204);
    await out();
    assert(!(await (await app.ask('/app/state')).json()).linked && (await app.changes()).things.length > 4);
    assert.equal((await second.ask('/app/cloud', 'DELETE')).status, 204);
    for (const one of [app, second]) assert.equal((await one.ask('/app/cloud')).status, 401);
    await third.blob('c'.repeat(32), 'PUT', randomBytes(100)).then((answer) => assert.equal(answer.status, 204, 'there is room again'));
    await app.signIn('ann');
    assert(app.account !== second.account && (await app.changes()).things.length === 0);
    passed('Claude can go while the notebooks stay, and a deleted account is gone from everywhere');
  }

  for (const secret of server ? [] : entered) await fetch(here + '/app/cloud', { method: 'DELETE', headers: { Authorization: 'Bearer ' + secret } });
  const stranger = new App();
  assert.equal((await (await stranger.ask('/app/state')).json()).linked, false);
  if (accounts) {
    // Once more without an account.
    Object.assign(app, new App());
    await app.open();
    await claude.begin();
    ({ code } = await (await app.ask('/app/code', 'POST')).json());
    const back = new URL((await claude.send(code)).headers.get('Location'));
    await claude.keys({ grant_type: 'authorization_code', code: back.searchParams.get('code'), redirect_uri: claude.back, code_verifier: claude.proof, resource: here + '/mcp' });
    assert.equal((await claude.raw('tools/list')).status, 200);
  }
  assert.equal((await app.ask('/app', 'DELETE')).status, 204);
  await out();
  if (server) assert.notEqual(await claude.keys({ grant_type: 'refresh_token', refresh_token: claude.again }), 200);
  assert.equal((await (await app.ask('/app/state')).json()).linked, false);
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'secret' })).status, 409);
  passed('switched off: nothing is left, and Claude is out');

  if (server) {
    const news = (what, more = {}) => fetch(here + '/apple', { method: 'POST', body: JSON.stringify({ signedPayload: apple.sign({ data: { signedTransactionInfo: what, ...more } }) }) }).then((answer) => answer.status);
    const free = new App(), other = new App(), claude = new Claude(), before = new App();
    const pay = (app, proof) => app.ask('/app/cloud/paid', 'POST', { proof }), may = async (app) => (await (await app.ask('/app/state')).json()).paid;
    const write = async (app, id = randomBytes(16).toString('hex')) => (await app.blob(id, 'PUT', randomBytes(100))).status;
    // The others go, or there is no room.
    for (const secret of entered) await fetch(here + '/app/cloud', { method: 'DELETE', headers: { Authorization: 'Bearer ' + secret } });
    const old = randomBytes(16).toString('hex');
    await free.signIn('dan');
    await other.signIn('eve');
    assert.equal(await write(free, old), 204);
    await free.put('folder', 'f1', 0, { head: { name: 'Early' } });
    await claude.begin();
    const { code } = await (await free.ask('/app/code', 'POST')).json(), back = new URL((await claude.send(code)).headers.get('Location'));
    await claude.keys({ grant_type: 'authorization_code', code: back.searchParams.get('code'), redirect_uri: claude.back, code_verifier: claude.proof, resource: here + '/mcp' });
    assert(await may(free) && (await claude.call('list_library')).content[0].text.includes('Early'));
    // Whoever connected Claude without an account.
    const early = new Claude();
    await before.open();
    await early.begin();
    const second = await (await before.ask('/app/code', 'POST')).json(), again = new URL((await early.send(second.code)).headers.get('Location'));
    await early.keys({ grant_type: 'authorization_code', code: again.searchParams.get('code'), redirect_uri: early.back, code_verifier: early.proof, resource: here + '/mcp' });
    assert.equal((await pay(free, 'nonsense')).status, 403);
    passed('nothing is sold yet: everybody with an account has everything');

    // The first app in which one can subscribe. Who has an older one is not asked.
    const buyer = new App(), fresh = new App();
    await buyer.signIn('fay');
    fresh.sells = true;
    assert.equal((await fresh.ask('/app/code', 'POST')).status, 402);
    assert.equal(await write(buyer), 204);
    buyer.sells = true;
    assert.equal((await buyer.changes()).paid, false);
    assert.equal(await write(buyer), 402);
    buyer.sells = undefined;
    assert.equal(await write(buyer), 402, 'the same person on a device with an older one');
    buyer.sells = false;
    assert.equal(await write(buyer), 204, 'it was only a try, and is over');
    buyer.sells = true;
    // In TestFlight, where a year lasts a day and all of it a week.
    const play = (ago) => bought({ environment: 'Sandbox', originalTransactionId: '300', transactionId: '300', expiresDate: Date.now() - ago * 24 * 3600_000 });
    assert.deepEqual(await (await pay(buyer, play(61))).json(), { paid: false });
    assert.deepEqual(await (await pay(buyer, play(50))).json(), { paid: true });
    assert.equal(await write(buyer), 204);
    assert(await may(free) && await may(other));
    assert.equal(await write(free), 204);
    passed('only who has an app in which one can subscribe is asked, and play money lasts longer');

    // From today on everybody is.
    await before.close();
    process.kill(-server.pid);
    await wait(1500);
    server = start('--var', 'SOLD:yes');
    await up();
    assert.equal(await may(free), false);
    assert.equal(await write(free), 402);
    assert.equal((await free.ask('/app/cloud/thing/folder/f2?base=0', 'PUT', { head: shut(free.lock, {}), value: shut(free.lock, {}), blobs: [] })).status, 402);
    assert.equal((await free.ask('/app/code', 'POST')).status, 402);
    assert.equal((await new App().ask('/app/code', 'POST')).status, 402);
    let said = await claude.call('list_library');
    assert(said.isError && said.content[0].text.includes('subscription') && !said.content[0].text.includes('Early'));
    assert.equal((await free.blob(old)).status, 200);
    assert.equal((await free.changes()).things.length, 1);
    await before.open();
    assert.equal((await early.call('list_library')).isError, false);
    passed('without a subscription: everything can still be read and taken along, and nothing new comes');

    const day = 24 * 3600_000, now = Date.now(), until = now + 3600_000;
    for (const [what, proof] of Object.entries({
      'another app': bought({ bundleId: 'com.somebody.else' }), 'something else of ours': bought({ productId: 'openwrite.stickers' }), 'without an end': bought({ expiresDate: undefined }),
      'signed by a developer': bought({}, { by: 'other' }), 'signed by itself': bought({}, { by: 'root', chain: ['leaf', 'middle', 'root'] }), 'without Apple': bought({}, { chain: ['leaf', 'middle'] }), 'the wrong way round': bought({}, { chain: ['leaf', 'root', 'middle'] }),
      'signed before the certificate': bought({ signedDate: now - 90 * day }), 'signed tomorrow': bought({ signedDate: now + day }), changed: bought().replace(/\.[^.]+\./, `.${Buffer.from(JSON.stringify({ bundleId: 'com.sasha.squarednotebook', productId: 'openwrite.cloud.year', originalTransactionId: '1', transactionId: '1', expiresDate: now + 1e10, signedDate: now })).toString('base64url')}.`),
      nothing: undefined, 'a number': 7,
    })) assert.equal((await pay(free, proof)).status, 403, what);
    assert.equal((await pay(free, bought({ expiresDate: now - 4 * day }))).status, 200);
    assert.equal(await may(free), false, 'over for four days');
    assert.equal((await pay(new App(), bought())).status, 403, 'without an account');
    passed('only what Apple has signed for this app counts');

    assert.deepEqual(await (await pay(free, bought({ transactionId: '101', expiresDate: until }))).json(), { paid: true });
    assert.equal(await write(free), 204);
    said = await claude.call('list_library');
    assert(!said.isError && said.content[0].text.includes('Early'));
    assert.equal((await free.ask('/app/code', 'POST')).status, 200);
    const taken = await pay(other, bought({ transactionId: '101', expiresDate: until }));
    assert.equal(taken.status, 409);
    assert.deepEqual(await taken.json(), { ways: ['apple'] });
    assert.equal(await write(other), 402);
    passed('paid: it goes on at once, for one account');

    // The money was given back, and an old paper doesn't bring it back.
    const gone = { transactionId: '101', expiresDate: until, revocationDate: now - 5 * day };
    assert.equal(await news(bought({ ...gone, transactionId: '100', expiresDate: now - 4 * day })), 200);
    assert(await may(free), 'an earlier month was given back');
    assert.equal(await news(bought(gone)), 200);
    assert.equal(await may(free), false);
    await pay(free, bought({ transactionId: '101', expiresDate: until, signedDate: now - 60_000 }));
    assert.equal(await may(free), false, 'an old paper');
    assert.equal(await news(bought({ transactionId: '101', expiresDate: until })), 200);
    assert(await may(free), 'Apple took it back that the money was given back');
    assert.equal(await news(bought({ ...gone, signedDate: Date.now() + 1000 })), 200);
    assert.equal(await may(free), false);
    // Bought again. Then Apple renews it, and nobody has opened the app.
    await pay(free, bought({ transactionId: '102', expiresDate: now - 2 * day }));
    assert(await may(free), 'a few days late');
    assert.equal(await news(bought({ transactionId: '103', expiresDate: now + 30 * day })), 200);
    await pay(free, bought({ originalTransactionId: '7', transactionId: '7', expiresDate: now - 9 * day }));
    assert(await may(free), 'another one from long ago');
    // The card doesn't work, and Apple tries it for two weeks more.
    await pay(other, bought({ originalTransactionId: '200', transactionId: '200', expiresDate: now - 4 * day }));
    assert.equal(await may(other), false);
    await news(bought({ originalTransactionId: '200', transactionId: '200', expiresDate: now - 4 * day }), { signedRenewalInfo: apple.sign({ gracePeriodExpiresDate: now + 12 * day }) });
    assert(await may(other));
    assert.equal(await news(bought({ originalTransactionId: '999' })), 200, 'nobody has brought it yet');
    assert.equal(await news(undefined), 200, 'a try from Apple');
    assert.equal((await fetch(here + '/apple', { method: 'POST', body: JSON.stringify({ signedPayload: apple.sign({ data: { signedTransactionInfo: bought() } }, { by: 'other' }) }) })).status, 403);
    passed('Apple says it by itself: renewed, given back, or a card that doesn’t work');

    // The account is deleted: the subscription is free for another one.
    assert.equal((await free.ask('/app/cloud', 'DELETE')).status, 204);
    assert.equal((await pay(other, bought({ transactionId: '103', expiresDate: now + 30 * day }))).status, 200);
    passed('after deleting the account, the subscription counts for another one');

    // Who came in with Apple isn't in Apple's list any more after that.
    const gina = new App(), { apple: proof } = sign('gina');
    assert.equal((await gina.enter({ apple: { ...proof, code: 'nonsense' } })).status, 200, 'without a permit everything works too');
    Object.assign(gina, await (await gina.enter({ apple: { ...proof, code: 'code-1' } })).json().then(({ token }) => ({ secret: token })));
    for (let i = 0; i < 20 && !permits.length; i++) await wait(100);
    await wait(300);
    assert.equal((await gina.ask('/app/cloud', 'DELETE')).status, 204);
    for (let i = 0; i < 60 && given.length < 2; i++) await wait(100);
    assert.deepEqual([permits, given], [['permit-code-1'], ['permit-code-1', 'permit-code-1']]);
    passed('deleted: the permit from Apple is given back, also if Apple isn’t there at first');
  }

  const guesser = new Claude();
  await guesser.begin();
  // There, this computer may come from many addresses, and each one has its ten tries.
  for (let i = 0; i < (server ? 9 : 150) && !guesser.html.includes('too often'); i++) await guesser.take(await guesser.send('AAAAAA' + 'BCDEFGHJK'[i % 9] + 'BCDEFGHJKMNPQRSTU'[i % 17]));
  assert(guesser.html.includes('too often'));
  passed('nobody can try many codes');
} catch (error) {
  console.error(error, '\n' + log.slice(-3000));
  process.exitCode = 1;
} finally {
  keys?.close();
  if (server) process.kill(-server.pid);
  await wait(500);
  rmSync(folder, { recursive: true, force: true });
  apple?.close();
  process.exit();
}
