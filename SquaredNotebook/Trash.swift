import SwiftUI

/// The deleted notebooks and files, laid out like a folder. A tap offers to put one back.
struct TrashView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 24, alignment: .top)], spacing: 26) {
                    ForEach(store.bin) { thrown in
                        Menu {
                            Button("Put back", systemImage: "arrow.uturn.backward") { withAnimation { store.putBack(thrown.id) } }
                        } label: { Cover(notebook: thrown.notebook, path: line(thrown.from, thrown.date)) }
                            .buttonStyle(.plain)
                    }
                    ForEach(store.thrownFiles) { thrown in
                        Menu {
                            Button("Put back", systemImage: "arrow.uturn.backward") { withAnimation { store.putBack(document: thrown.id) } }
                        } label: { DocumentTile(document: thrown.document, busy: false, path: line(thrown.from, thrown.date)) }
                            .buttonStyle(.plain)
                    }
                }
                .environment(\.even, true)
                .padding(24)
            }
            .overlay { if store.bin.isEmpty, store.thrownFiles.isEmpty { ContentUnavailableView("The trash is empty", systemImage: "trash") } }
            .background(Color.desk.ignoresSafeArea())
            .navigationTitle("Trash").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    /// Where it was, and how long it is still kept.
    private func line(_ from: String, _ date: Date) -> String {
        let days = max(0, 30 - Int(Date.now.timeIntervalSince(date) / 86_400)), left = days == 1 ? String(localized: "1 day left") : String(localized: "\(days) days left")
        return from.isEmpty ? left : String(localized: "\(left), from \(from)", comment: "How long a deleted notebook is still kept, and the folder it was in")
    }
}
