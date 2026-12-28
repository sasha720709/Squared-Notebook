import PencilKit
import SwiftUI

struct ShelfView: View {
    @Environment(Store.self) private var store
    @State private var path: [UUID] = []
    @State private var settings = false
    @State private var adding = false
    @State private var renaming: Notebook?
    @State private var deleting: Notebook?
    @State private var name = ""

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 210), spacing: 28, alignment: .top)], spacing: 32) {
                    Button {
                        name = ""
                        adding = true
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                                .aspectRatio(840 / 1188, contentMode: .fit)
                                .overlay { Image(systemName: "plus").font(.largeTitle) }
                                .contentShape(Rectangle())
                            Text("New notebook").font(.headline)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("new")

                    ForEach(store.notebooks) { notebook in
                        Button { path = [notebook.id] } label: { Cover(notebook: notebook) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") {
                                    name = notebook.name
                                    renaming = notebook
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = notebook }
                            }
                    }
                }
                .padding(28)
            }
            .background(Color.desk.ignoresSafeArea())
            .navigationTitle("Notebooks")
            .toolbar { Button("Settings", systemImage: "gearshape") { settings = true } }
            .navigationDestination(for: UUID.self) { NotebookView(id: $0) }
        }
        .sheet(isPresented: $settings) { SettingsView() }
        .alert("New notebook", isPresented: $adding) {
            TextField("Name", text: $name)
            Button("Create") { path = [store.add(clean ?? "Notebook").id] }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename", isPresented: shown($renaming), presenting: renaming) { notebook in
            TextField("Name", text: $name)
            Button("Rename") { if let clean { store.rename(notebook.id, to: clean) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete this notebook?", isPresented: shown($deleting), presenting: deleting) { notebook in
            Button("Delete", role: .destructive) { store.delete(notebook.id) }
            Button("Cancel", role: .cancel) {}
        } message: { notebook in
            Text("“\(notebook.name)” and its \(notebook.pages.count) page(s) will be gone for good.")
        }
    }

    private var clean: String? {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private func shown(_ item: Binding<Notebook?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}

private struct Cover: View {
    let notebook: Notebook
    @State private var picture: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.white
                .aspectRatio(840 / 1188, contentMode: .fit)
                .overlay { if let picture { Image(uiImage: picture).resizable() } }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
            Text(notebook.name).font(.headline).lineLimit(2)
            Text(notebook.changed, format: .dateTime.day().month().hour().minute())
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id: notebook.changed) {
            let id = notebook.id, page = notebook.pages[min(notebook.open, notebook.pages.count - 1)]
            picture = await Task.detached {
                Disk.drawing(id, page).image(from: CGRect(origin: .zero, size: DeskView.page), scale: 0.6)
            }.value
        }
    }
}
