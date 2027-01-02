// Plays Claude from outside, with the cloud running on this computer and the app's own code at the other end
// (more/claude.swift). Both talk through files in /tmp/claude: `phase` says what the app should do next, and `state.json`
// is what it shows. `node more/claude.mjs cloud`
import { spawn } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';

const here = 'http://localhost:8787', spot = '/tmp/claude';
rmSync(spot, { recursive: true, force: true });
mkdirSync(spot, { recursive: true });
const server = spawn('npx', ['wrangler', 'dev', '--port', '8787', '--persist-to', spot + '/kept', '--var', 'ORIGIN:' + here, '--var', 'PLACE:', '--var', 'MASTER:' + 'a'.repeat(64)], { cwd: process.argv[2], detached: true, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } });
let log = '', wrong = 0, phases = 0;
for (const out of [server.stdout, server.stderr]) out.on('data', (data) => (log += data));
const wait = (time) => new Promise((done) => setTimeout(done, time));
const say = (text) => console.log(text);
const check = (right, what) => { if (!right) { wrong++; say('WRONG ' + what); } return right; };
const short = (text, most = 230) => String(text).replace(/\s*\n\s*/g, ' / ').slice(0, most);
setTimeout(() => { say('WRONG it takes too long: ' + short(log.slice(-600), 600)); end(1); }, 390_000).unref();
const end = (code) => { try { process.kill(-server.pid); } catch { /* It is gone. */ } process.exit(code); };

const state = () => { try { return JSON.parse(readFileSync(spot + '/state.json', 'utf8')); } catch { return {}; } };
async function until(what, right, most = 10_000) {
  for (const last = Date.now() + most; Date.now() < last; await wait(60)) { const now = state(); if (right(now)) return now; }
  check(false, `${what}: ${JSON.stringify({ ...state(), code: undefined })}`);
  return state();
}
/** The app does this, and then says so. */
async function phase(name) {
  const line = `${++phases} ${name}`;
  writeFileSync(spot + '/phase.new', line);
  renameSync(spot + '/phase.new', spot + '/phase');
  return until('the app does “' + name + '”', (now) => now.phase === line, 25_000);
}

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
    const begun = Date.now(), answer = await this.raw('tools/call', { name, arguments: args });
    if (!answer.ok) return { status: answer.status, said: '', shots: [], failed: true };
    const { result, error } = await answer.json(), parts = result?.content ?? [];
    const shots = parts.flatMap((part, index) => part.type === 'image' ? [{ name: parts[index - 1]?.text.match(/“(.+)”/)?.[1], data: part.data }] : []);
    const said = parts[0]?.text ?? JSON.stringify(error);
    say(`${name}: ${Date.now() - begun} ms${shots.length ? `, ${shots.length} picture of ${Math.round(shots[0].data.length / 1000)} k` : ''}${result?.isError ? ', FAILED' : ''}: ${short(said)}`);
    return { status: 200, said, shots, failed: result?.isError ?? true };
  }
}

/** "claude iphone": the app on an iPhone, with nothing else beside it. */
async function pocket(claude) {
  let now, seen = await claude.call('see_open_page');
  check(seen.said.includes('Page 1 of 3 of the notebook “Lecture 5”') && seen.said.includes('on the iPhone') && seen.shots.length === 1, 'the open page isn’t shown');
  const [, wide, high] = (seen.said.match(/picture is (\d+) × (\d+) pixels/) ?? []).map(Number);
  await claude.call('point_at_page', { picture: seen.shots[0]?.name, places: [{ left: Math.round(290 * wide / 840), top: Math.round(172 * high / 1188), right: Math.round(312 * wide / 840), bottom: Math.round(188 * high / 1188), words: 'The sign is wrong', kind: 'mistake' }] });
  now = await until('a mark', (now) => now.marks.length === 1 && now.signs === 1, 4000);
  await phase('picture: pointed at on an iPhone');
  let list = await claude.call('list_library');
  const tag = (name) => list.said.split('\n').find((line) => line.includes(`“${name}”`))?.match(/\[(\w+)\]/)?.[1];
  check((await claude.call('find_in_notebooks', { words: 'Old' })).said.includes('“Old”'), 'it isn’t found');
  await claude.call('read_pages', { item: 'this' });
  check((await claude.call('look_at_page', { item: tag('Lecture 5'), page: 2 })).shots.length === 1, 'page 2 isn’t shown');
  await claude.call('open_in_app', { item: 'this', page: 2 });
  await until('page 2 is open', (now) => now.at === 1, 5000);
  check((await claude.call('edit_pages', { do: 'add_after' })).said.includes('only read'), 'a page is added on an iPhone');
  const set = await claude.call('change_settings', { settings: { tabs: false, theme: 'mint' } });
  check(set.said.includes('only on the iPad'), 'the tabs of an iPhone');
  await until('the theme', (now) => now.theme === 'mint', 4000);
  await claude.call('change_settings', { back: true });
  await claude.call('see_settings');
  await claude.call('organize_library', { changes: [{ item: tag('Old'), title: 'Old', name: 'Waves', folder: ['Physics', 'Optics'] }], folders: [['Empty']] });
  await until('moved and renamed', (now) => now.things.includes('Physics › Optics/Waves') && now.folders.includes('Empty'), 4000);
  await claude.call('save_document', { name: 'Summary', text: 'A wave is $y = 1$.', folder: ['Physics'] });
  await until('a file', (now) => now.things.includes('Physics/Summary.pdf'), 8000);
  check((await claude.call('create_notebook', { name: 'Week 1', folder: ['Lectures'], cover: 'waves', colour: 'sky' })).said.match(/cover waves sky.*on an iPad/), 'it doesn’t say where one can write in it');
  await until('a notebook', (now) => now.things.includes('Lectures/Week 1'), 4000);
  list = await claude.call('list_library');
  check(/“Week 1”.*cover waves sky/.test(list.said), 'the list doesn’t say the cover');
  await claude.call('open_in_app', { item: list.said.match(/\[(\w+)\] folder “Physics”/)[1] });
  await until('the folder is shown, and it says what was done', (now) => !now.open && now.word.includes('changes') && !now.told, 7000);
  await phase('picture: the iPhone says what Claude did');

  // Left without a notebook open: there is a list, and no page.
  await phase('leave');
  await wait(2500);
  check((await claude.call('see_open_page')).failed, 'a page that nobody has open');
  const closed = await claude.call('list_library');
  check(closed.said.includes('as it was left') && closed.said.includes('“Week 1”'), 'the list as it was left isn’t there');
  for (const [name, args] of [['create_notebook', { name: 'Week 2', folder: ['Lectures'] }], ['move_to_trash', { items: [{ item: tag('Waves'), title: 'Waves' }] }]]) check((await claude.call(name, args)).said.startsWith('Taken on'), name + ' isn’t taken on');
  await phase('back');
  await until('done once it is open', (now) => now.things.includes('Lectures/Week 2') && !now.things.some((name) => name.endsWith('/Waves')), 8000);
  await until('told', (now) => now.word && !now.told, 6000);
  list = await claude.call('list_library');
  const gone = await claude.call('move_to_trash', { items: [{ item: tag('Summary.pdf'), title: 'Summary.pdf' }, { item: list.said.match(/\[(\w+)\] folder “Lectures”/)[1], title: 'Lectures' }] });
  check(gone.said.includes('“Lectures”: in the trash, with everything in it'), 'a folder isn’t deleted');
  await until('a file and a folder are deleted', (now) => !now.things.includes('Physics/Summary.pdf') && !now.folders.includes('Lectures') && !now.things.some((name) => name.startsWith('Lectures/')), 4000);
  await phase('undo');
  await phase('lecture');
  await until('the lecture is open', (now) => now.open === 'Lecture 5', 6000);
  await phase('leave');
  await wait(2500);
  seen = await claude.call('see_open_page');
  check(seen.said.includes('Lecture 5') && seen.said.includes('as it was left') && seen.shots.length === 1, 'the page as it was left isn’t there');
  await phase('back');
  await wait(500);
  await phase('off');
  await wait(1500);
  const left = await claude.call('see_open_page');
  check(left.status === 401 || left.said.includes('isn’t connected any more'), 'Claude still sees the page');
}

try {
  for (let i = 0; ; i++) { try { await fetch(here); break; } catch { if (i > 160) throw new Error('the cloud does not start'); await wait(500); } }
  say('the cloud runs');
  writeFileSync(spot + '/up', '');
  const claude = new Claude();
  let now = await until('the app is there', (now) => now.open === 'Lecture 5', 60_000);
  await phase('on');
  now = await until('a code', (now) => now.code, 15_000);
  check(/^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(now.code), 'the code is ' + now.code + ', trouble ' + now.trouble);
  check(!now.linked, 'it is connected already');
  if (now.phone) { await phase('settings'); await wait(500); now = await until('a code still', (now) => now.code, 5000); }
  check(await claude.connect(now.code.toLowerCase()) === 200, 'the code isn’t taken');
  now = await until('connected', (now) => now.linked && !now.code, 5000);

  if (now.phone) { await pocket(claude); say(`Claude on an iPhone: ${wrong} things wrong`); await phase('end'); end(0); }

  // "check"
  let seen = await claude.call('see_open_page');
  check(seen.said.includes('Page 1 of 3 of the notebook “Lecture 5”, in “Physics”') && seen.said.includes('has it open') && seen.shots.length === 1, 'the open page isn’t shown');
  const [, wide, high] = (seen.said.match(/picture is (\d+) × (\d+) pixels/) ?? []).map(Number);
  if (seen.shots[0]) writeFileSync(spot + '/seen.jpg', Buffer.from(seen.shots[0].data, 'base64'));
  // Dots of ink lie at 60, 180, 300 … on the page.
  const place = (x, y, kind, words, [left, top] = [-9, -7]) => ({ left: Math.round((x + left) * wide / now.size[0]), top: Math.round((y + top) * high / now.size[1]), right: Math.round((x + 12) * wide / now.size[0]), bottom: Math.round((y + 8) * high / now.size[1]), words, kind });
  await claude.call('point_at_page', { picture: seen.shots[0]?.name, places: [place(300, 180, 'mistake', 'The sign is wrong: it should be a minus'), place(420, 540, 'right', 'Right'), place(540, 660, 'note', 'Only for x > 0')] });
  now = await until('three marks', (now) => now.marks.length === 3 && now.signs === 3, 4000);
  now.marks.forEach((mark, index) => { const [x, y] = [[300, 180], [420, 540], [540, 660]][index]; check(Math.abs(mark.box[0] + mark.box[2] / 2 - x) < 4 && Math.abs(mark.box[1] + mark.box[3] / 2 - y) < 4 && mark.box[2] < 34, `mark ${index} is at ${mark.box}`); });
  await phase('picture: pointed at by Claude');

  // Looking around
  let list = await claude.call('list_library');
  const tag = (name) => list.said.split('\n').find((line) => line.includes(`“${name}”`))?.match(/\[(\w+)\]/)?.[1];
  check(tag('Lecture 5') && tag('Old') && tag('Physics'), 'the list has no tags: ' + list.said);
  check((await claude.call('find_in_notebooks', { words: 'Old' })).said.includes('“Old”'), 'it isn’t found');
  await claude.call('read_pages', { item: 'this' });
  seen = await claude.call('look_at_page', { item: tag('Lecture 5'), page: 2 });
  check(seen.shots.length === 1, 'page 2 isn’t shown');
  await claude.call('point_at_page', { picture: seen.shots[0]?.name, places: [place(180, 300, 'note', 'On the second page')] });
  now = await until('a mark on page 2', (now) => now.marks.length === 4 && now.marks.some((mark) => mark.page === 1), 4000);
  await claude.call('open_in_app', { item: 'this', page: 2 });
  now = await until('page 2 is open', (now) => now.at === 1 && now.signs === 1, 5000);

  // Working in it
  await claude.call('organize_library', { changes: [{ item: tag('Old'), title: 'Old', name: 'Waves', folder: ['Physics', 'Optics'] }], folders: [['Empty']] });
  now = await until('moved and renamed', (now) => now.things.includes('Physics › Optics/Waves') && now.folders.includes('Empty'), 4000);
  check((await claude.call('organize_library', { changes: [{ item: tag('Old'), title: 'Old', name: 'Wrong' }] })).said.includes('not done'), 'an old name still works');
  await claude.call('edit_pages', { do: 'add_after' });
  now = await until('a page more', (now) => now.count === 4 && now.at === 2, 4000);
  await claude.call('edit_pages', { do: 'paper', sheet: 'lines', tint: 'dark' });
  now = await until('dark paper', (now) => now.dark, 4000);
  const set = await claude.call('change_settings', { settings: { tabs: false, theme: 'mint' }, buttons: [{ button: 'bookmark', do: 'put', next_to: 'eraser' }] });
  check(set.said.includes('eraser, bookmark') && set.said.includes('- tabs: off'), 'setting up: ' + short(set.said, 300));
  check((await claude.call('see_settings')).said.includes('- theme: mint'), 'it isn’t mint');
  await claude.call('change_settings', { back: true });
  check((await claude.call('see_settings')).said.includes('- theme: classic'), 'it doesn’t go back');
  await claude.call('save_document', { name: 'Summary', text: '\\section*{Waves}\nA wave is $y = A\\sin(kx - \\omega t)$.\n\\begin{itemize}\\item one \\item two\\end{itemize}', folder: ['Physics'] });
  now = await until('a file', (now) => now.things.includes('Physics/Summary.pdf'), 8000);
  await claude.call('type_up_notebook', { item: 'this', name: 'Typed' });
  await claude.call('create_notebook', { name: 'From Claude', folder: ['Physics'], open: true });
  now = await until('the new notebook is open', (now) => now.open === 'From Claude', 6000);
  await phase('picture: a new notebook');
  list = await claude.call('list_library');
  check((await claude.call('move_to_trash', { items: [{ item: tag('Waves'), title: 'Something else' }] })).said.includes('not done'), 'it deletes under a wrong name');
  await claude.call('move_to_trash', { items: [{ item: tag('Waves'), title: 'Waves' }] });
  now = await until('in the trash', (now) => !now.things.some((name) => name.endsWith('/Waves')), 4000);
  await claude.call('open_in_app', { item: tag('Lecture 5'), page: 1 });
  now = await until('the lecture is open again', (now) => now.open === 'Lecture 5' && now.at === 0, 6000);

  // The app is left, and opened again
  await claude.call('create_notebook', { name: 'Scrap' });
  await until('something to delete', (now) => now.things.some((name) => name.endsWith('/Scrap')), 4000);
  list = await claude.call('list_library');
  await phase('home');
  now = await until('it says what was done', (now) => now.word.includes('changes') && !now.told, 5000);
  say('the home screen says: ' + now.word);
  await phase('picture: the home screen says what Claude did');
  await phase('lecture');
  await until('the lecture is open once more', (now) => now.open === 'Lecture 5' && now.at === 0, 6000);
  await phase('leave');
  await wait(2500);
  seen = await claude.call('see_open_page');
  check(seen.said.includes('Lecture 5') && seen.said.includes('as it was left') && seen.shots.length === 1, 'the page as it was left isn’t there');
  const taken = async (what, name, args) => {
    const answer = await claude.call(name, args);
    check(!answer.failed && answer.said.startsWith('Taken on') && answer.said.includes('as soon as it is opened'), what + ' isn’t taken on: ' + short(answer.said));
    return answer.said.match(/w[0-9a-f]{6}/)?.[0];
  };
  await taken('pointing', 'point_at_page', { picture: seen.shots[0]?.name, places: [place(180, 180, 'mistake', 'Said while it was closed')] });
  const setup = await claude.call('see_settings');
  check(!setup.failed && setup.said.includes('- theme: classic') && setup.said.includes('when it was left'), 'how it was set up isn’t there: ' + short(setup.said, 300));
  await taken('setting up', 'change_settings', { settings: { theme: 'sand' } });
  const closed = await claude.call('list_library');
  check(!closed.failed && closed.said.includes('as it was left') && closed.said.includes('“Lecture 5”') && closed.said.includes('“Scrap”'), 'the list as it was left isn’t there: ' + short(closed.said, 600));
  await taken('a new notebook', 'create_notebook', { name: 'Algebra', folder: ['Monday'] });
  const twice = await taken('another one', 'create_notebook', { name: 'Twice' });
  await taken('moving', 'organize_library', { changes: [{ item: tag('From Claude'), title: 'From Claude', name: 'Geometry', folder: ['Monday'] }] });
  await taken('deleting', 'move_to_trash', { items: [{ item: tag('Scrap'), title: 'Scrap' }] });
  check((await claude.call('cancel_waiting', { numbers: [twice] })).said.startsWith('Cancelled: ' + twice), 'it can’t be cancelled');
  check((await claude.call('edit_pages', { do: 'add_last' })).failed, 'a page is added while nobody is there');
  await phase('back');
  now = await until('done once it is open', (now) => now.things.includes('Monday/Algebra') && now.things.includes('Monday/Geometry') && !now.things.some((name) => /Scrap|Twice|From Claude/.test(name)), 8000);
  now = await until('marked once it is open', (now) => now.marks.some((mark) => mark.words === 'Said while it was closed'), 6000);
  const meanwhile = (await claude.call('see_settings')).said;
  check(meanwhile.includes('finished in the meantime'), 'it doesn’t say what was done');
  check(meanwhile.includes('- theme: sand'), 'the theme that was asked for while it was closed isn’t there');
  await claude.call('change_settings', { back: true });
  await phase('picture: marked while it was closed');

  // What was told before may still stand there under the notebook.
  check(!now.word.includes('3') && now.told === 3, `told while the notebook is open: “${now.word}”, ${now.told} left to tell`);
  await phase('home');
  now = await until('it says what was done meanwhile', (now) => now.word.includes('3') && !now.told, 5000);
  say('the home screen says: ' + now.word);
  await phase('undo');
  now = await until('taken back', (now) => now.things.some((name) => name.endsWith('/Scrap')) && now.things.some((name) => name.endsWith('/From Claude')) && !now.things.some((name) => /Algebra|Geometry/.test(name)), 4000);
  await phase('lecture');
  await until('the lecture is open a third time', (now) => now.open === 'Lecture 5' && now.at === 0, 6000);

  // Many questions at once
  const begun = Date.now(), many = await Promise.all([0, 1, 2, 3].map((n) => n % 2 ? claude.call('list_library') : claude.call('see_open_page')));
  check(many.every((one) => !one.failed), 'four at once don’t work');
  say(`four at once: ${Date.now() - begun} ms`);

  // Another account of Claude beside the first
  await phase('another');
  now = await until('a code while it is connected', (now) => now.linked && now.code, 15_000);
  const second = new Claude();
  check(await second.connect(now.code) === 200, 'the code for another account isn’t taken');
  now = await until('that code was taken', (now) => now.linked && !now.code, 5000);
  check((await second.call('see_open_page')).said.includes('Lecture 5') && !(await claude.call('list_library')).failed, 'two accounts don’t work');

  // Switched off, and on again
  await phase('off');
  await wait(1500);
  const left = await claude.call('see_open_page');
  check(left.status === 401 || left.said.includes('isn’t connected any more'), 'Claude still sees the page: ' + left.status);
  check((await fetch(here + '/')).ok, 'the cloud is gone');
  await phase('on');
  now = await until('a new code', (now) => now.code, 15_000);
  check(!now.linked && !(await claude.raw('tools/list')).ok, 'the old key works again');
  const again = new Claude();
  check(await again.connect(now.code) === 200, 'the new code isn’t taken');
  now = await until('connected again', (now) => now.linked, 5000);
  check((await again.call('see_open_page')).said.includes('Lecture 5'), 'the page isn’t seen after connecting again');
  await phase('lost');
  await until('off without its secret', (now) => !now.on && !now.linked, 3000);
} catch (error) {
  check(false, short(error.stack ?? error, 600));
  say(short(log.slice(-900), 900));
}
say(`Claude: ${wrong} things wrong`);
await phase('end');
end(0);
