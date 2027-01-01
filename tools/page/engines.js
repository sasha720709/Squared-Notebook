// node engines.js > run.js: the page's own text functions and a few hundred texts in one file, which runs without a page. So the same can be
// asked of Chromium's engine (node) and of WebKit's (jsc on a Mac): they have to answer the same. See engines.sh.
const fs = require('fs'), path = require('path'), { texts, broken, start } = require('./broken.js');
const s = fs.readFileSync(process.env.PAGE || path.resolve(__dirname, '../../answers.html'), 'utf8');
const a = s.indexOf('/* Letters that run from right to left. */'), b = s.indexOf('\n', s.indexOf('\nconst tidy=') + 1);
start(21); const all = texts().concat(require('./signs.js').map((x) => x[0]), Array.from({ length: 500 }, broken));
console.log(s.slice(a, b) + `
const say = typeof print === 'function' ? print : console.log, all = ${JSON.stringify(all)};
const sum = (t) => { let h = 7; for (let i = 0; i < t.length; i++) h = (h * 31 + t.charCodeAt(i)) | 0; return h; };
const from = Date.now();
all.forEach((t, k) => { let r; faults = []; try { r = simpler(closed(bare(loose(tidy(clean(t)))))); } catch (e) { r = 'THROWS ' + e.message; } say(k + ' ' + r.length + ' ' + sum(r) + ' ' + faults.length + (r.startsWith('THROWS') ? ' ' + r : '')); });
say('TOOK ' + (Date.now() - from) + ' ms');`);
