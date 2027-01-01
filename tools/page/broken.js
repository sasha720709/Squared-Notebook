// The texts of pieces.js and jupyter.js, and the same broken at random: cut, doubled, mixed, with signs put in. Used by fuzz.js and engines.js.
const fs = require('fs'), path = require('path');
let seed = 1;
const random = (n) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor((seed / 2147483648) * n); };
const any = (all) => all[random(all.length)];
const P = '', T = '```';
const list = (file) => { const s = fs.readFileSync(path.join(__dirname, file), 'utf8'), b = /^const (?:all|cases) ?= ?(?=\[)/m.exec(s), a = b.index + b[0].length, z = s.indexOf('\n];', a); return eval(s.slice(a, z + 2)); };
const texts = () => list('pieces.js').map((x) => x[1]).concat(['all.tex', 'mark.tex'].map((f) => fs.readFileSync(path.join(__dirname, f), 'utf8')));
let seeds = texts();
const bits = ['\\', '{', '}', '$', '$$', '%', '&', '#', '_', '^', '~', '[', ']', '|', '*', '**', '`', '```', '```python\n', '>', '- ', '\n', '\n\n', '\\\\', '\\item ', '\\hline ', '\\(', '\\)', '\\[', '\\]', '"', "'", '<', '<b>', '</', '&amp;', '\u200f', '\u00a0', '1. ', '| a | b |\n|---|---|\n',
  '\\begin{', '\\end{', '\\begin{tabular}{|c|c|}', '\\end{tabular}', '\\begin{itemize}', '\\end{itemize}', '\\begin{enumerate}[label=(\\alph*)]', '\\begin{align*}', '\\end{align*}', '\\begin{verbatim}', '\\begin{lstlisting}[language=Python]', '\\end{lstlisting}', '\\begin{minipage}{0.5\\textwidth}', '\\begin{svg}', '</svg>', '\\begin{tcolorbox}[title=', '\\newcommand{\\x}[1]{', '\\newcommand{\\x}{\\x}', '\\x', '\\def\\y#1{#1}', '\\y', '\\textbf{', '\\frac{', '\\sqrt', '\\left(', '\\right', '\\verb|', '\\multicolumn{2}{c}{', '\\multirow{2}{*}{', '\\footnote{', '\\color{red}', '\\cellcolor{', '\\documentclass{article}', '\\begin{document}', '\\end{document}', 'שלום ', 'привет ', 'مرحبا ', '😀'];
function broken(text) {
  for (let k = 1 + random(4); k > 0; k--) {
    const at = random(text.length + 1), long = 1 + random(random(3) ? 12 : 120);
    switch (random(8)) {
      case 0: text = text.slice(0, at) + text.slice(at + long); break;
      case 1: text = text.slice(0, at) + text.slice(at, at + long).repeat(2 + random(3)) + text.slice(at + long); break;
      case 2: case 3: text = text.slice(0, at) + any(bits) + text.slice(at); break;
      case 4: text = text.slice(0, Math.max(at, 5)); break;
      case 5: { const other = any(seeds), from = random(other.length); text = text.slice(0, at) + other.slice(from, from + 80) + text.slice(at); break; }
      case 6: text = text.slice(0, at) + any(bits).repeat(1 + random(40)) + text.slice(at); break;
      case 7: text = text + (random(2) ? '\n\n' : ' ') + any(seeds); break;
    }
    if (text.length > 20000) text = text.slice(0, 20000);
  }
  return text;
}
module.exports = { texts, broken: () => broken(any(seeds)), start: (from, note) => { seed = from; seeds = note ? list('jupyter.js').map((x) => x[1]) : texts(); } };
