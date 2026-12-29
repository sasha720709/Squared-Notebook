import PDFKit
import SwiftUI

/// A PDF on the whole screen, to read. Without the tools that Apple's own viewer brings along.
struct DocumentView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Sheets(document: PDFDocument(url: url))
                .ignoresSafeArea()
                .navigationTitle(url.deletingPathExtension().lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) { ShareLink(item: url) }
                }
        }
    }
}

struct Sheets: UIViewRepresentable {
    let document: PDFDocument?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.backgroundColor = UIColor(Color.desk)
        view.autoScales = true
        view.document = document
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard view.document !== document else { return }
        // It stays open at the page that was being read.
        let at = view.currentPage.flatMap { view.document?.index(for: $0) } ?? 0
        view.document = document
        if let document, at > 0, let page = document.page(at: min(at, document.pageCount - 1)) { view.go(to: page) }
    }
}
