// node long.js <sections> [folder]: how long a long document takes, and whether all of it is there.
const { chromium } = require('playwright'), fs = require('fs');
const page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
const n = +process.argv[2] || 20, R = String.raw, folder = process.argv[3] || '/tmp/long';
fs.mkdirSync(folder, { recursive: true });
const para = (k) => R`Пусть $T=(V,E)$ — полное двоичное дерево, и каждая вершина $v$ хранит число $k_v$. Докажите, что для каждого $n \ge ${k}$ верно $\sum_{i=1}^{n} i = \frac{n(n+1)}{2}$, и объясните каждый шаг своего решения так, чтобы его мог проверить другой студент. `;
let t = '';
for (let k = 1; k <= n; k++) {
  t += R`\section*{Задача ${k}}` + '\n' + para(k).repeat(4) + '\n\n' + R`\begin{align}
a_{${k}} &= \int_0^1 x^{${k}}\,dx = \frac{1}{${k + 1}} \\
b_{${k}} &= \sum_{j=0}^{${k}} \binom{${k}}{j} = 2^{${k}}
\end{align}
\begin{enumerate}[label=\alph*.]
\item ${para(k)}
\item ${para(k)}
\begin{itemize}
\item Первый случай: $n$ чётно.
\item Второй случай: $n$ нечётно.
\end{itemize}
\item Метка${k}.
\end{enumerate}
\begin{center}\begin{tabular}{|c|c|c|c|}\hline
\rowcolor{gray!20} $i$ & 1 & 2 & 3\\ \hline
$a_i$ & ${k} & ${k + 1} & ${k + 2}\\ \hline
$b_i$ & ${2 * k} & ${3 * k} & ${4 * k}\\ \hline
\end{tabular}\end{center}
\begin{lstlisting}[language=Python]
def solve_${k}(tree, limit=${k}):
    if tree is None:
        return 0
    return 1 + max(solve_${k}(tree.left), solve_${k}(tree.right))
\end{lstlisting}
` + '\n\n';
}
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 467, height: 788 }, deviceScaleFactor: 1 });
  p.on('pageerror', (e) => console.log('ERROR', e.message));
  await p.goto('file://' + page);
  const start = Date.now(), cuts = await p.evaluate(async (t) => paper('Домашняя работа', 'Кто-то', t, 788), t), took = Date.now() - start;
  const out = await p.evaluate(() => outcome()), said = await p.evaluate(() => document.body.innerText);
  console.log(`${t.length} letters, ${cuts.length} pages in ${took} ms`, JSON.stringify(out).slice(0, 300));
  let missing = 0;
  for (let k = 1; k <= n; k++) if (!said.includes(`Метка${k}.`)) missing++;
  const again = Date.now();
  for (let i = 0; i < cuts.length; i++) {
    await p.evaluate(([a, z, n, all]) => part(a, z, n, all), [cuts[i][0], cuts[i][1], i + 1, cuts.length]);
    if ([0, 1, Math.floor(cuts.length / 2), cuts.length - 1].includes(i)) await p.screenshot({ path: `${folder}/p${n}_${i + 1}.png` });
  }
  const high = cuts.map((c) => Math.round(c[1] - c[0]));
  console.log(`all pages drawn in ${Date.now() - again} ms, ${missing} marks missing, pages from ${Math.min(...high.slice(0, -1))} to ${Math.max(...high)} high`);
  await b.close();
})();
