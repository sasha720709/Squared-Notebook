// node signs.js: sentences where a } or a $ is missing, or a $ is money. A single text has to stay as it is; of two, the second has to come out.
const R = String.raw;
const all = [
  // right ones
  [R`Let $x$ be a number, and $y = \text{ if $n$ is even}$ too.`], [R`$a \text{ for $x$ and $y$ } b$ end`], [R`$ x $ and $ y $ with spaces`], [R`$x$$y$ side by side`], [R`$$x$$ and $$y$$`], [R`$$
x = 1

+ 2
$$
Text.`], [R`It costs \$5 and \$7.`], [R`$\$5$ is money in a formula.`], [R`\(x\) and \(y_{i}\).`], [R`Let $x
+ y$ go on over the line.`], [R`\begin{tabular}{|c|c|} $a$ & $b$ \\ $c_{1}$ & \textbf{d} \\ \end{tabular}`],
  [R`\newcommand{\bea}{\begin{eqnarray}} \newcommand{\eea}{\end{eqnarray}} \bea a &=& b \eea`], [R`\newenvironment{q}{\begin{quote}\textbf{Q:}}{\end{quote}} \begin{q} x \end{q}`], [R`{\large Big

still big} and small.`], [R`\begin{lstlisting}
if (a) { b = "$x"; \n
\end{lstlisting} After.`], [R`\verb|{| and \verb+$+ and \lstinline!}! end`], [R`\[ \left\{ x \right. \] and $\{1\}$ and \{`], [R`$\begin{pmatrix} a & b \\ c & d \end{pmatrix}$ in a line`], [R`\[ f(x) = \begin{cases} 1 & \text{if $x$ is even} \\ 0 & \text{otherwise} \end{cases} \]`],
  [R`\item[$\checkmark$] done \item[$\times$] not`], [R`\footnote{First.

Second.} and on`], [R`\begin{align*} a &= b \\[4pt] c &= d \end{align*}`], [R`$5x + 3$ and $2$ and $3 \cdot 4$.`], [R`$1$ to $2$, $1$-$2$.`], [R`\textcolor{red}{$x$} \boxed{$y$} $\boxed{z}$`], [R`$\overline{\text{$a$ or $b$}}$`], [R`\url{http://a.b/$x} $y$`], [R`$100 \text{ items}$ and $100 \% $`], [R`$$a=b$$

Text with $x$.

$$c=d$$`], [R`\begin{svg}<svg viewBox="0 0 9 9"><text>$x$ { </text></svg>\end{svg} $y$`],
  [R`$\sum_{\substack{i < j \\ j < k}} x_{ij}$ and $a$ end`], [R`$\text{a & b}$ no`], [R`\newenvironment{sol}{\proof}{\endproof} \begin{sol} x \end{sol}`], [R`\begin{tabular}{c} \shortstack{$a$ \\ $b$} \\ $\displaystyle\sum_{\substack{i\\j}}$ & $c$ \end{tabular}`], [R`\resizebox{\textwidth}{!}{\begin{tabular}{cc} $a$ & {\small b} \\ \end{tabular}}`], [R`{\small
\begin{verbatim}
{ $ } %
\end{verbatim}
}`], [R`\section*{A $x$} \subsection*{B}`], [R`\begin{theorem}[Of $x$] Let $y$. \end{theorem}`], [R`\textbf{(a)} $x\in\{1,2\}$, $\left\{a\right\}$`], [R`\def\x#1{$#1$} \x{a} \newcommand{\y}[2]{\frac{#1}{#2}} $\y{1}{2}$`],
  [R`$\begin{dcases} a & b \\ c & d \end{dcases}$ and $x$`], [R`$A = \begin{pmatrix*}[r] 1 & 2 \\ 3 & 4 \end{pmatrix*}$, $b$`], [R`$\begin{tabular}{c} a \\ b \end{tabular}$ and $x$`], [R`$\left\{\begin{array}{ll} 1 & \text{if $x$} \\ 0 & \text{else} \end{array}\right.$ end`],
  [R`Let $A = \begin{pmatrix}1 & 2 \\ 3 & 4\end{pmatrix} be and $x$ too`, R`Let $A = \begin{pmatrix}1 & 2 \\ 3 & 4\end{pmatrix}$ be and $x$ too`], [R`\begin{align} \frac{a \end{align*}`, R`\begin{align} \frac{a }\end{align}`], [R`Costs $3 \begin{itemize} \item $x$ \end{itemize}`, R`Costs \$3 \begin{itemize} \item $x$ \end{itemize}`],
  // money
  [R`It costs $5 and $7.`, R`It costs \$5 and \$7.`], [R`It costs $5.`, R`It costs \$5.`], [R`Price is $20 per unit, where $q$ is the quantity and $30 is fixed.`, R`Price is \$20 per unit, where $q$ is the quantity and \$30 is fixed.`], [R`A range of $5-$10 or $1,000-$2,000.`, R`A range of \$5-\$10 or \$1,000-\$2,000.`], [R`\begin{tabular}{ll} Tea & $5 \\ Cake & $7.50 \\ \end{tabular}`, R`\begin{tabular}{ll} Tea & \$5 \\ Cake & \$7.50 \\ \end{tabular}`], [R`מחיר של $5 לכל יחידה, ו-$x$ יחידות.`, R`מחיר של \$5 לכל יחידה, ו-$x$ יחידות.`], [R`Costs $5M, then $3.5 million, and $x$.`, R`Costs \$5M, then \$3.5 million, and $x$.`],
  // missing ones
  [R`Let $G=(V,E) be a graph and $x$ a node.`, R`Let $G=(V,E)$ be a graph and $x$ a node.`], [R`Let G=(V,E)$ be a graph and $x$ a node.`, R`Let $G=(V,E)$ be a graph and $x$ a node.`], [R`If $x + y = 5, then $y$ and $z$ hold.`, R`If $x + y = 5$, then $y$ and $z$ hold.`], [R`First $x.

Second $y$.`, R`First $x$.

Second $y$.`], [R`\textbf{Let x$ be} fine`, R`\textbf{Let $x$ be} fine`], [R`for k_v \le k_u$ always`, R`for $k_v \le k_u$ always`], [R`(with $k)`, R`(with $k$)`], [R`$x_{i$ and $y$`, R`$x_{i}$ and $y$`], [R`\textbf{where $x_{i$ holds} and on`, R`\textbf{where $x_{i}$ holds} and on`], [R`$\frac{a}{b$ text`, R`$\frac{a}{b}$ text`], [R`\[ \frac{a}{b \] text`, R`\[ \frac{a}{b }\] text`], [R`\begin{align*} \frac{a}{b & = c \\ d & = e \end{align*}`, R`\begin{align*} \frac{a}{b }& = c \\ d & = e \end{align*}`],
  [R`\[ a = b

Text with \[ c = d \] in it.`, R`\[ a = b\]

Text with \[ c = d \] in it.`], [R`$$a = b

Text, more text $x$.

$$c = d$$`, R`$$a = b$$

Text, more text $x$.

$$c = d$$`], [R`\begin{align} a \end{align*}`, R`\begin{align} a \end{align}`], [R`\begin{center} a \end{center} b \end{center}`, R`\begin{center} a \end{center} b `], [R`\begin{itemize} \item \textbf{a \item b \end{itemize} c`, R`\begin{itemize} \item \textbf{a \item b }\end{itemize} c`],
  [R`\begin{itemize}
\item \textbf{a
\item b
\end{itemize} c`, R`\begin{itemize}
\item \textbf{a}
\item b
\end{itemize} c`], [R`a = b \] text`, R`a = b  text`], [R`One \textbf{a and \emph{b.

Next`, R`One \textbf{a and \emph{b.}}

Next`], [R`\begin{tabular}{|c|c| \hline a & b \\ \end{tabular}`, R`\begin{tabular}{|c|c|} \hline a & b \\ \end{tabular}`], [R`\begin{tabular}{|p{2cm}|>{\centering}m{1cm}|
\hline a & b \\ \end{tabular}`, R`\begin{tabular}{|p{2cm}|>{\centering}m{1cm}|}
\hline a & b \\ \end{tabular}`],
];
module.exports = all;
if (require.main === module) (async () => {
  const { chromium } = require('playwright'), page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
  const b = await chromium.launch(), p = await b.newPage(); await p.goto('file://' + page);
  let wrong = 0;
  for (const [text, want] of all) {
    const [got, told] = await p.evaluate((t) => { faults = []; return [closed(t), faults]; }, text);
    if (got !== (want ?? text)) { wrong++; console.log('GIVEN ', JSON.stringify(text), '\n  GOT ', JSON.stringify(got), want ? '\n  WANT ' + JSON.stringify(want) : '\n  (should stay)', '\n  ', JSON.stringify(told)); }
    else if (want === undefined && told.length) { wrong++; console.log('TOLD', JSON.stringify(text), JSON.stringify(told)); }
  }
  console.log(wrong, 'of', all.length, 'wrong');
  await b.close();
})();
