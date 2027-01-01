// node answers.js: what an ordinary answer of the AI looks like, with formulas as ⟨…⟩, and how it comes in letter by letter.
// Money has to stay money, formulas formulas, and nothing that was shown may change its look later on.
const page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
const all = [
  ['A tea costs $5 and a cake costs $7.50.', 'A tea costs $5 and a cake costs $7.50.'],
  ['A tea costs \\$5 and a cake costs \\$7.50.', 'A tea costs $5 and a cake costs $7.50.'],
  ['It is $5-$10 a month, or $20k a year.', 'It is $5-$10 a month, or $20k a year.'],
  ['With $x = 5$ the price is $3.', 'With ⟨x = 5⟩ the price is $3.'],
  ['The price is $5, so $5x = 20$ gives $x = 4$.', 'The price is $5, so ⟨5x = 20⟩ gives ⟨x = 4⟩.'],
  ['You pay $5 for $x$ teas.', 'You pay $5 for ⟨x⟩ teas.'],
  ['$5$ and $7$ are prime, $12$ is not.', '⟨5⟩ and ⟨7⟩ are prime, ⟨12⟩ is not.'],
  ['$2^n$ grows faster than $n^2$.', '⟨2^n⟩ grows faster than ⟨n^2⟩.'],
  ['$3 \\cdot 4 = 12$ and $10 - 4$ is $6$.', '⟨3 \\cdot 4 = 12⟩ and ⟨10 - 4⟩ is ⟨6⟩.'],
  ['The set $3, 4, 5$ is a triple.', 'The set ⟨3, 4, 5⟩ is a triple.'],
  ['$7 \\bmod 3 = 1$, so the rest is $1$.', '⟨7 \\bmod 3 = 1⟩, so the rest is ⟨1⟩.'],
  ['Revenue: $\\$5 \\cdot 40 = \\$200$ a day.', 'Revenue: ⟨\\$5 \\cdot 40 = \\$200⟩ a day.'],
  ['**$5** is the price, **$x$** the amount.', '$5 is the price, ⟨x⟩ the amount.'],
  ['- costs $5\n- costs $7', 'costs $5\ncosts $7'],
  ['- **Tea:** \\$5 each\n- **Cake:** \\$7.50 each', 'Tea: $5 each\nCake: $7.50 each'],
  ['$$\\int_0^1 x^2\\,dx = \\frac13$$', '⟨\\int_0^1 x^2\\,dx = \\frac13⟩'],
  ['So \\[ a = b \\] and \\(c\\).', 'So ⟨a = b⟩ and ⟨c⟩.'],
  ['Run `echo $HOME` and `echo $PATH`.', 'Run echo $HOME and echo $PATH.'],
  ['המחיר הוא $5 והעוגה עולה $7.', 'המחיר הוא $5 והעוגה עולה $7.'],
  ['המחיר הוא \\$5, ואז $x = 3$.', 'המחיר הוא $5, ואז ⟨x = 3⟩.'],
  ['Чай стоит $5, а торт $7.50, вместе $12.50.', 'Чай стоит $5, а торт $7.50, вместе $12.50.'],
  ['The demand is $Q = 100 - 4p$ and at $5 it is $80$.', 'The demand is ⟨Q = 100 - 4p⟩ and at $5 it is ⟨80⟩.'],
  ['From $100 to $150 is $50\\%$ more.', 'From $100 to $150 is ⟨50\\%⟩ more.'],
  ['$n$ coins, $k$ of them heads.', '⟨n⟩ coins, ⟨k⟩ of them heads.'],
  ['$ x + 1 $ is odd when $ x $ is even.', '⟨x + 1⟩ is odd when ⟨x⟩ is even.'],
  ['$1$ tea, $2$ cakes and $3 for the tip.', '⟨1⟩ tea, ⟨2⟩ cakes and $3 for the tip.'],
  ['A \\ alone, and a lone $ here.', 'A \\ alone, and a lone $ here.'],
  ['$5 million was paid in 2020 and $7 million in 2021.', '$5 million was paid in 2020 and $7 million in 2021.'],
  ['$2 \\times 3$ matrices, and $2 x + 1$.', '⟨2 \\times 3⟩ matrices, and ⟨2 x + 1⟩.'],
  ['**Step 1: find $x$ and $y^2$.** Then **$2$ more**.', 'Step 1: find ⟨x⟩ and ⟨y^2⟩. Then ⟨2⟩ more.'],
  ['## Prices\n1. Tea, $5\n2. **Cake**, \\$7\n\nIn 2020\n- a\n- b', 'Prices\nTea, $5\nCake, $7\nIn 2020\na\nb'],
  ['**It costs \\$5 and $x$.**', 'It costs $5 and ⟨x⟩.'],
  ['**It costs $5 and a cake $7, so $x = 12$.**', 'It costs $5 and a cake $7, so ⟨x = 12⟩.'],
  ['The limit is $0$, not $1$. It costs $4.', 'The limit is ⟨0⟩, not ⟨1⟩. It costs $4.'],
];
module.exports = { all };
if (require.main === module) (async () => {
  const b = await require('playwright').chromium.launch(), p = await b.newPage();
  p.on('pageerror', (e) => console.log('ERROR', e.message));
  await p.goto('file://' + page);
  const wrong = await p.evaluate((all) => {
    const read = (e) => { const c = e.cloneNode(true); for (const k of c.querySelectorAll('.katex-display, .katex')) { if (!k.isConnected && !c.contains(k)) continue; const a = k.querySelector('annotation'); if (!c.contains(k)) continue; k.replaceWith('⟨' + (a ? a.textContent : '?' + k.textContent) + '⟩') }
      for (const x of c.querySelectorAll('li,p,pre')) x.append('\n'); return c.textContent.trim().replace(/\n+/g, '\n') };
    const show = (t) => { const d = document.createElement('div'); rich(d, t); return read(d) }, out = [];
    for (const [t, want] of all) {
      const now = show(t); if (now !== want) out.push('WRONG ' + t + '\n   is   ' + now + '\n   want ' + want);
      let late = 0, changed = null; const end = now.replace(/\s/g, '');
      for (let n = 1; n <= t.length; n++) { const s = show(pieces(upTo({ shown: n, text: t, waiting: true })).join('\n\n')).replace(/\s/g, ''); if (!end.startsWith(s)) changed ??= t.slice(0, n) + '  shows  ' + s;
        else if (!/[⟨]/.test(end.slice(s.length, s.length + 1)) ) { const plain = t.slice(0, n).replace(/\*\*|^- /gm, '').replace(/\s/g, '').length - s.replace(/[⟨⟩]/g, '').length; if (plain > late && !/\$|\\/.test(t.slice(Math.max(0, t.slice(0,n).lastIndexOf('$')), n).slice(1))) late = plain } }
      if (changed) out.push('CHANGES ' + changed);
      if (late > 12) out.push('LATE by ' + late + ' letters: ' + t);
    }
    return out;
  }, all);
  console.log(wrong.join('\n')); console.log(`answers: ${wrong.length} things wrong in ${all.length} texts`);
  await b.close(); process.exit(wrong.length ? 1 : 0);
})();
