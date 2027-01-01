// Pieces of LaTeX and of what isn't quite LaTeX, each with what has to come out: the words, how many of which elements,
// and whether something is told as missing. `node pieces.js [part of a name]`
const { chromium } = require('playwright');
const page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
const all = [
  ['comments', '\\begin{tabular}{cc}%\na & b \\\\ % first\nc & d\n\\end{tabular}% end\n\nText % note {x}\nmore', /^a\tb \/ c\td \/ Text more$/, { td: 4 }],
  ['a whole line of comment', 'one\n% two \\begin{itemize}\nthree', /^one three$/],
  ['percent after a number', 'Worth 50% of the points, and 5\\% more. By 20%\nof it.', /^Worth 50% of the points, and 5% more. By 20% of it.$/],
  ['percent in braces', '\\textbf{x % 2} and \\texttt{a % b} end', /^x % 2 and a % b end$/],
  ['percent in a formula', 'Let $x % 2 = 0$ hold', /^Let ⟦x \\% 2 = 0⟧ hold$/],
  ['percent in an address', '\\url{https://he.wikipedia.org/wiki/%D7%90} and \\href{https://a.b/%20c}{there}', /^https:\/\/he.wikipedia.org\/wiki\/%D7%90 and there$/],
  ['verb', '\\verb|x % 2 == 0|, \\verb*+a%b+, \\lstinline{d = {1: 2} % 3}, \\mintinline{python}|y % 2| end', /^x % 2 == 0, a%b, d = \{1: 2\} % 3, y % 2 end$/, { code: 4 }],
  ['new lines', 'Question 1 \\\\ [5 pts] one \\\\[6pt] two \\\\* three \\\\*[2mm] four \\\\ [a] five', /^Question 1 \/ \[5 pts\] one \/ two \/ three \/ four \/ \[a\] five$/],
  ['new lines in a table', '\\begin{tabular}{cc} a & b \\\\[4pt] [5 pts] & c \\\\* d & e \\end{tabular}', /^a\tb \/ \[5 pts\]\tc \/ d\te$/],
  ['one line that begins with a minus', 'So:\n\n- 5 is less.\n\nEnd', /^So: \/ - 5 is less. \/ End$/, { li: 0 }],
  ['formulas below each other', '\\begin{align*}\nx &= 1 \\\\\n- 2 &= y \\\\\n- 3 &= z\n\\end{align*}', /align\*/, { li: 0 }],
  ['bullets', 'There are:\n- one **bold**\n- two $x_1$\n  that goes on\n- three\n\nAfter', /^There are: \/ •one bold \/ •two ⟦x_1⟧ that goes on \/ •three \/ After$/, { li: 3 }],
  ['bullets in bullets', '- one\n  - a\n  - b\n- two\n    1. x\n    2. y', /^•one \/ –a \/ –b \/ •two \/ .*x \/ .*y$/, { li: 6, ol: 1 }],
  ['loose bullets', '* one\n\n* two\n\n  still two\n\n* three', /^•one \/ •two \/ still two \/ •three$/, { li: 3 }],
  ['numbers', '**Steps:**\n1. a\n2. b\n3. c\n\nand\n\n3) x\n4) y', /^Steps: \/ 1\.a \/ 2\.b \/ 3\.c \/ and \/ 3\.x \/ 4\.y$/, { ol: 2, li: 5 }],
  ['numbers that are none', '1. a\n5. b\n\nIn 1999.\n2024. год', /^1\. a 5\. b \/ In 1999\. 2024\. год$/, { li: 0 }],
  ['headings', '# One\n## Two **x**\n### Three ###\n#hash and C# too', /^One \/ Two x \/ Three \/ #hash and C# too$/, { h3: 1, h4: 2 }],
  ['a table of Markdown', 'See:\n\n| Input | $f(x)$ | 50% |\n|:------|:----:|---:|\n| a_1 | **yes** | 3 & 4 |\n| `b` |  | ✓ |\n\nEnd', /^See: \/ Input\t⟦f\(x\)⟧\t50% \/ a_1\tyes\t3 & 4 \/ b\t\t✓ \/ End$/, { td: 9 }],
  ['code of Markdown', 'Run `a_b{1} \\n $5` now:\n\n```python\ndef f(x):\n    return x**2 % 3  # 5% `q`\n```\n\nand ``quoted\'\' text', /^Run a_b\{1\} \\n \$5 now: \/ def f\(x\): \/ return x\*\*2 % 3 {2}# 5% `q` \/ and “quoted” text$/, { pre: 1, code: 1 }],
  ['powers', 'x**2 + y**2 = z**2 and \\texttt{2**3**4} and **bold**, **bold**.', /^x\*\*2 \+ y\*\*2 = z\*\*2 and 2\*\*3\*\*4 and bold, bold\.$/, { b: 2 }],
  ['stars that are only stars', 'By (**) it is (**), not (*) or (*). ה**סימן** שגוי.', /^By \(\*\*\) it is \(\*\*\), not \(\*\) or \(\*\)\. הסימן שגוי\.$/, { b: 1 }],
  ['bold Hebrew and Russian', '**שאלה 1:** חשבו את $x$.\n\n**Вопрос 1.** Найдите', /^שאלה 1: חשבו את ⟦x⟧\. \/ Вопрос 1\. Найдите$/, { b: 2 }],
  ['a box', '\\fbox{\\begin{minipage}{0.9\\textwidth} First.\n\n\\begin{itemize}\\item a\\end{itemize}\\end{minipage}} After', /^First\. \/ •a \/ After$/, { '.box': 1, li: 1 }],
  ['a box with parbox', 'Before\n\n\\noindent\\fbox{%\n\\parbox{\\dimexpr\\linewidth-2\\fboxsep}{%\nInside \\textbf{it}.%\n}%\n}\n\nAfter', /^Before \/ Inside it\. \/ After$/, { '.box': 1 }],
  ['a coloured box', '\\fcolorbox{red!50}{yellow!20}{\\parbox[t]{5cm}{One}} \\colorbox[HTML]{FFEECC}{\\begin{minipage}{\\linewidth}Two\\end{minipage}}', /^One \/ Two$/, { '.box': 2 }],
  ['a small box', 'The answer is \\fbox{42} or \\framebox[2cm][c]{43}, \\colorbox{yellow}{this}.', /^The answer is 42 or 43, this\.$/, { '.bx': 3 }],
  ['parbox in a table', '\\begin{tabular}{|c|c|}\\hline \\parbox{3cm}{one\\\\two} & \\makebox[1cm][l]{x} \\\\ \\hline\\end{tabular}', /^one \/ two\tx$/, { td: 2 }],
  ['numbers of formulas', '\\begin{equation}\\label{a} x=1 \\end{equation}\n\\begin{align} y&=2 \\label{b}\\\\ z&=3 \\nonumber\\\\ w&=4 \\label{c}\\end{align}\nBy \\eqref{b}, \\ref{c} and \\eqref{a}.', /By \(2\), 3 and \(1\)\.$/],
  ['numbers that nobody asks for', '\\begin{equation}\\label{a} x=1 \\end{equation}', /^⟦\\begin\{equation\} x=1 \\end\{equation\}⟧$/],
  ['a label without a number', 'See Figure~\\ref{fig:a}.', /^See Figure ?\.$/, {}, /nothing with this label/],
  ['marks', '\\begin{tabular}{cc} a & \\ding{51}\\\\ \\Xhline{2pt} b & \\ding{55}\\\\ \\hhline{==} c & \\ding{172}\\ding{183}\\end{tabular}', /^a\t✓ \/ b\t✗ \/ c\t①❷$/, { td: 6 }],
  ['a preamble', '\\documentclass[12pt]{article}\n\\usepackage{amsmath}\n\\newcommand{\\R}{\\mathbb{R}}\n\\title{Homework 4}\n\\author{A B}\n\\begin{document}\n\\maketitle\nLet $x\\in\\R$.\n\\end{document}', /^Homework 4 \/ A B \/ Let ⟦x\\in\\R⟧\.$/, { h2: 1 }],
  ['single quotes', "The word `cat' and don't, it's `x+1'.", /^The word ‘cat’ and don’t, it’s ‘x\+1’\.$/],
  ['geresh', "סעיף א' וסעיף ב' של ש\"ב", /^סעיף א' וסעיף ב' של ש"ב$/],
  ['shifts', '\\texttt{cout << x >> y} and a << b >> c, <<Да>>', /^cout << x >> y and a << b >> c, «Да»$/],
  ['a run in heading', '\\paragraph{Hint.} Use it.\n\\paragraph{Note} More.', /^Hint\. Use it\. \/ Note More\.$/, { b: 2, h4: 0 }],
  ['known', '$\\abs{x}+\\norm{v}+\\floor{x}+\\ceil{y}$', /⟦\\abs\{x\}/],
  ['own abs', '\\newcommand{\\abs}[1]{|#1|} $\\abs{x}$', /^⟦\\abs\{x\}⟧$/],
  ['footnotes', 'a\\footnotemark{} b\\footnotetext{Below.}', /^a b \/ 1 Below\.$/],
  ['stars in LaTeX', '\\begin{itemize}\n\\item[*] one\n\\item[**] two\n\\end{itemize}\n\n* not a list', /^\*one \/ \*\*two \/ \* not a list$/, { li: 2 }],
  ['tables as they are', '\\begin{tabular}{|c|c|}\n\\hline\na | b & c \\\\\n\\hline\n- 1 & - 2 \\\\\n- 3 & - 4 \\\\ \\hline\n\\end{tabular}', /^a \| b\tc \/ - 1\t- 2 \/ - 3\t- 4$/, { td: 6, li: 0 }],
  ['a drawing stays', '\\begin{svg}<svg viewBox="0 0 100 40" width="50%"><text x="5" y="20">- 5% **a** `b`</text></svg>\\end{svg}', /- 5% \*\*a\*\* `b`/, { '.fig': 1 }],
  ['code stays', '\\begin{lstlisting}\n# Heading\n- a\n- b\n**c** % d\n| a | b |\n|---|---|\n\\end{lstlisting}', /^# Heading \/ - a \/ - b \/ \*\*c\*\* % d \/ \| a \| b \| \/ \|---\|---\|$/, { pre: 1, li: 0, td: 0 }],
  ['a preamble for a real LaTeX', '\\documentclass[11pt]{article}\n\\usepackage{polyglossia}\n\\setmainlanguage{hebrew}\n\\setotherlanguage{english}\n\\newfontfamily\\hebrewfont[Script=Hebrew]{David CLM}\n\\pagestyle{fancy}\n\\fancyhf{}\n\\lhead{Left}\n% \\newcommand{\\no}{x}\n\\geometry{margin=2cm}\n\\setlength{\\parindent}{0pt}\n\\makeatletter\\def\\@x{1}\\makeatother\n\\newcommand{\\N}{\\mathbb{N}}\n\\def\\half#1{\\frac{#1}{2}}\n\\DeclareMathOperator*{\\argmax}{argmax}\n\\begin{document}\nלכל $n\\in\\N$ חשבו $\\half{n}$ ו-$\\argmax f$.\n\\end{document}', /^לכל ⟦n\\in\\N⟧ חשבו ⟦\\half\{n\}⟧ ו-⟦\\argmax f⟧\.$/],
  ['the same without a beginning', '\\setmainlanguage{hebrew}\n\\newfontfamily\\hebrewfont{David CLM}[Script=Hebrew]\n\\babelfont{rm}{David}\n\\tcbuselibrary{skins}\nשלום עולם', /^שלום עולם$/],
  ['a document about documents', 'Write this:\n\\begin{lstlisting}\n\\begin{document}\nHi\n\\end{document}\n\\end{lstlisting}\nDone.', /^Write this: \/ \\begin\{document\} \/ Hi \/ \\end\{document\} \/ Done\.$/, { pre: 1 }],
  ['a quote of Markdown', 'Before\n\n> **Note:** one\n> two\n>\n> three\nand on\n\nAfter\n\n>= 5 is no quote\n\n>>> print(1)', /^Before \/ Note: one two \/ three and on \/ After \/ >= 5 is no quote \/ >>> print\(1\)$/, { '.quo': 1, '.quo b': 1 }],
  ['a quote in bullets', '- one\n\n  > said\n\n- two', /^•one \/ said \/ •two$/, { '.quo': 1, li: 2 }],
  ['numbers in bullets', '- one\n  1. a\n  2. b\n- two\n\n\\begin{enumerate}\n\\item x\n\\begin{itemize}\\item y \\begin{enumerate}\\item z\\end{enumerate}\\end{itemize}\\end{enumerate}', /^•one \/ 1\.a \/ 2\.b \/ •two \/ 1\.x \/ •y \/ \(a\)z$/, { ol: 3, ul: 2 }],
  ['numbers in a description', '\\begin{description}\\item[A] a \\begin{enumerate}\\item b\\end{enumerate}\\end{description}', /^Aa \/ 1\.b$/, { ol: 1 }],
  ['own boxes', '\\newtcolorbox{note}[2][]{colback=blue!5, title=#2, #1}\n\\newtcolorbox[auto counter]{plainbox}{colframe=red}\n\\begin{note}{One, two $x=1$}\nInside.\n\\end{note}\n\\begin{note}[colframe=red]{Three}\nMore.\n\\end{note}\n\\begin{plainbox}Last.\\end{plainbox}', /^One, two ⟦x=1⟧ \/ Inside\. \/ Three \/ More\. \/ Last\.$/, { '.box': 3 }],
  ['own environments', '\\newenvironment{answer}[1][Answer]{\\par\\textbf{#1.} }{\\hfill$\\square$}\n\\begin{answer}Yes.\\end{answer}\n\n\\begin{answer}[Second]No.\\end{answer}', /^Answer\. Yes\. ?\/? ?⟦\\square⟧ \/ Second\. No\. ?\/? ?⟦\\square⟧$/],
  ['own columns', '\\newcolumntype{C}[1]{>{\\centering\\arraybackslash}p{#1}}\n\\begin{tabular}{|C{2cm}|L{3cm}|c|}\\hline a & b & c \\\\ \\hline\\end{tabular}', /^a\tb\tc$/, { td: 3, 'td[style*="center"]': 2, 'td[style*="width"]': 2 }],
  ['own marks', '\\setlist[enumerate,1]{label=(\\alph*), leftmargin=1cm}\n\\setlist{nosep}\n\\renewcommand{\\labelenumii}{\\roman{enumii}.}\n\\begin{enumerate}\\item a \\begin{enumerate}\\item b\\end{enumerate}\\item c\\end{enumerate}', /^\(a\)a \/ i\.b \/ \(b\)c$/],
  ['a table in Hebrew', 'הטבלה הבאה מסכמת:\n\n\\begin{tabular}{|l|c|r|}\\hline פעולה & \\LR{Heap} & 5 \\\\ \\hline Insert & $O(1)$ & הערה \\\\ \\hline\\end{tabular}\n\n\\begin{tabular}{|c|c|}\\hline $n$ & $f(n)$ \\\\ \\hline 1 & 2 \\\\ \\hline\\end{tabular}', /^הטבלה הבאה מסכמת: \/ פעולה\tHeap\t5 \/ Insert\t⟦O\(1\)⟧\tהערה \/ ⟦n⟧\t⟦f\(n\)⟧ \/ 1\t2$/, { 'table[dir=rtl]': 1, 'table[dir=ltr]': 1, 'td[style*="align: right"]': 4, 'td[style*="align: left"]': 0 }],
  ['a table in English in Hebrew', 'כותרת בעברית כאן\n\\begin{LTR}\\begin{tabular}{ll} word & מילה \\\\ $x$ & y \\end{tabular}\\end{LTR}\n\\begin{otherlanguage}{english}\\begin{tabular}{ll} word & מילה \\end{tabular}\\end{otherlanguage}\n\\begin{tabular}{ll} word & מילה \\end{tabular}', /^כותרת בעברית כאן \/ word\tמילה \/ ⟦x⟧\ty \/ word\tמילה \/ word\tמילה$/, { 'table[dir=ltr]': 2, 'table[dir=rtl]': 1 }],
  ['a table of words', 'Here are some words of the language:\n\n\\begin{tabular}{ll} word & מילה \\\\ house & בית \\end{tabular}', /^Here are some words of the language: \/ word\tמילה \/ house\tבית$/, { 'table[dir=ltr]': 1 }],
  ['German', 'Sei $G$ ein Graph und $v$ ein Knoten. Wir zeigen, dass das nicht geht.\n\\begin{theorem}Für alle $n$ ist $n<2^n$.\\end{theorem}\\begin{proof}Induktion.\\end{proof}\\begin{exercise}Kurz.\\end{exercise}', /Satz\. \/ Für alle ⟦n⟧ ist ⟦n<2\^n⟧\..*Beweis\. \/ Induktion\..*Aufgabe\. \/ Kurz\./],
  ['French', 'Soit $G$ un graphe et $v$ un sommet. Nous montrons que la somme est finie pour les autres.\n\\begin{proof}Par récurrence.\\end{proof}\\begin{exercise}Trouver $x$.\\end{exercise}', /Démonstration\. \/ Par récurrence\..*Exercice\. \/ Trouver ⟦x⟧\./],
  ['Spanish', 'Sea $G$ un grafo y $v$ un vértice. Demuestre que el grafo es conexo para los demás.\n\\begin{solution}Por inducción.\\end{solution}', /Solución\. \/ Por inducción\./],
  ['Italian', 'Sia $G$ un grafo e $v$ un vertice. Dimostrare che il grafo è connesso per gli altri nodi della rete.\n\\begin{solution}Per induzione.\\end{solution}', /Soluzione\. \/ Per induzione\./],
  ['English in a German text', 'Wir lesen das Buch und die Aufgabe ist nicht schwer.\n\\begin{proof}By induction on the size of the tree, which is what we want to show.\\end{proof}', /Proof\. \/ By induction/],
  ['Arabic', 'ليكن $G$ بيانا و $v$ رأسا.\n\\begin{proof}بالاستقراء على حجم الشجرة.\\end{proof}\n\\begin{enumerate}\\item أ \\begin{enumerate}\\item تفصيل\\end{enumerate}\\end{enumerate}\n\\begin{tabular}{cc} عملية & زمن \\end{tabular}', /^ليكن ⟦G⟧ بيانا و ⟦v⟧ رأسا\. \/ البرهان\. \/ بالاستقراء على حجم الشجرة\. \/ □ \/ 1\.أ \/ \(أ\)تفصيل \/ عملية\tزمن$/, { 'table[dir=rtl]': 1, 'p[dir=rtl]': 4 }],
  ['a Hebrew name of an environment', '\\newtheorem{שאלה}{שאלה}\n\\begin{שאלה}חשבו את $x$.\\end{שאלה}', /^שאלה\. \/ חשבו את ⟦x⟧\.$/],
  ['pseudocode in a Hebrew text', 'האלגוריתם הבא ממיין את המערך:\n\\begin{algorithmic}\n\\For{$i \\gets 1$ to $n$} \\Comment{מעבר}\n\\State Swap the values and go on\n\\EndFor\n\\end{algorithmic}', /for/, { '.alg[dir=ltr]': 1 }],
  ['pseudocode in Hebrew', 'האלגוריתם הבא ממיין את המערך:\n\\begin{algorithmic}\n\\If{המערך ריק}\n\\State החזר אמת\n\\EndIf\n\\end{algorithmic}', /if המערך ריק then/, { '.alg[dir=rtl]': 1 }],
  ['apostrophes', "Dijkstra's idea, l'énergie, \\texttt{don't}, f'(x) and ג'ורג'", /^Dijkstra’s idea, l’énergie, don't, f'\(x\) and ג'ורג'$/, { code: 1 }],
  ['units in a text', 'It is \\SI{9.81}{\\meter\\per\\second\\squared}, \\num{1.2e-5}, \\qty{5.0 +- 0.1}{kg}, \\ang{30}, \\qty{20}{\\celsius}, \\SIrange{1}{5}{\\kilo\\hertz} and \\si{\\kilogram\\square\\metre}.', /^It is ⟦9\.81\\,\\mathrm\{m\\,s\^\{-2\}\}⟧, ⟦1\.2\\times 10\^\{-5\}⟧, ⟦\(5\.0 \\pm 0\.1\)\\,\\mathrm\{kg\}⟧, ⟦30\^\{\\circ\}⟧, ⟦20\\,\\mathrm\{\{\}\^\{\\circ\}C\}⟧, ⟦1\\text\{–\}5\\,\\mathrm\{kHz\}⟧ and ⟦\\mathrm\{kg\\,m\^\{2\}\}⟧\.$/],
  ['units in a formula', 'So $v=\\SI{3}{m/s}$ and $R=\\qty[per-mode=symbol]{4.7}{\\kilo\\ohm}$.', /^So ⟦v=\{3\\,\\mathrm\{m\/s\}\}⟧ and ⟦R=\{4\.7\\,\\mathrm\{k\\Omega\}\}⟧\.$/],
  ['small matrices', '$\\begin{psmallmatrix}1&0\\\\0&2\\end{psmallmatrix}$ and $\\begin{Vsmallmatrix*}[r]1\\\\2\\end{Vsmallmatrix*}$', /^⟦\\left\(\\begin\{smallmatrix\}1&0\\\\0&2\\end\{smallmatrix\}\\right\)⟧ and ⟦\\left\\Vert\\begin\{smallmatrix\}1\\\\2\\end\{smallmatrix\}\\right\\Ver/],
  ['small capitals', '\\textsc{Swap} and {\\scshape Small} and $\\textsc{Opt}(G)$', /^Swap and Small and ⟦\\textsc\{Opt\}\(G\)⟧$/, { 'span[style*=small-caps]': 2 }],
  ['a figure with its number', 'See Figure~\\ref{f} and \\autoref{f}.\n\\begin{figure}[h]\\centering \\begin{svg}<svg viewBox="0 0 10 10" width="10"><rect width="5" height="5"/></svg>\\end{svg}\\caption{A square}\\label{f}\\end{figure}', /^See Figure 1 and Figure 1\. \/ Figure 1: A square$/, { '.fig': 1, '.cap': 1 }],
  ['tables and figures are counted apart', '\\begin{table}\\caption{T}\\label{t}\\begin{tabular}{c}1\\end{tabular}\\end{table}\\begin{figure}\\caption{F}\\end{figure}\\begin{figure}\\label{g}\\caption{G}\\end{figure} \\ref{t}, \\ref{g}', /^Table 1: T \/ 1 \/ Figure 1: F \/ Figure 2: G \/ 1, 2$/],
  ['a number by hand', '\\begin{figure}\\caption{\\textbf{Fig. 3.} By hand}\\label{h}\\end{figure} In \\ref{h}. \\begin{figure}\\caption*{Nothing}\\end{figure}', /^Fig\. 3\. By hand \/ In 3\. \/ Nothing$/],
  ['parts of a figure', '\\begin{figure}\\begin{subfigure}{0.4\\textwidth}\\caption{Left}\\label{l}\\end{subfigure}\\begin{subfigure}{0.4\\textwidth}\\caption{Right}\\end{subfigure}\\caption{Both}\\end{figure} In \\ref{l}', /\(a\) Left.*\(b\) Right.*Figure 1: Both \/ In 1a$/],
  ['a Hebrew figure', 'כפי שרואים באיור~\\ref{a}.\n\\begin{figure}\\caption{גרף}\\label{a}\\end{figure}', /^כפי שרואים באיור 1\. \/ איור 1: גרף$/, { '.cap[dir=rtl]': 1 }],
  ['a Russian table', 'Смотри таблицу \\ref{a}.\n\\begin{table}\\caption{Числа}\\label{a}\\end{table}', /^Смотри таблицу 1\. \/ Таблица 1: Числа$/],
  ['algorithms with numbers', '\\begin{algorithm}[H]\\caption{Sort}\\label{s}\\begin{algorithmic}\\State go\\end{algorithmic}\\end{algorithm}\\begin{algorithm}\\caption{Algorithm 7: Find}\\begin{algorithmic}\\State go\\end{algorithmic}\\end{algorithm} By \\ref{s}', /^Algorithm 1: Sort \/ go \/ Algorithm 7: Find \/ go \/ By 1$/],
  ['a caption in code', '\\begin{lstlisting}\n\\caption{x} \\label{y}\n\\end{lstlisting}\n\\begin{figure}\\caption[short]{Long}\\end{figure}', /^\\caption\{x\} \\label\{y\} \/ Figure 1: Long$/],
  ['a formula with a sign for a number', '\\[x=1\\tag{$*$}\\label{s}\\] By \\eqref{s}.', /By \(⟦\*⟧\)\.$/],
  ['chemistry', 'Burn \\ce{2H2 + O2 -> 2H2O}, then \\ce{SO4^2-} and $\\ce{Fe^{3+}}$ with \\ce{CuSO4 * 5H2O}.', /^Burn ⟦\\mathrm\{2\\,H_\{2\} \+ O_\{2\}\\;\\xrightarrow\{\\quad\}\\;2\\,H_\{2\}O\}⟧, then ⟦\\mathrm\{SO_\{4\}\^\{2-\}\}⟧ and ⟦\{\\mathrm\{Fe\^\{3\+\}\}\}⟧ with ⟦\\mathrm\{CuSO_\{4\}\\,\\cdot \\,5\\,H_\{2\}O\}⟧\.$/],
  ['charges, states and isotopes', '\\ce{H2O(l) <=> H+(aq) + OH-(aq)} \\ce{^{14}_{6}C}', /H\^\{\+\}\\,\(aq\).*\{\}\^\{14\}_\{6\}C/],
  ['a table for several pages', '\\begin{longtable}{|c|c|}\\caption{Values}\\label{lt}\\\\ \\hline a & b\\\\ \\hline \\endfirsthead \\hline a & b\\\\ \\hline \\endhead \\multicolumn{2}{r}{goes on}\\\\ \\endfoot \\hline \\endlastfoot 1&2\\\\ 3&4\\\\ \\end{longtable} See \\ref{lt}.', /^Table 1: Values \/ a\tb \/ 1\t2 \/ 3\t4 \/ See 1\.$/, { tr: 3 }],
  ['words between the lines of a formula', '\\begin{align*} a &= b \\\\ \\intertext{and therefore $x$} c &= d \\end{align*}', /^⟦[^⟧]*a &= b[^⟧]*⟧ \/ and therefore ⟦x⟧ \/ ⟦[^⟧]*c &= d[^⟧]*⟧$/],
  ['derivatives', 'So $\\dv{f}{x}$ and $\\pdv{f}{x}$', /^So ⟦\\dv\{f\}\{x\}⟧ and ⟦\\pdv\{f\}\{x\}⟧$/],
  ['the last line under a joined cell', '\\begin{tabular}{|c|c|}\\hline \\multirow{2}{*}{both} & one \\\\ \\cline{2-2} & two \\\\ \\hline\\end{tabular}', /^both\tone \/ two$/, { tr: 2, 'td _': 2 }],
  ['its head on every page', '\\begin{longtable}{|c|}\\hline a\\\\ \\hline \\endhead 1\\\\ 2\\\\ \\hline \\end{longtable}', /^a \/ 1 \/ 2$/, { 'thead tr': 1, 'tbody tr': 2, 'thead td _': 1 }],
  ['a list of sources', 'As in \\cite{a}, \\citep[p.~3]{b} and \\cite{a,b}. \\begin{thebibliography}{9} \\bibitem{a} A. Author, \\emph{Title}. \\bibitem{b} B. Writer. \\end{thebibliography}', /^As in \[1\], \[2, p\. 3\] and \[1, 2\]\. \/ References \/ \[1\]A\. Author, Title\. \/ \[2\]B\. Writer\.$/],
  ['a source that is nowhere', 'As in \\cite{zzz} here', /^As in ?\s*here$/, {}, /no source of this name/],
  ['theorems with numbers of their own', '\\newtheorem{satz}{Satz}[section]\\newtheorem{hilf}[satz]{Hilfssatz} \\begin{satz}[Name] A. \\end{satz} \\begin{hilf} B. \\end{hilf}', /^Satz \(Name\)\. \/ A\. \/ Hilfssatz\. \/ B\.$/],
  ['a link and a picture of the web', 'See [the paper](https://a.org/x_(1)) and ![a graph](graph.png).', /^See the paper and a graph\.$/, {}, /picture can’t be loaded/],
  ['words that lean in Markdown', 'This is *very* and ***most*** and ~~not~~ so, but a*b*c, 5 * 3 * 2 and (*) stay (*).', /^This is very and most and not so, but a\*b\*c, 5 \* 3 \* 2 and \(\*\) stay \(\*\)\.$/],
  ['a note of Markdown', 'A word [^1] and [^x].\n\n[^1]: What it *means*.', /^A word1 and \[\^x\]\. \/ 1 What it means\.$/],
  ['boxes to tick', '- [x] done\n- [ ] not yet', /^⟦\\boxtimes⟧done \/ ⟦\\square⟧not yet$/],
  ['marks of the web', 'H<sub>2</sub>O is <b>wet</b>&nbsp;&amp; cold<br>here, if a<b and c>d.\n<br>\n\n<div align="center">\nMiddle\n</div>', /^H2O is wet & cold \/ here, if a<b and c>d\. \/ Middle$/],
  ['two lines in a cell', '| a | b |\n|---|---|\n| x<br>y | 1 &lt; 2 |', /^a\tb \/ x \/ y\t1 < 2$/, { tr: 2 }],
  ['a line across in Markdown', 'One\n\n---\n\nTwo\n\n***\n\nThree', /^One \/ Two \/ Three$/],
  ['a percent sign with a space before it', 'It grew by 95 % and then 5~% more.\n\n\\begin{tabular}{cc} 5 % & 7 % \\\\ 1 & 2 \\end{tabular}\n\nText % a remark\nmore.', /^It grew by 95 % and then 5 % more\. \/ 5 %\t7 % \/ 1\t2 \/ Text more\.$/, { tr: 2 }],
];
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 467, height: 788 }, deviceScaleFactor: 1 });
  let wrong = 0, count = 0;
  p.on('pageerror', (e) => { wrong++; console.log('ERROR', e.message); });
  await p.goto('file://' + page);
  for (const [name, tex, right, parts = {}, missing] of all) {
    if (process.argv[2] && !name.includes(process.argv[2])) continue;
    count++;
    const { text, faults, found } = await p.evaluate(async ([tex, parts]) => {
      await paper('', '', tex, 788);
      const out = outcome(), found = parts.map((x) => x.endsWith(' _') ? [...document.querySelectorAll('.paper ' + x.slice(0, -2))].filter((e) => parseFloat(getComputedStyle(e).borderBottomWidth) > 0).length : document.querySelectorAll('.paper ' + x).length);
      for (const k of document.querySelectorAll('.paper .katex')) k.textContent = '⟦' + (k.querySelector('annotation')?.textContent ?? k.textContent).slice(0, 60) + '⟧';
      return { text: (document.querySelector('.paper').innerText + ([...document.querySelectorAll('.paper svg text')].map((t) => t.textContent).join(' '))).replace(/\u00a0/g, ' ').replace(/ *\n\s*/g, ' / ').trim(), faults: out.faults, found };
    }, [tex, Object.keys(parts)]).catch((e) => ({ text: 'FAILED ' + e.message.slice(0, 300), faults: [], found: [] }));
    const off = Object.entries(parts).filter(([, n], k) => found[k] !== n).map(([x, n], k) => `${x}: ${found[Object.keys(parts).indexOf(x)]} and not ${n}`);
    if (!right.test(text) || off.length || (missing ? !faults.some((f) => missing.test(f)) : faults.length)) { wrong++; console.log(`WRONG ${name}: ${JSON.stringify(text.slice(0, 300))} ${off.join(', ')} ${faults.join(' | ')}`); }
  }
  console.log(`${wrong} of ${count} wrong`);
  await b.close();
})();
