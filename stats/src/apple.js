// Apple's own numbers: downloads by day from the sales reports, and from the analytics reports how many people saw the
// page in the store and how many deleted the app. The key needs the role "Sales and Reports" and can't change anything.
const DAY = 86400000, day = (time) => new Date(time).toISOString().slice(0, 10);
const text = new TextEncoder();
const base = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const plain = (coded) => Uint8Array.from(atob(coded), (one) => one.charCodeAt(0));

class Refused extends Error { constructor(status, words) { super(words); this.status = status; } }

// MARK: The key

const lock = (env) => crypto.subtle.importKey('raw', Uint8Array.from(env.LOCK.match(/../g), (two) => parseInt(two, 16)), 'AES-GCM', false, ['encrypt', 'decrypt']);

async function pass({ key, id, issuer }) {
  const now = Math.floor(Date.now() / 1000), part = (what) => base(text.encode(JSON.stringify(what)));
  const pem = plain(key.replace(/-----[^-]+-----|\s/g, ''));
  const signer = await crypto.subtle.importKey('pkcs8', pem, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const said = part({ alg: 'ES256', kid: id, typ: 'JWT' }) + '.' + part({ iss: issuer, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' });
  return said + '.' + base(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, signer, text.encode(said)));
}

/** Apple calls a right vendor number invalid as long as the account has never had a download (a made-up one gets 500). */
const early = (error) => error instanceof Refused && error.status === 400 && /vendor number/i.test(error.message);
const WAITS = 'Apple doesn’t take the vendor number yet. That is usual before the first downloads. This page asks again three times a day.';

/** Takes the key if it works. Otherwise it says what is wrong with it. */
export async function tryKey(env, said) {
  const given = {};
  for (const [name, shape, what] of [['key', /^-----BEGIN PRIVATE KEY-----[\sA-Za-z0-9+/=]+-----END PRIVATE KEY-----\s*$/, 'The key file doesn’t look right. It ends in .p8.'],
    ['id', /^[A-Z0-9]{8,14}$/, 'The key ID doesn’t look right.'], ['issuer', /^[0-9a-f-]{36}$/i, 'The issuer ID doesn’t look right.'], ['vendor', /^\d{6,12}$/, 'The vendor number doesn’t look right.']]) {
    given[name] = String(said?.[name] ?? '').trim();
    if (!shape.test(given[name]) || given[name].length > 2000) return what;
  }
  try {
    const token = await pass(given);
    try { await sales(env, given, token, day(Date.now() - 2 * DAY)); } catch (error) {
      // The key itself may be right all the same: then the number has to wait for the first download.
      if (!early(error)) throw error;
      await ask(env, token, '/v1/apps?limit=1');
    }
  } catch (error) {
    return error instanceof Refused ? 'Apple said no: ' + error.message : 'The key file can’t be read.';
  }
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const closed = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await lock(env), text.encode(JSON.stringify(given)));
  await keep(env, { 'apple.key': btoa(String.fromCharCode(...iv, ...new Uint8Array(closed))), 'apple.trouble': '' });
  await fetchApple(env);
  return null;
}

const keep = (env, what) => env.DB.batch(Object.entries(what).map(([name, value]) => env.DB.prepare('INSERT INTO kept VALUES (?1, ?2) ON CONFLICT DO UPDATE SET value = ?2').bind(name, value)));
const kept = async (env, name) => (await env.DB.prepare('SELECT value FROM kept WHERE name = ?').bind(name).first('value')) ?? null;

// MARK: Fetching

/** Everything that is new. The free plan allows 50 requests to elsewhere at a time, so a long gap closes in several goes. */
export async function fetchApple(env) {
  const locked = await kept(env, 'apple.key');
  if (!locked) return;
  const troubles = [];
  try {
    const bytes = plain(locked);
    const key = JSON.parse(new TextDecoder().decode(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: bytes.slice(0, 12) }, await lock(env), bytes.slice(12))));
    const token = await pass(key);
    try { await fetchSales(env, key, token); } catch (error) { troubles.push(early(error) ? WAITS : 'Downloads: ' + error.message); }
    try { await fetchReports(env, token); } catch (error) { troubles.push('Store page and deletions: ' + error.message); }
  } catch (error) { troubles.push(error.message); }
  await keep(env, { 'apple.trouble': troubles.join(' '), ...(troubles.length ? {} : { 'apple.last': new Date().toISOString() }) });
}

/** Apple wants to be told which kind of answer is meant, and says 406 to one that it doesn't know for this address. */
const KINDS = ['application/json'], PACKED = ['application/a-gzip, application/json', 'application/a-gzip', '*/*'];

async function ask(env, token, path, kinds = KINDS) {
  let answer;
  for (const Accept of kinds) {
    answer = await fetch(path.startsWith('http') ? path : env.APPLE + path, { headers: { Authorization: 'Bearer ' + token, Accept } });
    if (answer.ok) return answer;
    if (answer.status !== 406) break;
  }
  let words = '';
  try { const error = (await answer.json()).errors[0]; words = error.detail || error.title; } catch { /* It isn't JSON. */ }
  throw new Refused(answer.status, words || 'error ' + answer.status);
}

/** The lines of a packed table, each by the names in its first line. */
async function table(answer) {
  const lines = (await new Response(answer.body.pipeThrough(new DecompressionStream('gzip'))).text()).split(/\r?\n/).filter(Boolean);
  const names = (lines.shift() ?? '').split('\t').map((one) => one.trim());
  return lines.map((line) => { const parts = line.split('\t'); return Object.fromEntries(names.map((name, at) => [name, (parts[at] ?? '').trim()])); });
}

/** One day of the sales report, or null if Apple has none for it (yet). */
async function sales(env, key, token, date) {
  const query = new URLSearchParams({ 'filter[frequency]': 'DAILY', 'filter[reportType]': 'SALES', 'filter[reportSubType]': 'SUMMARY', 'filter[version]': '1_0', 'filter[vendorNumber]': key.vendor, 'filter[reportDate]': date });
  try { return await table(await ask(env, token, '/v1/salesReports?' + query, PACKED)); } catch (error) {
    if (error instanceof Refused && error.status === 404) return null;
    throw error;
  }
}

/** What a day's sales report adds up to. */
export function downloads(lines) {
  const all = {}, add = (kind, name, n) => { const id = kind + '\t' + name; all[id] = (all[id] ?? 0) + n; };
  for (const line of lines) {
    const type = line['Product Type Identifier'], n = Number(line.Units);
    if (!type || !Number.isFinite(n) || !n) continue;
    // 1 the app, 3 once more, 7 an update; F and T are for iPhone and iPad together, or iPad only. IA is bought inside it.
    if (/^(1|1F|1T|F1)$/.test(type)) { add('got', '', n); add('land', line['Country Code'] || '?', n); add('kind', line.Device || '?', n); }
    else if (/^(3|3F|3T|F3)$/.test(type)) add('again', '', n);
    else if (/^(7|7F|7T|F7)$/.test(type)) add('update', '', n);
    else if (/^(IA|FI)/.test(type)) add('sold', '', n);
  }
  return Object.entries(all).map(([id, n]) => [...id.split('\t'), n]);
}

const put = (env, date, adds, kinds) => [
  env.DB.prepare(`DELETE FROM sums WHERE source = 'apple' AND day = ? AND kind IN (${kinds.map((one) => `'${one}'`)})`).bind(date),
  ...adds.map(([kind, name, n]) => env.DB.prepare("INSERT INTO sums VALUES ('apple', ?, ?, ?, ?)").bind(kind, date, name, Math.round(n))),
];

async function fetchSales(env, key, token) {
  const today = Date.parse(day(Date.now())), done = await kept(env, 'apple.sales');
  // The last days once more: Apple corrects them, and one without a report may still get it.
  let from = Math.max(today - 43 * DAY, done ? Date.parse(done) - 2 * DAY : 0);
  for (let turn = 0; from < today && turn < 22; turn++, from += DAY) {
    const date = day(from), lines = await sales(env, key, token, date);
    const work = lines ? put(env, date, downloads(lines), ['got', 'again', 'update', 'land', 'kind', 'sold']) : [];
    // A day of which nothing is known yet is asked for again, for three days.
    if (lines || from < today - 3 * DAY) work.push(env.DB.prepare("INSERT INTO kept VALUES ('apple.sales', ?1) ON CONFLICT DO UPDATE SET value = max(value, ?1)").bind(date));
    if (work.length) await env.DB.batch(work);
  }
}

/** What a report says for each day that is in it. */
const REPORTS = {
  'App Store Discovery and Engagement Standard': ['seen', (line) => (line.Event === 'Page view' ? Number(line['Unique Counts']) : 0)],
  'App Store Installation and Deletion Standard': ['gone', (line) => (line.Event === 'Delete' ? Number(line.Counts) : 0)],
};
/** Apple's own pages call the second one by both names. */
const same = (name) => name.replace('Installations and Deletions', 'Installation and Deletion');

export function daily(lines, value) {
  const all = {};
  for (const line of lines) if (/^\d{4}-\d\d-\d\d$/.test(line.Date)) all[line.Date] = (all[line.Date] ?? 0) + (value(line) || 0);
  return all;
}

async function fetchReports(env, token) {
  const list = async (path) => (await (await ask(env, token, path)).json()).data ?? [];
  let app = await kept(env, 'apple.app');
  if (!app) {
    app = (await list('/v1/apps?limit=1&fields[apps]=bundleId&filter[bundleId]=' + env.BUNDLE))[0]?.id;
    if (!app) throw new Error('Apple doesn’t show the app to this key.');
    await keep(env, { 'apple.app': app });
  }
  const running = (await list(`/v1/apps/${app}/analyticsReportRequests?filter[accessType]=ONGOING`)).find((one) => !one.attributes?.stoppedDueToInactivity);
  // Only a key of an admin can ask Apple to begin with them.
  await keep(env, { 'apple.reports': running ? 'on' : 'off' });
  if (!running) return;
  const seen = new Set(JSON.parse((await kept(env, 'apple.instances')) ?? '[]'));
  const reports = (await list(`/v1/analyticsReportRequests/${running.id}/reports?limit=200`)).filter((one) => same(one.attributes.name) in REPORTS);
  for (const report of reports) {
    const [kind, value] = REPORTS[same(report.attributes.name)];
    const fresh = (await list(`/v1/analyticsReports/${report.id}/instances?limit=200&filter[granularity]=DAILY`)).filter((one) => !seen.has(one.id))
      .sort((a, b) => (a.attributes.processingDate < b.attributes.processingDate ? -1 : 1));
    // Later ones replace what earlier ones said about a day.
    for (const one of fresh.slice(0, 4)) {
      const lines = [];
      for (const segment of (await list(`/v1/analyticsReportInstances/${one.id}/segments`)).slice(0, 3)) {
        // The address is signed already, and Apple's key has no business there.
        const answer = await fetch(segment.attributes.url);
        if (!answer.ok) throw new Refused(answer.status, 'error ' + answer.status);
        lines.push(...(await table(answer)));
      }
      const work = Object.entries(daily(lines, value)).flatMap(([date, n]) => put(env, date, n ? [[kind, '', n]] : [], [kind]));
      seen.add(one.id);
      await env.DB.batch([...work, env.DB.prepare("INSERT INTO kept VALUES ('apple.instances', ?1) ON CONFLICT DO UPDATE SET value = ?1").bind(JSON.stringify([...seen].slice(-300)))]);
    }
  }
}
