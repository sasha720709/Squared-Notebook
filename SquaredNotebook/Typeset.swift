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
        // WebKit lays out only what is on a screen.
        if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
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
        return try await web.callAsyncJavaScript("return texFile(title, lines, body)", arguments: ["title": title, "lines": lines, "body": body], contentWorld: .page) as? String ?? body
    }

    private func print(_ title: String, _ lines: String, _ body: String, numbers: Bool) async throws -> PDFDocument? {
        try await open()
        _ = try await web.callAsyncJavaScript("return await paper(title, lines, body)", arguments: ["title": title, "lines": lines, "body": body], contentWorld: .page)
        let printer = Printer(numbers: numbers), form = web.viewPrintFormatter()
        form.perPageContentInsets = UIEdgeInsets(top: Self.edge, left: Self.edge, bottom: Self.edge, right: Self.edge)
        printer.addPrintFormatter(form, startingAtPageAt: 0)
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, Export.sheet, nil)
        printer.prepare(forDrawingPages: NSRange(location: 0, length: printer.numberOfPages))
        for page in 0..<printer.numberOfPages {
            UIGraphicsBeginPDFPage()
            printer.drawPage(at: page, in: Export.sheet)
        }
        UIGraphicsEndPDFContext()
        return PDFDocument(data: data as Data)
    }

    private final class Printer: UIPrintPageRenderer {
        let numbers: Bool

        init(numbers: Bool) {
            self.numbers = numbers
            super.init()
            footerHeight = numbers ? 44 : 0
        }

        override var paperRect: CGRect { Export.sheet }
        override var printableRect: CGRect { Export.sheet }

        override func drawFooterForPage(at index: Int, in rect: CGRect) {
            guard numbers, numberOfPages > 1 else { return }
            let text = NSAttributedString(string: "\(index + 1)", attributes: [.font: UIFont(name: "TimesNewRomanPSMT", size: 10.5) ?? .systemFont(ofSize: 10.5)])
            text.draw(at: CGPoint(x: rect.midX - text.size().width / 2, y: Export.sheet.height - 40))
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
