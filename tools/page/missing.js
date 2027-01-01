// node missing.js <how many> [seed] [how many to show]: one sign is missing in a right text. How much of the rest suffers, and is it told? With ONLY=1 in
// the environment only the whole documents, not the small pieces.
const { chromium } = require('playwright'), fs = require('fs'), path = __dirname + '/';
const list = (file) => { const s = fs.readFileSync(path + file, 'utf8'), a = s.indexOf('const all = ['), z = s.indexOf('\n];', a); return eval(s.slice(a + 12, z + 2)); };
const swift = fs.readFileSync(path + '../../try/papers.swift', 'utf8');
const docs = [...swift.matchAll(/static let (\w+) = #"""\n([\s\S]*?)\n"""#/g)].map((m) => [m[1], m[2]]).concat(['all.tex', 'mark.tex'].map((f) => [f, fs.readFileSync(path + f, 'utf8')]), process.env.ONLY ? [] : list('pieces.js').map((x) => [x[0], x[1]]));
let seed = +process.argv[3] || 1; const random = (n) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor((seed / 2147483648) * n); };
const kinds = { '}': /(?<!\\)\}/g, '{': /(?<!\\)\{/g, 'end': /\\end\{[^}]*\}/g, '\\]': /(?<!\\)\\\]/g, '$': /(?<!\\)\$/g, 'begin': /\\begin\{[^}]*\}/g };
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 467, height: 788 } }); await p.goto('file://' + (process.env.PAGE || require('path').resolve(__dirname, '../../answers.html')));
  const look = (t) => p.evaluate(async (t) => { try { await paper('', '', t, 788); } catch (e) { return { failed: e.message.slice(0, 200) }; } const o = document.querySelector('.paper'); return { text: o.textContent.replace(/[^\p{L}\p{N}]/gu, '').length, blocks: o.querySelectorAll('p,h2,h3,h4,li,td,pre,.thm,.ln,.katex-display').length, faults: outcome().faults, tops: [...o.children].map((e) => e.tagName + ':' + e.textContent.length).join(' ').slice(0, 400) }; }, t);
  const sum = {}, bad = [];
  const each = Math.max(1, Math.round((+process.argv[2] || 300) / docs.length));
  for (const [name, text] of docs) {
    const good = await look(text);
    for (const [kind, re] of Object.entries(kinds)) {
      const at = [...text.matchAll(re)]; if (!at.length) continue;
      for (let k = 0; k < Math.min(each, at.length); k++) {
        const m = at[random(at.length)], broken = text.slice(0, m.index) + text.slice(m.index + m[0].length), r = await look(broken), s = (sum[kind] ??= { tried: 0, lost: 0, fewer: 0, untold: 0, failed: 0 });
        s.tried++;
        if (r.failed) { s.failed++; bad.push([999, name, kind, r.failed]); continue; }
        const lost = 1 - r.text / Math.max(1, good.text), fewer = 1 - r.blocks / Math.max(1, good.blocks);
        if (lost > 0.1) s.lost++; if (fewer > 0.2) s.fewer++; if (!r.faults.length) s.untold++;
        bad.push([Math.round(100 * Math.max(lost, fewer)), name, kind, JSON.stringify(text.slice(Math.max(0, m.index - 40), m.index) + '⟨' + m[0] + '⟩' + text.slice(m.index + m[0].length, m.index + 40)), `text ${good.text}→${r.text} blocks ${good.blocks}→${r.blocks}`, JSON.stringify(r.faults).slice(0, 160)]);
      }
    }
  }
  console.log(JSON.stringify(sum, null, 0));
  bad.sort((a, z) => z[0] - a[0]);
  for (const x of bad.slice(0, +process.argv[4] || 25)) console.log(x.join(' | '));
  await b.close();
})();
