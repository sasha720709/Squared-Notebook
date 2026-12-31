// The statistics of Open Write: takes the counts that the app sends, fetches Apple's, and shows both to who may look.
//
// What the app sends carries no name and no number of a person, device or installation, and nothing of it is kept as
// it comes: every message only adds to sums (schema.sql). The app itself knows what a returning user is and says so.
//
// Kinds of sums. From the app, by the day it was used:
//   open              people who opened it. `week` and `month`: for the first time in this calendar week or month
//   device, version, system, language   the same people, by these
//   use / try         people who used a feature that day / for the first time ever
// and by the day of the first start ("born"):
//   back              name = how many days later it was opened
//   stay              name = how many weeks later it was opened, once a week
//   step              how far people got: made, two, five
// From Apple, by day: got (first downloads), again, update, land and kind (downloads by country and device),
// sold, seen (people on the store page), gone (deletions).
import page from './page.html';
import script from './page.js';
import { fetchApple, tryKey } from './apple.js';

const FEATURES = new Set(['write', 'ask', 'circle', 'talk', 'organize', 'type', 'canvas', 'board', 'pdf', 'photo', 'scan', 'paste', 'shape', 'laser', 'ruler', 'highlight',
  'search', 'reading', 'tabs', 'share', 'export', 'goodnotes', 'look', 'arrange', 'claude', 'key-claude', 'key-gemini', 'key-other', 'local', 'icloud', 'drive', 'cloud']);
const STEPS = new Set(['made', 'two', 'five']), LANGUAGES = new Set(['en', 'ru', 'he', 'ar', 'de', 'fr', 'es', 'it']);
const DAY = 86400000, YEAR = 366 * DAY;

const day = (time) => new Date(time).toISOString().slice(0, 10);
const hex = (bytes) => [...new Uint8Array(bytes)].map((one) => one.toString(16).padStart(2, '0')).join('');
const hash = async (text) => hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));
const secret = () => hex(crypto.getRandomValues(new Uint8Array(32)));
const json = (what, status = 200, headers = {}) => Response.json(what, { status, headers: { 'Cache-Control': 'no-store', ...headers } });
const empty = (status) => new Response(null, { status, headers: { 'Cache-Control': 'no-store' } });

/** What one message adds to the sums, or null if it isn't one of the app's. */
export function sums(said, now = Date.now()) {
  if (said?.v !== 1 || typeof said.day !== 'string' || !/^\d{4}-\d\d-\d\d$/.test(said.day)) return null;
  const time = Date.parse(said.day);
  // It may have been offline for a while, and its day may have begun earlier than here.
  if (!(time <= now + DAY && time > now - 32 * DAY) || day(time) !== said.day) return null;
  const list = (what, known) => (Array.isArray(what) ? [...new Set(what)].filter((one) => known.has(one)) : []);
  const fits = (what, shape) => (typeof what === 'string' && shape.test(what) ? what : 'other');
  const adds = [], add = (kind, name = '', at = said.day) => adds.push([kind, at, name]);
  const age = Number.isInteger(said.age) && said.age >= 0 && said.age < 3660 ? said.age : null;
  const born = age === null ? null : day(time - age * DAY);
  if (said.open === true) {
    add('open');
    if (said.week === true) add('week');
    if (said.month === true) add('month');
    add('device', said.device === 'iphone' ? 'iphone' : 'ipad');
    add('version', fits(said.version, /^\d{1,2}(\.\d{1,2}){1,2}$/));
    add('system', fits(said.system, /^\d{2}$/));
    add('language', LANGUAGES.has(said.language) ? said.language : 'other');
    if (born && age <= 400) add('back', String(age), born);
  }
  if (born && said.stay === true && age <= 400) add('stay', String(Math.floor(age / 7)), born);
  if (born) for (const one of list(said.steps, STEPS)) add('step', one, born);
  for (const one of list(said.use, FEATURES)) add('use', one);
  for (const one of list(said.try, FEATURES)) add('try', one);
  return adds.length ? { source: said.test === true ? 'test' : 'app', adds } : null;
}

async function count(request, env) {
  if (!request.headers.get('Content-Type')?.startsWith('application/json')) return empty(415);
  if (!(await env.COUNTS.limit({ key: request.headers.get('CF-Connecting-IP') ?? '' })).success) return empty(429);
  if (Number(request.headers.get('Content-Length') ?? 1e9) > 4000) return empty(413);
  const text = await request.text();
  if (text.length > 4000) return empty(413);
  let said;
  try { said = JSON.parse(text); } catch { return empty(400); }
  const found = sums(said);
  if (!found) return empty(400);
  const add = env.DB.prepare('INSERT INTO sums (source, kind, day, name, n) VALUES (?1, ?2, ?3, ?4, 1) ON CONFLICT DO UPDATE SET n = n + 1');
  await env.DB.batch(found.adds.map((one) => add.bind(found.source, ...one)));
  return empty(204);
}

/** The browser that asks may look. */
async function known(request, env) {
  const key = /(?:^|;\s*)__Host-stats=([0-9a-f]{64})(?:;|$)/.exec(request.headers.get('Cookie') ?? '')?.[1];
  if (!key) return null;
  const found = await hash(key);
  return (await env.DB.prepare("SELECT 1 FROM doors WHERE hash = ? AND kind = 'browser' AND until > ?").bind(found, Date.now()).first()) ? found : null;
}

/** A link that lets one browser in, once. */
async function enter(request, env) {
  if (!(await env.DOORS.limit({ key: request.headers.get('CF-Connecting-IP') ?? '' })).success) return empty(429);
  const { link } = await request.json().catch(() => ({}));
  if (typeof link !== 'string' || !/^[0-9a-f]{64}$/.test(link)) return empty(403);
  const gone = await env.DB.prepare("DELETE FROM doors WHERE hash = ? AND kind = 'link' AND until > ? RETURNING hash").bind(await hash(link), Date.now()).first();
  if (!gone) return empty(403);
  const key = secret();
  await env.DB.batch([
    env.DB.prepare("INSERT INTO doors VALUES (?, 'browser', ?)").bind(await hash(key), Date.now() + YEAR),
    env.DB.prepare('DELETE FROM doors WHERE until < ?').bind(Date.now()),
  ]);
  return json({}, 200, { 'Set-Cookie': `__Host-stats=${key}; Path=/; Max-Age=${YEAR / 1000}; HttpOnly; Secure; SameSite=Lax` });
}

async function data(url, env) {
  const from = url.searchParams.get('from') ?? '';
  if (!/^\d{4}-\d\d-\d\d$/.test(from)) return empty(400);
  const [rows, kept] = await env.DB.batch([
    env.DB.prepare('SELECT source, kind, day, name, n FROM sums WHERE day >= ?').bind(from),
    env.DB.prepare("SELECT name, value FROM kept WHERE name IN ('apple.key', 'apple.last', 'apple.trouble', 'apple.reports', 'apple.sales')"),
  ]);
  const value = Object.fromEntries(kept.results.map((one) => [one.name, one.value]));
  return json({
    rows: rows.results.map((one) => [one.source, one.kind, one.day, one.name, one.n]),
    apple: { on: 'apple.key' in value, last: value['apple.last'] ?? null, trouble: value['apple.trouble'] || null, reports: value['apple.reports'] ?? null, until: value['apple.sales'] ?? null },
  });
}

const looks = {
  'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src 'self'; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'Referrer-Policy': 'no-referrer', 'X-Content-Type-Options': 'nosniff', 'X-Robots-Tag': 'noindex', 'Cache-Control': 'no-cache', 'Strict-Transport-Security': 'max-age=31536000',
};

export default {
  async fetch(request, env) {
    const url = new URL(request.url), way = request.method + ' ' + url.pathname;
    if (way === 'POST /count') return count(request, env);
    // The page itself says nothing. The numbers come from /data.
    if (way === 'GET /') return new Response(page, { headers: { 'Content-Type': 'text/html; charset=utf-8', ...looks } });
    if (way === 'GET /page.js') return new Response(script, { headers: { 'Content-Type': 'text/javascript; charset=utf-8', ...looks } });
    if (request.method !== 'GET' && request.headers.get('Origin') !== url.origin) return empty(403);
    if (way === 'POST /enter') return enter(request, env);
    const me = await known(request, env);
    if (!me) return empty(['/data', '/link', '/leave', '/apple', '/fetch'].includes(url.pathname) ? 401 : 404);
    switch (way) {
      case 'GET /data': return data(url, env);
      case 'POST /link': {
        const link = secret();
        await env.DB.prepare("INSERT INTO doors VALUES (?, 'link', ?)").bind(await hash(link), Date.now() + DAY).run();
        return json({ link: url.origin + '/#' + link });
      }
      case 'POST /leave':
        await env.DB.prepare('DELETE FROM doors WHERE hash = ?').bind(me).run();
        return json({}, 200, { 'Set-Cookie': '__Host-stats=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax' });
      case 'POST /apple': {
        const trouble = await tryKey(env, await request.json().catch(() => ({})));
        return trouble ? json({ trouble }, 400) : json({});
      }
      case 'DELETE /apple':
        await env.DB.prepare("DELETE FROM kept WHERE name LIKE 'apple.%'").run();
        return json({});
      case 'POST /fetch': await fetchApple(env); return json({});
    }
    return empty(404);
  },

  async scheduled(_, env) { await fetchApple(env); },
};
