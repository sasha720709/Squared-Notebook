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
  ['Compare:\n\n| x | $x^2$ |\n|---|---|\n| 1 | 1 |\n| **2** | 4 |\n\nDone.', 'Compare:\nx | ⟨x^2⟩\n1 | 1\n2 | 4\nDone.'],
  ['| a | $|x|$ |\n|:-:|--|\n| `a|b` | 3 |\n| | $5 |', 'a | ⟨|x|⟩\na|b | 3\n | $5'],
  ['a | b is no table\n\nand x | y neither', 'a | b is no table\nand x | y neither'],
  ['Here *only* the sign is *not right*, but 2*3*4 = 24 and a * b.', 'Here only the sign is not right, but 2*3*4 = 24 and a * b.'],
  ['He says *look at $x$ now* and **bold *it* more**.', 'He says look at ⟨x⟩ now and bold it more.'],
  ['This is ***both***, and **this *too***. A 5* hotel.', 'This is both, and this too. A 5* hotel.'],
  // What is never closed leans until the line is over. Nobody can know before.
  ['Use **kwargs and *args.', 'Use **kwargs and *args.', true],
  ['$a*b*c$ and *d*', '⟨a*b*c⟩ and d'],
  ['So\n\\begin{align*}\na &= b \\\\\n&= c\n\\end{align*}\nfine', 'So\n⟨\\begin{align*} a &= b \\\\ &= c \\end{align*}⟩\nfine'],
  ['$$\\begin{align} a &= b \\end{align}$$', '⟨\\begin{align} a &= b \\end{align}⟩'],
  ['With \\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix} it works.', 'With ⟨\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}⟩ it works.'],
  ['One\n\n---\n\nTwo\n***\nThree', 'One\nTwo\nThree'],
  ['> **Note:** read\n> this first\n\nthen', 'Note: read\nthis first\nthen'],
  ['## **Title** here\n* first\n* second', 'Title here\nfirst\nsecond'],
  ['חשוב *מאוד* לבדוק: | כן |', 'חשוב מאוד לבדוק: | כן |'],
  ['The limit is $0$, not $1$. It costs $4.', 'The limit is ⟨0⟩, not ⟨1⟩. It costs $4.'],
  // Stars that are only stars.
  ['By (*), and contradicting (*), it holds.', 'By (*), and contradicting (*), it holds.'],
  ['From (*) and (**) follows (**), not (***) or (***).', 'From (*) and (**) follows (**), not (***) or (***).'],
  ['n**2 and m**2 are squares, 2**3 is 8, 2**n + 2**(n-1) too.', 'n**2 and m**2 are squares, 2**3 is 8, 2**n + 2**(n-1) too.'],
  ['(n+1)**2 - x[i]**2 or 10**9 + 7', '(n+1)**2 - x[i]**2 or 10**9 + 7'],
  ['**Use 2**3 here** and not 3**2.', 'Use 2**3 here and not 3**2.'],
  ['The group $(G, *)$ and (G, *) or (H, *).', 'The group ⟨(G, *)⟩ and (G, *) or (H, *).'],
  ['x^* and y^*, or x^*, y^* are best, C* and D*.', 'x^* and y^*, or x^*, y^* are best, C* and D*.'],
  ['int *p, *q; f(*args), g(*args) and h(**a), k(**b) is **bold**.', 'int *p, *q; f(*args), g(*args) and h(**a), k(**b) is bold.', true],
  ['2 ** 3 ** 4 and 2 * 3 * 4', '2 ** 3 ** 4 and 2 * 3 * 4'],
  ['**(a)** first, **[1]** second, **,** third', '(a) first, [1] second, , third'],
  ['Um**satz**steuer, **Step 3**: do it. **O(n)** is best.', 'Umsatzsteuer, Step 3: do it. O(n) is best.'],
  ['ה**סימן** שגוי, וה*סימן* גם.', 'הסימן שגוי, והסימן גם.'],
  ['**Use `a**b` and `*c`** or `x**y` and *`z*2`*.', 'Use a**b and *c or x**y and z*2.'],
  ['f(x)*g(x)*(h) and (a)*b*(c)', 'f(x)*g(x)*(h) and (a)*b*(c)'],
  ['The matrix $\\begin{psmallmatrix}1&0\\\\0&1\\end{psmallmatrix}$ is small', 'The matrix ⟨\\left(\\begin{smallmatrix}1&0\\\\0&1\\end{smallmatrix}\\right)⟩ is small'],
  ['So $\\qty{9.81}{\\meter\\per\\second\\squared}$ and $\\mathbbm{1}_A$', 'So ⟨{9.81\\,\\mathrm{m\\,s^{-2}}}⟩ and ⟨\\mathbbm{1}_A⟩'],
  ['Burn $\\ce{2H2 + O2 -> 2H2O}$', 'Burn ⟨{\\mathrm{2\\,H_{2} + O_{2}\\;\\xrightarrow{\\quad}\\;2\\,H_{2}O}}⟩'],
  ['See [the book](https://a.org/b_(c)) and [1, 2], f[3](x), [ok].', 'See the book and [1, 2], f[3](x), [ok].'],
  ['It is ~~not~~ true, about ~5 and a~b, ~~~ or ~~ there.', 'It is not true, about ~5 and a~b, ~~~ or ~~ there.'],
  ['H<sub>2</sub>O, x<sup>2</sup>, a<b and b>c, <i>wet</i> &amp; cold<br>next, a & b &c.', 'H2O, x2, a<b and b>c, wet & coldnext, a & b &c.'],
  ['1. First\n   - inside **bold**\n   - more\n     words of it\n2. Second\n10. Ten', 'First\ninside bold\nmore\nwords of it\nSecond\nTen'],
  ['- [x] done\n- [ ] not yet\n- [1] is a source', 'done\nnot yet\n[1] is a source'],
  ['1. So\n   $$x=1$$\n   and on.\n2. Then', 'So\n⟨x=1⟩\nand on.\nThen'],
  ['- a\n    - b\n        - c\n- d\n\n    - e after a gap', 'a\nb\nc\nd\ne after a gap'],
  ['| a | b |\n|---|---|\n| x<br>y | [z](https://a.b) |', 'a | b\nxy | z'],
  ['So:\n\n```c++\nint x = 1;\n  x++;\n```\n\nand on.', 'So:\nint x = 1;\n  x++;\nand on.'],
  ['1. Code:\n\n   ```python\n   def f(n):\n       return n\n   ```\n\n2. Done, ```x = 1``` too.', 'Code:\ndef f(n):\n    return n\nDone, \nx = 1\n too.'],
];
module.exports = { all };
if (require.main === module) (async () => {
  const b = await require('playwright').chromium.launch(), p = await b.newPage();
  p.on('pageerror', (e) => console.log('ERROR', e.message));
  await p.goto('file://' + page);
  const wrong = await p.evaluate((all) => {
    const read = (e) => { const c = e.cloneNode(true); for (const k of c.querySelectorAll('.katex-display, .katex')) { if (!k.isConnected && !c.contains(k)) continue; const a = k.querySelector('annotation'); if (!c.contains(k)) continue; k.replaceWith('⟨' + (a ? a.textContent : '?' + k.textContent) + '⟩') }
      for (const x of c.querySelectorAll('td:not(:last-child)')) x.append(' | ');
      for (const x of c.querySelectorAll('li > ul, li > ol, li > div')) x.prepend('\n');
      for (const x of c.querySelectorAll('li,p,pre,tr')) x.append('\n'); return c.textContent.trim().replace(/\n+/g, '\n') };
    const show = (t) => { const d = document.createElement('div'); rich(d, t); return read(d) }, out = [];
    for (const [t, want, open] of all) {
      const now = show(t); if (now !== want) out.push('WRONG ' + t + '\n   is   ' + now + '\n   want ' + want);
      let late = 0, changed = null; const end = now.replace(/\s/g, '');
      for (let n = 1; n <= t.length; n++) { const s = show(pieces(upTo({ shown: n, text: t, waiting: true })).join('\n\n')).replace(/\s/g, ''); if (!end.startsWith(s)) changed ??= t.slice(0, n) + '  shows  ' + s;
        else if (!/[⟨]/.test(end.slice(s.length, s.length + 1)) ) { const plain = t.slice(0, n).replace(/\[[^\]]*\]?\(?(?:https?:[^\s]*)?$|\]\(https?:[^\s]*|<\/?[a-z]*>?|&[a-z]*;?|\*\*|^- /gm, '').replace(/\s/g, '').length - s.replace(/[⟨⟩]/g, '').length; if (plain > late && !/\$|\\/.test(t.slice(Math.max(0, t.slice(0,n).lastIndexOf('$')), n).slice(1))) late = plain } }
      if (changed && !open) out.push('CHANGES ' + changed);
      // A table waits for its second line, and a formula for its end.
      if (late > 12 && !/```|\|:?-|\]\(https|\\begin|\\qty|\\ce/.test(t)) out.push('LATE by ' + late + ' letters: ' + t);
    }
    // Code runs from left to right, also in the middle of a Hebrew line.
    const d = document.createElement('div'); d.style.width = '400px'; log.append(d); rich(d, 'הפלט הוא `[3. 5.]` וגם `f(x)` כאן');
    for (const c of d.querySelectorAll('code')) { const at = (n) => { const r = document.createRange(); r.setStart(c.firstChild, n); r.setEnd(c.firstChild, n + 1); return r.getBoundingClientRect().left }, all = [...c.textContent].map((_, n) => at(n)); if (all.some((x, n) => n && x < all[n - 1])) out.push('CODE runs the wrong way: ' + c.textContent) }
    d.remove();
    return out;
  }, all);
  console.log(wrong.join('\n')); console.log(`answers: ${wrong.length} things wrong in ${all.length} texts`);
  await b.close(); process.exit(wrong.length ? 1 : 0);
})();
