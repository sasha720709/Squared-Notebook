import PDFKit
import WebKit

/// Sets a title page, or a body in simple LaTeX, on sheets of A4. The page behind it is the
/// one that shows the answers: it has the formulas and the fonts inside.
@MainActor
final class Typeset: NSObject, WKNavigationDelegate {
    /// The page behind it sees to the rest of the margin itself: a line for every sheet can stand in it.
    private static let edge = 64.0, top = 30.0, bottom = 24.0
    private let web = WKWebView(frame: CGRect(x: 0, y: 0, width: Export.sheet.width - 2 * edge, height: Export.sheet.height - top - bottom))
    private var waiting: CheckedContinuation<Void, Error>?

    /// A finished file.
    struct Made {
        let pdf: URL
        let tex: URL
        let document: PDFDocument
        /// What couldn't be set. It is left out of the pages, and told to the AI that wrote it.
        var faults: [String] = []
        /// The pages with drawings, tables and the like, where something can go wrong.
        var busy: [Int] = []
    }

    /// What an AI has to know before it writes a document. What isn't in here, `answers.html` doesn't know.
    nonisolated static let skills = #"""
    The text is a LaTeX body, without a preamble and \begin{document}. The app sets it on A4 itself. It knows this and no other packages:
    - \section*, \subsection*, \textbf, \textit, \underline, \texttt, \textcolor, \colorbox, \definecolor{name}{HTML}{...}, sizes such as \large, \newpage, \vspace, \footnote, $...$, \[...\], align*, \newcommand.
    - itemize and enumerate, also inside each other. The marks come from the option, never typed by hand: \begin{enumerate}[label=\alph*.], [label=(\arabic*)], \begin{itemize}[label=$\checkmark$].
    - tabular with |, \hline, booktabs, p{3cm}, >{\centering\arraybackslash}m{2.5cm} for wide centred cells, \multicolumn, \multirow, \cellcolor{gray!30}, \rowcolor, and before it \renewcommand{\arraystretch}{1.5} for higher rows. In Hebrew or Arabic text the first column stands at the right by itself, so write the columns in the order in which they are read.
    - center, quote, framed, minipage for things side by side, lstlisting for code, algorithm with \caption and algorithmic with \State, \If, \For, \While, \Return for pseudocode, and theorem, lemma, definition, claim, example, remark, exercise, solution and proof.
    - figure and table with \caption, whose numbers come by themselves, \label and \ref, and \qty{9.81}{m/s^2} or \num{1.2e5} for measured values.
    - What stands on every page: \lhead{}, \chead{}, \rhead{}, \lfoot{}, \cfoot{}, \rfoot{} at the beginning, with \\ for a second line and \thepage. Its line: \renewcommand{\headrule}{\color[HTML]{7A1F2B}\hrule height 1.5pt}, and the same with \footrule. Without a foot the pages are numbered by themselves.
    - Drawings: every tree, graph, automaton, diagram, plot or sketch is an SVG that you draw: \begin{svg}<svg viewBox="0 0 460 120" width="460">...</svg>\end{svg}. At most 460 wide, words 11 to 13 high, plain shapes, lines and text with their colours as attributes, no CSS classes. $x_v$ in a text element is set as a formula. Work out the coordinates so that lines end at the edge of a node, words sit in its middle and nothing overlaps. Never build a drawing out of numbers and arrows in an array or a table, and never leave one out or describe it in words. No TikZ, no \includegraphics.
    """#

    private func open() async throws {
        guard web.url == nil, let page = Bundle.main.url(forResource: "answers", withExtension: "html") else { return }
        web.navigationDelegate = self
        // What is printed is dark on white.
        web.overrideUserInterfaceStyle = .light
        // WebKit lays out only what is on a screen.
        if let window = Front.window {
            web.alpha = 0.01
            web.isUserInteractionEnabled = false
            window.insertSubview(web, at: 0)
        }
        try await withCheckedThrowingContinuation {
            waiting = $0
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
    }

    func close() { web.removeFromSuperview() }

    func title(_ title: String, _ lines: String) async throws -> PDFDocument? { try await print(title, lines, "", numbers: false) }
    func body(_ tex: String) async throws -> PDFDocument? { try await print("", "", tex, numbers: true) }

    /// The finished PDF: a title page if there is to be one, the body, and the pages as they were written by hand.
    /// Beside it lies the same as a LaTeX file.
    static func whole(_ name: String, front: Bool, _ title: String, _ lines: String, _ body: String, ink: Notebook?) async throws -> Made {
        let setter = Typeset()
        defer { setter.close() }
        var parts: [PDFDocument] = []
        if front, let page = try await setter.title(title, lines) { parts.append(page) }
        let first = parts.first?.pageCount ?? 0
        if let pages = try await setter.body(body) { parts.append(pages) }
        let outcome = try? await setter.web.callAsyncJavaScript("return outcome()", contentWorld: .page) as? [String: Any]
        if let ink, let pages = await Studio.make({ PDFDocument(data: Export.pdf(ink)) }) { parts.append(pages) }
        try Task.checkCancellation()
        let pdf = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name + ".pdf")
        // Beside the main thread: with many pages, or photos on them, the app would stand still.
        let document = try await Studio.ask { [parts] in Result { () throws -> PDFDocument in
            let whole = PDFDocument()
            for part in parts { for page in 0..<part.pageCount { if let page = part.page(page) { whole.insert(page, at: whole.pageCount) } } }
            whole.documentAttributes = [PDFDocumentAttribute.titleAttribute: name]
            guard let data = whole.dataRepresentation() else { throw Trouble(text: "It couldn't be put together. Try again.") }
            try Disk.write(data, to: pdf)
            return PDFDocument(url: pdf) ?? whole
        } }.get()
        let tex = pdf.deletingPathExtension().appendingPathExtension("tex")
        try Disk.write(Data(await setter.file(front ? title : "", lines, body).utf8), to: tex)
        return Made(pdf: pdf, tex: tex, document: document, faults: outcome?["faults"] as? [String] ?? [], busy: (outcome?["busy"] as? [NSNumber] ?? []).map { first + $0.intValue })
    }

    /// The whole as one LaTeX file.
    func file(_ title: String, _ lines: String, _ body: String) async throws -> String {
        try await open()
        return try await ask("return texFile(title, lines, body)", ["title": title, "lines": lines, "body": body]) as? String ?? body
    }

    /// A script that never ends must not keep the app waiting. The seconds in which the app is away don't count.
    private func ask(_ script: String, _ what: [String: Any]) async throws -> Any? {
        var late: Task<Void, Never>?
        defer { late?.cancel() }
        return try await withCheckedThrowingContinuation { (answer: CheckedContinuation<Any?, Error>) in
            var open = true
            func end(_ result: Result<Any?, Error>) {
                guard open else { return }
                open = false
                answer.resume(with: result)
            }
            web.callAsyncJavaScript(script, arguments: what, in: nil, in: .page) { end($0.map { $0 }) }
            late = Task {
                for _ in 0..<60 { do { try await Task.sleep(for: .seconds(1)) } catch { return } }
                end(.failure(Trouble(text: "The typed copy couldn't be laid out. Try again.")))
            }
        }
    }

    /// The pages of a Jupyter notebook. Nil if it isn't one, or is empty.
    static func jupyter(_ file: URL) async -> PDFDocument? {
        guard let source = await Studio.make({ (try? Data(contentsOf: file)).flatMap { $0.count < 40_000_000 ? String(data: $0, encoding: .utf8) : nil } }) else { return nil }
        let setter = Typeset()
        defer { setter.close() }
        return try? await setter.print("return await book(source, high)", ["source": source], numbers: true)
    }

    private func print(_ title: String, _ lines: String, _ body: String, numbers: Bool) async throws -> PDFDocument? {
        try await print("return await paper(title, lines, body, high)", ["title": title, "lines": lines, "body": body], numbers: numbers)
    }

    private func print(_ script: String, _ what: [String: Any], numbers: Bool) async throws -> PDFDocument? {
        try await open()
        // The page itself says where its sheets begin and end. Each is taken alone: printing the
        // whole at once gave the right number of sheets, but empty ones.
        let cuts = try await ask(script, what.merging(["high": web.bounds.height]) { $1 }) as? [[Double]] ?? []
        var sheets: [Data] = []
        for (index, cut) in cuts.enumerated() where cut.count == 2 {
            try Task.checkCancellation()
            _ = try await web.callAsyncJavaScript("return part(from, to, number, all)", arguments: ["from": cut[0], "to": cut[1], "number": numbers ? index + 1 : 0, "all": cuts.count], contentWorld: .page)
            sheets.append(try await web.pdf())
        }
        return await Studio.ask { [sheets, edge = Self.edge, top = Self.top] () -> PDFDocument? in
            let parts = sheets.compactMap { PDFDocument(data: $0) }.filter { $0.pageCount > 0 }
            guard !parts.isEmpty else { return nil }
            let data = UIGraphicsPDFRenderer(bounds: Export.sheet).pdfData { sheet in
                // A page doesn't keep its document, so this goes through the documents.
                for part in parts {
                    guard let page = part.page(0) else { continue }
                    sheet.beginPage()
                    let context = sheet.cgContext, box = page.bounds(for: .mediaBox)
                    context.saveGState()
                    context.translateBy(x: edge - box.minX, y: top + box.maxY)
                    context.scaleBy(x: 1, y: -1)
                    if let page = page.pageRef { context.drawPDFPage(page) }
                    context.restoreGState()
                }
            }
            return PDFDocument(data: data)
        }
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) { finish(nil) }
    func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { finish(Trouble(text: "The typed copy couldn't be laid out. Try again.")) }

    private func finish(_ error: Error?) {
        if let error { waiting?.resume(throwing: error) } else { waiting?.resume() }
        waiting = nil
    }
}
