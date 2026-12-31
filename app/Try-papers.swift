import PDFKit
import SwiftUI
import UIKit
import WebKit

extension Try {
    /// A document that the AI writes: how it looks on paper, whether the AI sees it, and what its corrections do. The AI is a made-up one.
    func papers() async {
        Key.allow(.claude, true)
        let cloud = Cloud(store), reading = Reading(store), stage = Stage(), chat = Chat()
        Stage.now = stage
        for one in store.documents { store.delete(.document(one.id)) }
        let folder = store.addFolder("Sheets", in: nil), book = make(1, down: true)
        store.update(book) { ($0.name, $0.folder) = ("Sheet 2", folder.id) }
        let before = store.documents.count
        chat.open(book)
        let mends: [String: Any] = ["item": "x1", "edits": [["old": "x=\"99\" y=\"20.5\"", "new": "x=\"75\" y=\"20.5\""], ["old": "\\wrongcommand ", "new": ""], ["old": "isn't there", "new": "-"]]]
        stage.script = [("", [("write", ["name": "Sheet 2 (English)", "text": Self.sheet])]), ("", [("mend", mends)]), ("", [("mend", ["item": "x1", "edits": [["old": "Prove that it is correct.", "new": "Prove it."]]])]), ("", [("mend", ["item": "x1", "edits": [["old": "Prove it.", "new": "Prove."]]])]), ("It is there.", [])]
        let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book)
        chat.ask(Turn(text: "Translate this"), page: Task { Data() }, along: shelf.along(at: 0, for: "").texts, shelf: shelf)
        for _ in 0..<120 where chat.busy { await wait(0.25) }
        func results() -> [[[String: Any]]] { (stage.heard.last ?? []).flatMap { $0["content"] as? [[String: Any]] ?? [] }.filter { $0["type"] as? String == "tool_result" }.map { $0["content"] as? [[String: Any]] ?? [] } }
        for (index, result) in results().enumerated() {
            say("result \(index): \((result.first?["text"] as? String ?? "").replacingOccurrences(of: "\n", with: " / ")), \(result.count - 1) pictures")
            for part in result { if let data = (part["source"] as? [String: Any])?["data"] as? String, let picture = Data(base64Encoded: data).flatMap(UIImage.init) { say("picture \(picture.size), \(data.count) letters"); if index < 2 { shots.append(("result \(index)", picture)) } } }
        }
        let all = results()
        check(all.count == 4 && all[0].count == 2 && all[1].count == 2 && all[3].count == 1, "not the right pictures")
        check((stage.heard.last ?? []).flatMap { $0["content"] as? [[String: Any]] ?? [] }.filter { $0["cache_control"] != nil }.count == 1, "the marks for keeping are wrong")
        check(store.documents.count == before + 1 && chat.deeds.count == 1, "\(store.documents.count - before) files, \(chat.deeds.count) deeds: \(chat.deeds.map(\.text))")
        if let document = store.documents.last { check(chat.deeds.first?.goal == .document(document.id) && document.name == "Sheet 2 (English).pdf", "Open leads elsewhere, or the name is \(document.name)") }
        if let deed = chat.deeds.first { chat.takeBack(deed) }
        check(store.documents.count == before, "Undo left the file")
        for (name, text) in [("much", Self.much), ("Hebrew", Self.hebrew)] {
            let begun = CACurrentMediaTime()
            guard let made = try? await Typeset.whole(name, front: name == "much", "A title", "Somebody\n2027", text, ink: nil) else { check(false, "\(name) wasn't made"); continue }
            say("\(name): \(made.document.pageCount) pages in \(String(format: "%.2f", CACurrentMediaTime() - begun)) s, busy \(made.busy), faults \(made.faults)")
            for page in 0..<made.document.pageCount { if let one = made.document.page(at: page) { shots.append((name, one.thumbnail(of: CGSize(width: 600, height: 850), for: .mediaBox))) } }
            if name == "Hebrew" { check((made.document.string ?? "").contains { ("א"..."ת").contains($0) }, "no Hebrew letter on the page") }
            say("words: \((made.document.string ?? "").prefix(200).replacingOccurrences(of: "\n", with: " / "))")
        }
        for (name, script) in [("plain", ""), ("old", "return await paper('', '', body, 1200)"), ("answers", "return await paper('', '', body, 788)"), ("answers", "const c = await paper('', '', body, 788); return part(c[0][0], c[0][1], 1, 1)")] {
            let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 600, height: 850))
            guard let window = Front.window, let page = Bundle.main.url(forResource: name, withExtension: "html") else { say("\(name): no page"); continue }
            window.insertSubview(web, at: 0)
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
            for _ in 0..<40 where web.isLoading || web.url == nil { await wait(0.1) }
            await wait(1)
            if !script.isEmpty { _ = try? await web.callAsyncJavaScript(script, arguments: ["body": Self.hebrew], contentWorld: .page); await wait(0.5) }
            if let data = try? await web.pdf(), let document = PDFDocument(data: data), let one = document.page(at: 0) {
                say("\(name) in a PDF: Hebrew \((document.string ?? "").contains { ("א"..."ת").contains($0) }), \((document.string ?? "").prefix(120).replacingOccurrences(of: "\n", with: " / "))")
                let copy = UIGraphicsPDFRenderer(bounds: Export.sheet).pdfData { sheet in
                    sheet.beginPage()
                    let context = sheet.cgContext, box = one.bounds(for: .mediaBox)
                    context.translateBy(x: 0, y: box.maxY); context.scaleBy(x: 1, y: -1)
                    if let page = one.pageRef { context.drawPDFPage(page) }
                }
                let copied = PDFDocument(data: copy), whole = PDFDocument()
                func hebrew(_ one: PDFDocument?) -> Bool { (one?.string ?? "").contains { ("א"..."ת").contains($0) } }
                if let page = copied?.page(at: 0) { whole.insert(page, at: 0); shots.append((name + " copied", page.thumbnail(of: CGSize(width: 600, height: 850), for: .mediaBox))) }
                say("\(name) copied: Hebrew \(hebrew(copied)), put together \(hebrew(whole)), written \(hebrew(whole.dataRepresentation().flatMap { PDFDocument(data: $0) }))")
                shots.append((name + " PDF", one.thumbnail(of: CGSize(width: 600, height: 850), for: .mediaBox)))
            }
            if let seen = try? await web.takeSnapshot(configuration: nil) { shots.append((name + " screen", seen)) }
            web.removeFromSuperview()
        }
        say("papers: \(wrong) things wrong")
    }

    private static let sheet = #"""
\lhead{Northfield University \\ Department of Computing}
\chead{Data Structures \\ CS-214}
\rhead{Autumn \\ Sheet 2}
\lfoot{Page | \thepage}
\renewcommand{\headrule}{\color[HTML]{1F4E79}\hrule height 1.5pt}
\renewcommand{\footrule}{\color[HTML]{1F4E79}\hrule height 1.5pt}
\section*{Question 1}
Let $T=(V,E)$ be a full binary tree. Every vertex $v$ carries a number $k_v$, and $T$ is a \textbf{heap} if $k_v \le k_u$ for every child $u$ of $v$.

For example:
\begin{svg}
<svg viewBox="0 0 460 124" width="460" height="124"><line x1="75" y1="16" x2="35" y2="62" stroke="#3f7fbf"/><line x1="75" y1="16" x2="115" y2="62" stroke="#3f7fbf"/><line x1="35" y1="62" x2="14" y2="108" stroke="#3f7fbf"/><line x1="35" y1="62" x2="56" y2="108" stroke="#3f7fbf"/><line x1="115" y1="62" x2="94" y2="108" stroke="#3f7fbf"/><line x1="115" y1="62" x2="136" y2="108" stroke="#3f7fbf"/><circle cx="75" cy="16" r="13" fill="#3f7fbf"/><text x="99" y="20.5" text-anchor="middle" font-size="13" fill="white">2</text><circle cx="35" cy="62" r="13" fill="#3f7fbf"/><text x="35" y="66.5" text-anchor="middle" font-size="13" fill="white">4</text><circle cx="115" cy="62" r="13" fill="#3f7fbf"/><text x="115" y="66.5" text-anchor="middle" font-size="13" fill="white">3</text><circle cx="14" cy="108" r="13" fill="#3f7fbf"/><text x="14" y="112.5" text-anchor="middle" font-size="13" fill="white">9</text><circle cx="56" cy="108" r="13" fill="#3f7fbf"/><text x="56" y="112.5" text-anchor="middle" font-size="13" fill="white">5</text><circle cx="94" cy="108" r="13" fill="#3f7fbf"/><text x="94" y="112.5" text-anchor="middle" font-size="13" fill="white">8</text><circle cx="136" cy="108" r="13" fill="#3f7fbf"/><text x="136" y="112.5" text-anchor="middle" font-size="13" fill="white">6</text><line x1="230" y1="16" x2="190" y2="62" stroke="#3f7fbf"/><line x1="230" y1="16" x2="270" y2="62" stroke="#3f7fbf"/><line x1="190" y1="62" x2="169" y2="108" stroke="#3f7fbf"/><line x1="190" y1="62" x2="211" y2="108" stroke="#3f7fbf"/><line x1="270" y1="62" x2="249" y2="108" stroke="#3f7fbf"/><line x1="270" y1="62" x2="291" y2="108" stroke="#3f7fbf"/><circle cx="230" cy="16" r="13" fill="#3f7fbf"/><text x="230" y="20.5" text-anchor="middle" font-size="13" fill="white">1</text><circle cx="190" cy="62" r="13" fill="#3f7fbf"/><text x="190" y="66.5" text-anchor="middle" font-size="13" fill="white">7</text><circle cx="270" cy="62" r="13" fill="#3f7fbf"/><text x="270" y="66.5" text-anchor="middle" font-size="13" fill="white">2</text><circle cx="169" cy="108" r="13" fill="#3f7fbf"/><text x="169" y="112.5" text-anchor="middle" font-size="13" fill="white">8</text><circle cx="211" cy="108" r="13" fill="#3f7fbf"/><text x="211" y="112.5" text-anchor="middle" font-size="13" fill="white">9</text><circle cx="249" cy="108" r="13" fill="#3f7fbf"/><text x="249" y="112.5" text-anchor="middle" font-size="13" fill="white">3</text><circle cx="291" cy="108" r="13" fill="#3f7fbf"/><text x="291" y="112.5" text-anchor="middle" font-size="13" fill="white">4</text><line x1="385" y1="16" x2="345" y2="62" stroke="#3f7fbf"/><line x1="385" y1="16" x2="425" y2="62" stroke="#3f7fbf"/><line x1="345" y1="62" x2="324" y2="108" stroke="#3f7fbf"/><line x1="345" y1="62" x2="366" y2="108" stroke="#3f7fbf"/><line x1="425" y1="62" x2="404" y2="108" stroke="#3f7fbf"/><line x1="425" y1="62" x2="446" y2="108" stroke="#3f7fbf"/><circle cx="385" cy="16" r="13" fill="#3f7fbf"/><text x="385" y="20.5" text-anchor="middle" font-size="13" fill="white">3</text><circle cx="345" cy="62" r="13" fill="#3f7fbf"/><text x="345" y="66.5" text-anchor="middle" font-size="13" fill="white">5</text><circle cx="425" cy="62" r="13" fill="#3f7fbf"/><text x="425" y="66.5" text-anchor="middle" font-size="13" fill="white">4</text><circle cx="324" cy="108" r="13" fill="#3f7fbf"/><text x="324" y="112.5" text-anchor="middle" font-size="13" fill="white">6</text><circle cx="366" cy="108" r="13" fill="#3f7fbf"/><text x="366" y="112.5" text-anchor="middle" font-size="13" fill="white">7</text><circle cx="404" cy="108" r="13" fill="#3f7fbf"/><text x="404" y="112.5" text-anchor="middle" font-size="13" fill="white">9</text><circle cx="446" cy="108" r="13" fill="#3f7fbf"/><text x="446" y="112.5" text-anchor="middle" font-size="13" fill="white">8</text></svg>
\end{svg}
\wrongcommand \begin{enumerate}[label=\alph*.]
\item Write an algorithm that checks whether $T$ is a heap.
\item Prove that it is correct.
\item What is its running time?
\end{enumerate}
\section*{Question 2}
A robot walks over a board from $B[1,1]$ to $B[3,4]$, only to the right or down. The marked path costs $3+1+4+2+5+1=16$.
\begin{center}
\renewcommand{\arraystretch}{1.6}
\begin{tabular}{|>{\centering\arraybackslash}m{2.6cm}|>{\centering\arraybackslash}m{2.6cm}|>{\centering\arraybackslash}m{2.6cm}|>{\centering\arraybackslash}m{2.6cm}|}
\hline
\cellcolor{gray!30} $3 \rightarrow$ & \cellcolor{gray!30} $1 \downarrow$ & 8 & 6\\ \hline
2 & \cellcolor{gray!30} $4 \rightarrow$ & \cellcolor{gray!30} $2 \downarrow$ & 7\\ \hline
9 & 5 & \cellcolor{gray!30} $5 \rightarrow$ & \cellcolor{gray!30} 1\\ \hline
\end{tabular}
\end{center}
\begin{enumerate}[label=\alph*.]
\item Define $C(i,j)$, the cost of a cheapest path to $B[i,j]$.
\item Give a recursive formula for $C(i,j)$ with its base cases.
\end{enumerate}

"""#
    private static let much = #"""
\documentclass{article}\usepackage{amsmath}
\newcommand{\R}{\mathbb{R}}\newcommand{\set}[1]{\{#1\}}\DeclareMathOperator{\OPT}{OPT}
\definecolor{accent}{HTML}{7A1F2B}\newtheorem{question}{Question}
\begin{document}
\title{A \textit{stress} test}\author{Someone}\maketitle
\section*{Signs \& words}
Let $x\in\R$, $\set{1,2}$, $\OPT(i,j)$, matrix $\begin{pmatrix}1&2\\3&4\end{pmatrix}$ in a line. Costs 5\$ and 10\% — caf\'e, na\"ive, \textcolor{accent}{coloured}, {\color{blue} blue here} and black, {\large large} normal, \texttt{a\_b}, \fbox{boxed}, \colorbox{yellow}{marked}. Outside: \alpha, \rightarrow, \frac{1}{2}. Unknown \foobar{kept words} here. H\textsubscript{2}O\footnote{Water with $x^2$.} Name: \underline{\hspace{4cm}}\\[4pt] next line. \R\ too.

In math unknown: $a \foo b$ and broken $\frac{1}{$ end.
\begin{question}[hard] What is $1+1$? \end{question}
\begin{theorem} All is well. \[ a^2+b^2=c^2 \]\end{theorem}\begin{proof} Clear. \end{proof}
\begin{itemize}[label=$\checkmark$]\item one \item two \begin{itemize}\item inner\item[Step 1:] a longer label with a text that goes on and on and on until the line is surely full and turns \end{itemize}\end{itemize}
\begin{enumerate}[a)]\item first\item second\end{enumerate}
\begin{description}\item[Input] a list\item[Output] a number\end{description}
\begin{table}[h]\centering\caption{Results}\begin{tabular}{lcr}\toprule Name & \multicolumn{2}{c}{Values}\\ \cmidrule(lr){2-3} & a & b\\ \midrule \multirow{2}{*}{both} & 1 & 2\\ & 3 & 4\\ \rowcolor{blue!10} last & 5 & $\begin{matrix}1\\2\end{matrix}$\\ \bottomrule\end{tabular}\end{table}
\begin{minipage}{0.45\textwidth}\textbf{Left} side with words that need a few lines to be told at all.\end{minipage}\hfill\begin{minipage}{0.45\textwidth}\begin{tabular}{|c|c|}\hline 1&2\\\hline\end{tabular}\end{minipage}
\begin{algorithm}\caption{Find the least}\begin{algorithmic}[1]\Require a list $A$ of $n$ numbers\State $m \gets A[1]$\For{$i \gets 2$ to $n$}\If{$A[i]<m$}\State $m\gets A[i]$ \Comment{smaller}\Else\State do nothing\EndIf\EndFor\State \Return $m$\end{algorithmic}\end{algorithm}
\begin{tcolorbox}[title=Remember,colback=blue!5,colframe=blue]A box.\end{tcolorbox}
\begin{lstlisting}[language=Python]
def f(x):  # 100% kept
    return "\foo {" + x
\end{lstlisting}
\begin{svg}<svg viewBox="0 0 300 90" width="300" onload="alert(1)"><defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0 0L10 5L0 10z"/></marker></defs><script>x</script><image href="https://x.y/z.png"/><circle cx="40" cy="45" r="18" fill="none" stroke="black"/><text x="40" y="49" text-anchor="middle" font-size="13">$q_0$</text><circle cx="240" cy="45" r="18" fill="#fde" stroke="#a03" stroke-width="2"/><text x="240" y="49" text-anchor="middle" font-size="13">$q_1$</text><path d="M58 40 Q140 0 222 40" fill="none" stroke="black" marker-end="url(#a)"/><text x="140" y="14" text-anchor="middle" font-size="12">a & b</text></svg>\end{svg}
\begin{tikzpicture}\draw (0,0)--(1,1);\end{tikzpicture}
\begin{weird}Inside weird.\end{weird}
\end{document}

"""#
    private static let hebrew = #"""
\lhead{תשפ"ז}\rhead{אוניברסיטה כלשהי \\ המחלקה למדעי המחשב}\chead{מבני נתונים}
\section*{שאלה 1}
נתון עץ $T=(V,E)$ בעל $n=2^k-1$ קודקודים, לכל $u \in V$. שם: \hfill ת"ז:

\begin{enumerate}\item נסחו אלגוריתם.\begin{enumerate}\item סעיף קטן\end{enumerate}\item[ב*.] הוכיחו נכונות של Dijkstra.\end{enumerate}
\begin{tabular}{|c|c|}\hline ימין & שמאל\\ \hline 1 & \cellcolor{gray!30}2\\ \hline\end{tabular}
\begin{proof} ברור. \end{proof}
\begin{svg}<svg width="200" height="60" viewBox="0 0 200 60"><rect x="5" y="5" width="90" height="40" rx="6" fill="#eef" stroke="#335"/><text x="50" y="29" text-anchor="middle" font-size="12">שורש $v_1$</text></svg>\end{svg}

"""#
}
