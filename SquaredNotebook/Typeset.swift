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

    private func print(_ title: String, _ lines: String, _ body: String, numbers: Bool) async throws -> PDFDocument? {
        try await open()
        // The page itself says where its sheets begin and end. Each is taken alone: printing the
        // whole at once gave the right number of sheets, but empty ones.
        let cuts = try await ask("return await paper(title, lines, body, high)", ["title": title, "lines": lines, "body": body, "high": web.bounds.height]) as? [[Double]] ?? []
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
