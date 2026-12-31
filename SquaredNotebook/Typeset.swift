import PDFKit
import WebKit

/// Sets a title page, or a body in simple LaTeX, on sheets of A4. The page behind it is the
/// one that shows the answers: it has the formulas and the fonts inside.
@MainActor
final class Typeset: NSObject, WKNavigationDelegate {
    private static let edge = 64.0
    private let web = WKWebView(frame: CGRect(x: 0, y: 0, width: Export.sheet.width - 2 * edge, height: Export.sheet.height - 2 * edge))
    private var waiting: CheckedContinuation<Void, Error>?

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
    static func whole(_ name: String, front: Bool, _ title: String, _ lines: String, _ body: String, ink: Notebook?) async throws -> (pdf: URL, tex: URL, document: PDFDocument) {
        let setter = Typeset(), whole = PDFDocument()
        defer { setter.close() }
        func add(_ part: PDFDocument?) { for page in 0..<(part?.pageCount ?? 0) { if let page = part?.page(at: page) { whole.insert(page, at: whole.pageCount) } } }
        if front { add(try await setter.title(title, lines)) }
        add(try await setter.body(body))
        if let ink { add(PDFDocument(data: await Studio.make { Export.pdf(ink) })) }
        try Task.checkCancellation()
        whole.documentAttributes = [PDFDocumentAttribute.titleAttribute: name]
        let pdf = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name + ".pdf")
        guard let data = whole.dataRepresentation() else { throw Trouble(text: "It couldn't be put together. Try again.") }
        try Disk.write(data, to: pdf)
        let tex = pdf.deletingPathExtension().appendingPathExtension("tex")
        try Disk.write(Data(await setter.file(front ? title : "", lines, body).utf8), to: tex)
        return (pdf, tex, PDFDocument(url: pdf) ?? whole)
    }

    /// The whole as one LaTeX file.
    func file(_ title: String, _ lines: String, _ body: String) async throws -> String {
        try await open()
        return try await web.callAsyncJavaScript("return texFile(title, lines, body)", arguments: ["title": title, "lines": lines, "body": body], contentWorld: .page) as? String ?? body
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
        let cuts = try await web.callAsyncJavaScript(script, arguments: what.merging(["high": web.bounds.height]) { $1 }, contentWorld: .page) as? [[Double]] ?? []
        var parts: [PDFPage] = []
        for cut in cuts where cut.count == 2 {
            try Task.checkCancellation()
            _ = try await web.callAsyncJavaScript("return part(from, to)", arguments: ["from": cut[0], "to": cut[1]], contentWorld: .page)
            if let page = PDFDocument(data: try await web.pdf())?.page(at: 0) { parts.append(page) }
        }
        guard !parts.isEmpty else { return nil }
        let data = UIGraphicsPDFRenderer(bounds: Export.sheet).pdfData { sheet in
            for (index, part) in parts.enumerated() {
                sheet.beginPage()
                let context = sheet.cgContext, box = part.bounds(for: .mediaBox)
                context.saveGState()
                context.translateBy(x: Self.edge - box.minX, y: Self.edge + box.maxY)
                context.scaleBy(x: 1, y: -1)
                if let page = part.pageRef { context.drawPDFPage(page) }
                context.restoreGState()
                guard numbers, parts.count > 1 else { continue }
                let number = NSAttributedString(string: "\(index + 1)", attributes: [.font: UIFont(name: "TimesNewRomanPSMT", size: 10.5) ?? .systemFont(ofSize: 10.5)])
                number.draw(at: CGPoint(x: Export.sheet.midX - number.size().width / 2, y: Export.sheet.height - 40))
            }
        }
        return PDFDocument(data: data)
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
