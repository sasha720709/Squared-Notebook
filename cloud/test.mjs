// Plays both sides, the app and Claude. `npm test` runs the cloud on this computer; with THERE=https://… it tries the real one.
import { execFileSync, spawn } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import assert from 'node:assert/strict';

const here = process.env.THERE ?? 'http://localhost:8787', folder = mkdtempSync(tmpdir() + '/cloud-');
const server = process.env.THERE ? null : spawn('npx', ['wrangler', 'dev', '--port', '8787', '--persist-to', folder, '--var', 'ORIGIN:' + here], { cwd: import.meta.dirname, detached: true, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } });
let log = '';
for (const out of server ? [server.stdout, server.stderr] : []) out.on('data', (data) => (log += data));
const wait = (time) => new Promise((done) => setTimeout(done, time));
const passed = (what) => console.log('✓', what);

/** An iPad. */
class App {
  secret = randomBytes(32).toString('base64url');
  jobs = []; linked = undefined; does = () => ({ said: 'Done.' }); hears = true;
  ask(path, method = 'GET', body) { return fetch(here + path, { method, headers: { Authorization: 'Bearer ' + this.secret, 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) }); }
  open() {
    this.line = new WebSocket(here.replace('http', 'ws') + '/app/socket', { headers: { Authorization: 'Bearer ' + this.secret } });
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
  for (let i = 0; ; i++) { try { await fetch(here); break; } catch { assert(i < 120, 'It does not start:\n' + log); await wait(500); } }
  const app = new App(), claude = new Claude(), picture = Buffer.from('a picture').toString('base64');

  let answer = await fetch(here + '/mcp', { method: 'POST', body: '{}' });
  assert.equal(answer.status, 401);
  const about = answer.headers.get('WWW-Authenticate').match(/resource_metadata="([^"]+)"/)[1], told = await (await fetch(about)).json();
  assert.equal(told.resource, here + '/mcp');
  const ways = await (await fetch(here + '/.well-known/oauth-authorization-server')).json();
  assert(ways.client_id_metadata_document_supported && ways.token_endpoint_auth_methods_supported.includes('none') && ways.code_challenge_methods_supported.includes('S256'));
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

  // The readable copy.
  const own = (kind, id) => ({ folder: 'f', notebook: 'n', document: 'd' })[kind] + createHash('sha256').update(`${kind}:${id}`).digest('hex').slice(0, 8);
  const [algebra, note, lectures, sheet] = ['A1B2C3D4-0000-4000-8000-000000000001', 'A1B2C3D4-0000-4000-8000-000000000002', 'A1B2C3D4-0000-4000-8000-000000000003', 'new-A1B2C3D4-0000-4000-8000-000000000004'];
  const whole = {
    folders: [{ id: lectures, name: 'Lectures' }],
    books: [{ id: algebra, name: 'Algebra', folder: lectures, pages: 2, used: 5, stamp: 's1', about: '1 Groups; 2 Rings' }, { id: note, name: 'Quick note', pages: 1, used: 9, stamp: 's1' }],
    files: [{ id: sheet, name: 'Sheet 1.pdf', stamp: 'x' }], open: { book: algebra, page: 2 },
  };
  assert.equal((await app.ask('/app/library', 'PUT', { ...whole, folders: [{ id: '../x', name: 'No' }] })).status, 400);
  assert.equal((await app.ask('/app/book/' + algebra, 'PUT', { stamp: 's1', pages: [] })).status, 409, 'only with a library');
  const wants = async (path, body) => (await (await app.ask(path, 'PUT', body)).json()).wants;
  assert.deepEqual(await wants('/app/library', whole), [algebra, note, sheet]);
  const pages = [{ id: 'P1', stamp: 'a', about: 'Groups', text: 'A group has an inverse for each element.' }, { id: 'P2', stamp: 'b', about: 'Кольца | rings', text: 'Каждое кольцо — это группа. הטבעת' }];
  assert.deepEqual(await wants('/app/book/' + algebra, { stamp: 's1', pages }), ['P1', 'P2']);
  assert.deepEqual(await wants('/app/book/' + note, { stamp: 's1', pages: [{ id: 'Q1', stamp: 'a', text: 'Milk, bread' }] }), ['Q1']);
  assert.deepEqual(await wants('/app/book/' + sheet, { stamp: 'x', pages: [{ id: '1', text: 'Exercise: show that every inverse is unique.' }] }), []);
  const leaf = (book, page, stamp, bytes, sight) => fetch(`${here}/app/leaf/${book}/${page}?${new URLSearchParams({ stamp, sight: JSON.stringify(sight) })}`, { method: 'PUT', headers: { Authorization: 'Bearer ' + app.secret }, body: bytes });
  const sight = { page: 'P2', area: [[0, 0], [840, 1188]], size: [1344, 1901] };
  assert.equal((await leaf(algebra, 'P2', 'b', Buffer.from('page two'), sight)).status, 204);
  assert.equal((await leaf(algebra, 'P1', 'old', Buffer.from('page one'), sight)).status, 409, 'the page has changed since');
  assert.deepEqual(await wants('/app/library', whole), [algebra, note], 'what is missing is asked for again');
  assert.deepEqual(await wants('/app/book/' + algebra, { stamp: 's1', pages }), ['P1']);
  assert.equal((await leaf(algebra, 'P1', 'a', Buffer.from('page one'), sight)).status, 204);
  assert.deepEqual(await wants('/app/library', whole), [note]);
  passed('the app sends a copy, and only what has changed');

  await app.close();
  await wait(200);
  await says('list_library');
  assert.match(await says('list_library'), new RegExp(`copy[^]*\\[${own('folder', lectures)}\\] folder “Lectures”[^]*${own('notebook', note)}[^]*${own('notebook', algebra)}\\] notebook “Algebra”, 2 pages in “Lectures”: 1 Groups[^]*Sheet 1`));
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
  passed('with the app closed: list, find in three languages, read and look, from the copy');

  assert.match(await says('create_notebook', { name: 'Week 1', folder: ['Lectures', 'Monday'] }), /“Week 1” is made, in “Lectures \/ Monday”/);
  let list = await says('list_library');
  const week = list.match(/\[(n\w+)\] notebook “Week 1”, 1 pages in “Lectures › Monday”, not on the iPad yet/)[1], monday = list.match(/\[(f\w+)\] folder “Monday”/)[1];
  assert.match(await says('organize_library', { changes: [{ item: week, title: 'Week 1', name: 'Week one', folder: ['monday'], pin: true }, { item: own('notebook', note), title: 'Quick note', folder: ['Lectures', 'Monday'] }, { item: own('notebook', algebra), title: 'Wrong', name: 'X' }], folders: [['Tuesday']] }), /“Week 1”: now “Week one” in “monday”, pinned[^]*“Quick note”: now[^]*Lectures \/ Monday|“Wrong”: not done/);
  assert.match(await says('save_document', { name: 'Summary', text: 'Rings are \\textbf{groups}.', folder: ['Lectures'] }), /“Summary.pdf” is saved/);
  assert.match(await says('find_in_notebooks', { words: 'textbf' }), /Summary.pdf/);
  assert.match(await says('move_to_trash', { items: [{ item: own('notebook', algebra), title: 'Algebra' }] }), /goes to the trash/);
  assert.match(await says('move_to_trash', { items: [{ item: own('notebook', algebra), title: 'Algebra' }] }), /^No: “Algebra”: not done/);
  list = await says('list_library');
  assert(!list.includes('“Algebra”') && list.includes('folder “Tuesday”') && list.includes('“Week one”') && list.includes('Summary.pdf') && list.includes(monday), list);
  app.jobs = []; app.does = () => ({ said: 'Done.' });
  await app.open();
  await wait(500);
  assert.deepEqual(app.jobs.map((job) => job.tool), ['point', 'new', 'arrange', 'write', 'trash']);
  const [, made, moved, saved] = app.jobs.map((job) => job.input);
  assert.equal(own('notebook', made.id), week);
  assert.equal(own('folder', made.made.at(-1).id), monday);
  assert.deepEqual(moved.changes[1].from, []);
  assert(moved.made.some((one) => one.way[0] === 'Tuesday') && saved.id);
  assert.deepEqual(app.jobs[0].sight, sight);
  // As the app is afterwards.
  const now = { folders: [...whole.folders, { id: made.made.at(-1).id, name: 'Monday', parent: lectures }], books: [whole.books[1], { id: made.id, name: 'Week one', pages: 1, stamp: 's1' }], files: whole.files };
  assert.deepEqual(await wants('/app/library', now), [note, made.id]);
  await app.close();
  await wait(200);
  await says('list_library');
  list = await says('list_library');
  assert(list.includes(week) && !list.includes('not on the iPad yet') && !list.includes('Summary.pdf'), 'what the app sends counts: ' + list);
  assert.match(await says('find_in_notebooks', { words: 'inverse' }), /^(?![^]*Algebra)[^]*Sheet 1/);
  passed('with the app closed: Claude goes on with what it made, and the app gets the same ids');

  assert.equal((await app.ask('/app/copy', 'DELETE')).status, 204);
  assert.match(await says('read_pages', { item: own('document', sheet) }), /^No: [^]*hasn’t allowed/);
  assert.equal((await app.ask('/app/book/' + note, 'PUT', { stamp: 's2', pages: [] })).status, 409);
  await wants('/app/library', now);
  await wants('/app/book/' + note, { stamp: 's1', pages: [{ id: 'Q1', stamp: 'a', text: 'Milk, bread' }] });
  if (server) {
    const files = execFileSync('sh', ['-c', `cat $(find ${folder} -name '*.sqlite*' -path '*Person*')`], { maxBuffer: 1e9 });
    for (const word of ['Milk', 'Quick note', 'Monday']) assert(!files.includes(word), `“${word}” lies there unlocked`);
    assert(files.includes('Q1'));
  }
  passed('the copy can be switched off, and what is kept is locked');

  const stranger = new App();
  assert.equal((await (await stranger.ask('/app/state')).json()).linked, false);
  assert.equal((await app.ask('/app', 'DELETE')).status, 204);
  if (server) {
    assert.equal((await claude.raw('tools/list')).status, 401);
    assert.notEqual(await claude.keys({ grant_type: 'refresh_token', refresh_token: claude.again }), 200);
  } else {
    // There the old key is known everywhere only after a minute, but it opens nothing.
    const left = await claude.raw('tools/call', { name: 'see_open_page', arguments: {} });
    assert(left.status === 401 || (await left.json()).result.content[0].text.includes('isn’t connected any more'));
  }
  assert.equal((await (await app.ask('/app/state')).json()).linked, false);
  assert.equal((await app.ask('/app/page', 'PUT', { said: 'secret' })).status, 409);
  passed('switched off: nothing is left, and Claude is out');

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
  if (server) process.kill(-server.pid);
  await wait(500);
  rmSync(folder, { recursive: true, force: true });
  process.exit();
}
