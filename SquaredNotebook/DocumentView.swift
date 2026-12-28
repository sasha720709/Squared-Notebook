import PDFKit
import SwiftUI

/// A PDF on the whole screen, to read. Without the tools that Apple's own viewer brings along.
struct DocumentView: View {
    let url: URL
    /// Makes a notebook of it.
    var write: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Sheets(document: PDFDocument(url: url))
                .ignoresSafeArea()
                .navigationTitle(url.deletingPathExtension().lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if let write {
                            Button("Write on it", systemImage: "pencil.and.outline") {
                                dismiss()
                                write()
                            }
                        }
                        ShareLink(item: url)
                    }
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
        if view.document !== document { view.document = document }
    }
}
