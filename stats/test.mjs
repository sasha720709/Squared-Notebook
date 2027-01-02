// Plays the app, a browser and Apple. `npm test` runs the statistics on this computer.
import { execFileSync, spawn } from 'node:child_process';
import { createHash, generateKeyPairSync, verify } from 'node:crypto';
import { createServer } from 'node:http';
import { gzipSync } from 'node:zlib';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import assert from 'node:assert/strict';

const here = 'http://localhost:8788', folder = mkdtempSync(tmpdir() + '/stats-'), DAY = 86400000;
const day = (ago) => new Date(Date.now() - ago * DAY).toISOString().slice(0, 10), hash = (text) => createHash('sha256').update(text).digest('hex');
const wrangler = (...what) => execFileSync('npx', ['wrangler', ...what], { cwd: import.meta.dirname, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' }, encoding: 'utf8' });
const passed = (what) => console.log('✓', what);

// Apple: it takes only the right key, has two days of sales, and one report that is corrected later.
const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
let running = false, fetched = 0, began = false;
const packed = (rows) => gzipSync([Object.keys(rows[0]).join('\t'), ...rows.map((one) => Object.values(one).join('\t'))].join('\n') + '\n');
const sale = (type, n, land = 'IL', device = 'iPad') => ({ Provider: 'APPLE', 'Product Type Identifier': type, Units: n, 'Country Code': land, Device: device });
const reports = { one: [{ Date: day(4), Event: 'Page view', 'Unique Counts': 30 }, { Date: day(3), Event: 'Page view', 'Unique Counts': 5 }], two: [{ Date: day(3), Event: 'Page view', 'Unique Counts': 40 }, { Date: day(3), Event: 'Impression', 'Unique Counts': 900 }], gone: [{ Date: day(3), Event: 'Delete', Counts: 6 }, { Date: day(3), Event: 'Install', Counts: 60 }] };
const apple = createServer((request, answer) => {
  const url = new URL(request.url, 'http://localhost:8797'), way = url.pathname, say = (what, status = 200) => { answer.writeHead(status, { 'Content-Type': 'application/json' }); answer.end(JSON.stringify(what)); };
  fetched++;
  if (way.startsWith('/file/')) { assert.equal(request.headers.authorization, undefined); return answer.end(packed(reports[way.slice(6)])); }
  const [head, body, sign] = (request.headers.authorization ?? '').replace('Bearer ', '').split('.');
  if (!sign || !verify('SHA256', Buffer.from(head + '.' + body), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(sign, 'base64url'))) return say({ errors: [{ detail: 'Not authorized' }] }, 401);
  assert.equal(JSON.parse(Buffer.from(body, 'base64url')).aud, 'appstoreconnect-v1');
  // As the real one does: a packed table isn't JSON, and everything else is.
  if (request.headers.accept !== (way === '/v1/salesReports' ? 'application/a-gzip' : 'application/json')) return say({ errors: [{ detail: 'The provided Accept header is not supported for this request' }] }, 406);
  if (way === '/v1/salesReports') {
    if (!began) return say({ errors: [{ detail: 'Invalid vendor number specified. Try again.' }] }, 400);
    const date = url.searchParams.get('filter[reportDate]');
    if (date === day(3)) return answer.end(packed([sale('1F', 7), sale('1F', 2, 'US', 'iPhone'), sale('3F', 1), sale('7F', 50), sale('IAY', 3)]));
    if (date === day(2)) return answer.end(packed([sale('1F', 12)]));
    return say({ errors: [{ detail: 'There were no sales for the date specified.' }] }, 404);
  }
  if (way === '/v1/apps') return say({ data: [{ id: '99' }] });
  if (way === '/v1/apps/99/analyticsReportRequests') return say({ data: running ? [{ id: 'r', attributes: { stoppedDueToInactivity: false } }] : [] });
  if (way === '/v1/analyticsReportRequests/r/reports') return say({ data: [{ id: 'seen', attributes: { name: 'App Store Discovery and Engagement Standard' } }, { id: 'left', attributes: { name: 'App Store Installations and Deletions Standard' } }, { id: 'x', attributes: { name: 'App Crashes' } }] });
  if (way === '/v1/analyticsReports/seen/instances') return say({ data: [{ id: 'two', attributes: { processingDate: day(1) } }, { id: 'one', attributes: { processingDate: day(2) } }] });
  if (way === '/v1/analyticsReports/left/instances') return say({ data: [{ id: 'gone', attributes: { processingDate: day(1) } }] });
  const instance = /^\/v1\/analyticsReportInstances\/(\w+)\/segments$/.exec(way)?.[1];
  return instance ? say({ data: [{ id: 's', attributes: { url: 'http://localhost:8797/file/' + instance } }] }) : say({ errors: [{ detail: 'Unknown ' + way }] }, 404);
}).listen(8797);

wrangler('d1', 'execute', 'stats', '--local', '--persist-to', folder, '--file', 'schema.sql', '--yes');
const link = 'a'.repeat(64);
wrangler('d1', 'execute', 'stats', '--local', '--persist-to', folder, '--yes', '--command', `INSERT INTO doors VALUES ('${hash(link)}', 'link', ${Date.now() + DAY}), ('${hash('b'.repeat(64))}', 'link', ${Date.now() - 1})`);
const server = spawn('npx', ['wrangler', 'dev', '--port', '8788', '--persist-to', folder, '--test-scheduled', '--var', 'APPLE:http://localhost:8797', '--var', 'LOCK:' + 'ab'.repeat(32)], { cwd: import.meta.dirname, detached: true, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } });
let log = '', cookie = '';
for (const out of [server.stdout, server.stderr]) out.on('data', (data) => (log += data));

const post = (path, what, headers = {}, method = 'POST') => fetch(here + path, { method, headers: { 'Content-Type': 'application/json', Origin: here, Cookie: cookie, ...headers }, body: what === undefined ? undefined : JSON.stringify(what) });
const count = async (what, status = 204) => assert.equal((await fetch(here + '/count', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(what) })).status, status, JSON.stringify(what));
const numbers = async () => {
  const got = await (await fetch(here + '/data?from=' + day(300), { headers: { Cookie: cookie } })).json();
  return { ...got, all: Object.fromEntries(got.rows.map(([source, kind, date, name, n]) => [[source, kind, date, name].join(' ').trim(), n])) };
};

try {
  for (let turn = 0; ; turn++) { if (await fetch(here).then((it) => it.ok, () => false)) break; assert(turn < 120, log); await new Promise((done) => setTimeout(done, 500)); }

  const first = { v: 1, day: day(0), age: 0, open: true, week: true, month: true, stay: true, device: 'ipad', version: '1.1', system: '27', language: 'he' };
  await count(first);
  await count({ ...first, language: 'xx', version: '<b>', device: 'fridge' });
  await count({ v: 1, day: day(0), age: 9, open: true, stay: true, week: true, device: 'iphone', version: '1.1', system: '26', language: 'ru' });
  await count({ v: 1, day: day(0), age: 9, use: ['write', 'ask', 'write', 'nonsense'], try: ['ask'], steps: ['two', 'nonsense'] });
  await count({ v: 1, day: day(0), use: ['write'] });
  await count({ ...first, test: true });
  for (const wrong of [null, [], { v: 2, day: day(0), open: true }, { v: 1, day: day(40), open: true }, { v: 1, day: day(-3), open: true }, { v: 1, day: '2027-02-31', open: true }, { v: 1, day: day(0) }, { v: 1, day: day(0), use: 'write' }]) await count(wrong, 400);
  await count({ ...first, more: 'x'.repeat(5000) }, 413);
  assert.equal((await fetch(here + '/count', { method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: JSON.stringify(first) })).status, 415);
  passed('the app’s counts are taken, and nothing else');

  for (const [path, method] of [['/data?from=2027-01-01', 'GET'], ['/link', 'POST'], ['/apple', 'POST'], ['/apple', 'DELETE'], ['/fetch', 'POST'], ['/leave', 'POST']]) assert.equal((await post(path, undefined, {}, method)).status, 401, path);
  assert.equal((await post('/enter', { link: 'b'.repeat(64) })).status, 403);
  assert.equal((await post('/enter', { link }, { Origin: 'https://elsewhere.com' })).status, 403);
  const entered = await post('/enter', { link });
  assert.equal(entered.status, 200);
  assert.match(entered.headers.get('Set-Cookie'), /HttpOnly; Secure; SameSite=Lax/);
  cookie = entered.headers.get('Set-Cookie').split(';')[0];
  assert.equal((await post('/enter', { link })).status, 403);
  passed('only a link opens the page, and only once');

  let { all, apple: state } = await numbers();
  const now = day(0), nine = day(9);
  assert.deepEqual(all, {
    [`app open ${now}`]: 3, [`app week ${now}`]: 3, [`app month ${now}`]: 2, [`app device ${now} ipad`]: 2, [`app device ${now} iphone`]: 1, [`app version ${now} 1.1`]: 2, [`app version ${now} other`]: 1,
    [`app system ${now} 27`]: 2, [`app system ${now} 26`]: 1, [`app language ${now} he`]: 1, [`app language ${now} other`]: 1, [`app language ${now} ru`]: 1,
    [`app back ${now} 0`]: 2, [`app back ${nine} 9`]: 1, [`app stay ${now} 0`]: 2, [`app stay ${nine} 1`]: 1, [`app step ${nine} two`]: 1, [`app use ${now} write`]: 2, [`app use ${now} ask`]: 1, [`app try ${now} ask`]: 1,
    [`test open ${now}`]: 1, [`test week ${now}`]: 1, [`test month ${now}`]: 1, [`test device ${now} ipad`]: 1, [`test version ${now} 1.1`]: 1, [`test system ${now} 27`]: 1, [`test language ${now} he`]: 1, [`test back ${now} 0`]: 1, [`test stay ${now} 0`]: 1,
  });
  assert.equal(state.on, false);
  passed('they add up, testers apart');

  const made = await (await post('/link')).json(), mine = cookie;
  cookie = '';
  const second = await post('/enter', { link: made.link.split('#')[1] });
  cookie = second.headers.get('Set-Cookie').split(';')[0];
  assert.equal((await post('/leave')).status, 200);
  assert.equal((await post('/link')).status, 401);
  cookie = mine;
  assert.equal((await post('/link', undefined, { Origin: 'https://elsewhere.com' })).status, 403);
  passed('a second device comes in and goes out');

  const key = privateKey.export({ type: 'pkcs8', format: 'pem' }), given = { key, id: 'ABCDE12345', issuer: '12345678-1234-1234-1234-123456789012', vendor: '87654321' };
  const other = generateKeyPairSync('ec', { namedCurve: 'P-256' }).privateKey.export({ type: 'pkcs8', format: 'pem' });
  for (const [wrong, about] of [[{ key: other }, /Not authorized/], [{ key: 'x' }, /key file/], [{ vendor: '1' }, /vendor/], [{ issuer: '' }, /issuer/]]) {
    const answer = await post('/apple', { ...given, ...wrong });
    assert.equal(answer.status, 400);
    assert.match((await answer.json()).trouble, about);
  }
  assert.equal((await post('/apple', given)).status, 200);
  ({ all, apple: state } = await numbers());
  assert.equal(state.on, true); assert.match(state.trouble, /before the first downloads/); assert.equal(state.reports, 'off');
  began = true;
  assert.equal((await post('/fetch')).status, 200);
  ({ all, apple: state } = await numbers());
  assert.equal(state.trouble, null); assert.equal(state.on, true); assert.equal(state.reports, 'off');
  // 43 days back, 22 at a time.
  for (let turn = 0; turn < 5; turn++) assert.equal((await post('/fetch')).status, 200);
  ({ all, apple: state } = await numbers());
  const three = day(3);
  assert.deepEqual(Object.fromEntries(Object.entries(all).filter(([name]) => name.startsWith('apple'))), { [`apple got ${three}`]: 9, [`apple land ${three} IL`]: 7, [`apple land ${three} US`]: 2, [`apple kind ${three} iPad`]: 7, [`apple kind ${three} iPhone`]: 2, [`apple again ${three}`]: 1, [`apple update ${three}`]: 50, [`apple sold ${three}`]: 3, [`apple got ${day(2)}`]: 12, [`apple land ${day(2)} IL`]: 12, [`apple kind ${day(2)} iPad`]: 12 });
  assert.equal(state.until, day(2));
  passed('Apple’s downloads come in, and twice doesn’t count twice');

  running = true;
  const before = fetched;
  assert((await fetch(here + '/__scheduled?cron=*')).ok);
  assert(fetched - before < 50, 'too many requests at once');
  ({ all, apple: state } = await numbers());
  assert.equal(state.trouble, null); assert.equal(state.reports, 'on');
  assert.deepEqual([all[`apple seen ${day(4)}`], all[`apple seen ${three}`], all[`apple gone ${three}`]], [30, 40, 6]);
  const stored = JSON.stringify(wrangler('d1', 'execute', 'stats', '--local', '--persist-to', folder, '--yes', '--json', '--command', 'SELECT * FROM kept'));
  assert(!stored.includes('PRIVATE') && !stored.includes(given.vendor));
  assert.equal((await post('/apple', undefined, {}, 'DELETE')).status, 200);
  assert.equal((await numbers()).apple.on, false);
  passed('page visits and deletions come in, later ones replace earlier ones, and the key is locked');
} catch (error) { console.log(log.slice(-3000)); throw error; } finally {
  try { process.kill(-server.pid); } catch { /* It is gone. */ }
  apple.close(); rmSync(folder, { recursive: true, force: true });
}
process.exit();
