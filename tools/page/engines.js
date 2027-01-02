// node engines.js > run.js: the page's own text functions and a few hundred texts in one file, which runs without a page. So the same can be
// asked of Chromium's engine (node) and of WebKit's (jsc on a Mac): they have to answer the same. See engines.sh.
const fs = require('fs'), path = require('path'), { texts, broken, start } = require('./broken.js');
const s = fs.readFileSync(process.env.PAGE || path.resolve(__dirname, '../../answers.html'), 'utf8');
const a = s.indexOf('/* Letters that run from right to left. */'), b = s.indexOf('\n', s.indexOf('\nconst tidy=') + 1);
const part = (from, to) => { const i = s.indexOf(from), j = s.indexOf(to, i + 1); if (i < 0 || j < 0) throw new Error('not there any more: ' + from + to); return s.slice(i, j) + '\n'; };
start(21); const all = texts().concat(require('./signs.js').map((x) => x[0]), Array.from({ length: 500 }, broken));
console.log(part('/* What follows a $', '\nfunction inline(') + part('/* Pieces between empty lines', '\nfunction paint(') + part('\nconst SMALL=', '\nconst langOf=') + part('\nconst langOf=', '\nfunction paper(') + s.slice(a, b) + `
const say = typeof print === 'function' ? print : console.log, all = ${JSON.stringify(all)};
const sum = (t) => { let h = 7; for (let i = 0; i < t.length; i++) h = (h * 31 + t.charCodeAt(i)) | 0; return h; };
const from = Date.now();
all.forEach((t, k) => { let r; faults = []; try { r = simpler(closed(bare(loose(tidy(clean(t)))))); } catch (e) { r = 'THROWS ' + e.message; } say(k + ' ' + r.length + ' ' + sum(r) + ' ' + faults.length + (r.startsWith('THROWS') ? ' ' + r : '')); });
// An answer that comes in letter by letter.
${JSON.stringify(require('./answers.js').all.map((x) => x[0]))}.forEach((t, k) => { let h = 7; for (let n = 1; n <= t.length; n++) h = (h * 31 + sum(upTo({ shown: n, text: t, waiting: true }))) | 0; say('answer ' + k + ' ' + h + ' ' + sum([...t.matchAll(WITHIN)].map((m) => m.join('|')).join('#'))); });
say('TOOK ' + (Date.now() - from) + ' ms');`);
