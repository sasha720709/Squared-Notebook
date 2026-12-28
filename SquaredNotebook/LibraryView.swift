import PencilKit
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

enum Route: Hashable {
    case folder(UUID), notebook(UUID)

    @MainActor static func to(_ folder: UUID?, in store: Store) -> [Route] { store.path(folder).map { .folder($0.id) } }
}

struct LibraryView: View {
    @Environment(Store.self) private var store
    @State private var path: [Route] = []
    @State private var trouble: String?

    var body: some View {
        NavigationStack(path: $path) {
            FolderView(id: nil, path: $path)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .folder(let id): FolderView(id: id, path: $path)
                    case .notebook(let id): NotebookView(id: id, path: $path).id(id)
                    }
                }
        }
        .onOpenURL(perform: take)
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
    }
}

extension LibraryView {
    /// A PDF that another app hands over becomes a notebook in the folder that is open.
    private func take(_ url: URL) {
        guard url.isFileURL, !Cloud.reads else { return }
        let folders = path.compactMap { if case .folder(let id) = $0 { id } else { nil } }
        // iOS leaves a copy that nobody needs afterwards.
        defer { if url.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: url) } }
        do {
            let notebook = try store.importPDF(url, in: folders.last)
            path = Route.to(folders.last, in: store) + [.notebook(notebook.id)]
        } catch { trouble = error.localizedDescription }
    }
}

/// What is in one folder, or at the top.
struct FolderView: View {
    let id: UUID?
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading

    private enum Prompt { case notebook, folder, rename(Item) }
    @State private var prompt: Prompt?
    @State private var name = ""
    @State private var moving: Item?
    @State private var deleting: Item?
    @State private var importing = false
    @State private var writing = false
    @State private var settings = false
    @State private var course = false
    @State private var trouble: String?

    @State private var request = ""
    @State private var found: [Hit]?
    @State private var asking: Task<Void, Never>?

    @State private var fetching: String?
    @State private var shown: URL?
    @State private var opened: Opened?
    @State private var copying: Item?

    private struct Opened: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var writes: Bool { !Cloud.reads }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if id != nil { crumbs }
                finder
                if request.isEmpty { content } else { results }
            }
            .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 60)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.desk.ignoresSafeArea())
        .navigationTitle(id.map { store.folder($0)?.name ?? "" } ?? "Notebooks")
        .navigationBarTitleDisplayMode(id == nil ? .automatic : .inline)
        .toolbar { tools }
        .refreshable { await cloud.sync()?.value }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $course) { if let id { CourseView(folder: id) } }
        .sheet(item: $moving) { MoveView(item: $0) }
        .quickLookPreview($shown)
        .fullScreenCover(item: $opened) { opened in
            DocumentView(url: opened.url, write: writes ? { write(on: opened.url) } : nil)
        }
        .background {
            // A second file dialog needs a view of its own.
            Color.clear.fileImporter(isPresented: $writing, allowedContentTypes: [.pdf]) { picked in
                do { try write(on: picked.get()) } catch { trouble = error.localizedDescription }
            }
        }
        .sheet(item: $copying) { if case .notebook(let id) = $0 { CopyView(id: id) } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { picked in
            do { try store.take(picked.get(), into: id) } catch { trouble = error.localizedDescription }
        }
        .alert(title, isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }), presenting: prompt) { prompt in
            TextField("Name", text: $name)
            Button("OK") { finish(prompt) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete “\(deleting.map(store.name) ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
            Button("Delete", role: .destructive) { withAnimation { store.delete(item) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text(warning($0)) }
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
    }

    // MARK: The parts

    /// The way here. Each step can be tapped, and things can be dropped on it.
    private var crumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Crumb(name: "Notebooks", folder: nil) { path = [] }
                ForEach(store.path(id).dropLast()) { folder in
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                    Crumb(name: folder.name, folder: folder.id) { path = Route.to(folder.id, in: store) }
                }
            }
        }
    }

    private var finder: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find, or ask: open the page on BFS", text: $request)
                .submitLabel(.go)
                .onSubmit(ask)
                .autocorrectionDisabled()
                .accessibilityIdentifier("find")
            if asking != nil {
                ProgressView()
            } else if !request.isEmpty {
                Button("Ask Claude", systemImage: "sparkles", action: ask).labelStyle(.iconOnly)
            }
            if !request.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { request = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
        .onChange(of: request) {
            found = nil
            asking?.cancel()
            asking = nil
        }
    }

    @ViewBuilder private var content: some View {
        let folders = store.folders(in: id), notebooks = store.notebooks(in: id), documents = store.documents(in: id)
        if Cloud.reads, !cloud.signedIn {
            VStack(spacing: 14) {
                Text("Everything you write on your iPad is on your Google Drive. Sign in to see it here.").multilineTextAlignment(.center)
                GoogleButton().buttonStyle(.borderedProminent)
            }
            .padding(24).frame(maxWidth: .infinity)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
        }
        if id == nil, store.notebooks.contains(where: { $0.folder != nil }) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Last opened").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(store.notebooks.prefix(8)) { notebook in
                            Button { open(notebook.id) } label: { Cover(notebook: notebook, path: store.pathName(notebook.folder)).frame(width: 118) }
                                .buttonStyle(.plain)
                                .contextMenu { menu(.notebook(notebook.id)) }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollClipDisabled()
            }
        }
        if !folders.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                ForEach(folders) { folder in
                    FolderCard(folder: folder) { path.append(.folder(folder.id)) }
                        .contextMenu { menu(.folder(folder.id)) }
                }
            }
        }
        if writes || !notebooks.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 24, alignment: .top)], spacing: 26) {
                if writes {
                    Button { start(.notebook) } label: { NewTile() }.buttonStyle(.plain).accessibilityIdentifier("new")
                }
                ForEach(notebooks) { notebook in
                    Button { path.append(.notebook(notebook.id)) } label: { Cover(notebook: notebook) }
                        .buttonStyle(.plain)
                        .draggable(Item.notebook(notebook.id).id)
                        .contextMenu { menu(.notebook(notebook.id)) }
                }
            }
        }
        if !documents.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], spacing: 14) {
                ForEach(documents) { document in
                    Button { show(document) } label: { DocumentCard(document: document, busy: fetching == document.id) }
                        .buttonStyle(.plain)
                        .draggable(Item.document(document.id).id)
                        .contextMenu { menu(.document(document.id)) }
                }
            }
        }
        if !writes, cloud.signedIn, folders.isEmpty, notebooks.isEmpty, documents.isEmpty {
            Text(cloud.busy ? "Looking at your Drive…" : cloud.trouble ?? "Nothing here yet.")
                .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
        }
    }

    @ViewBuilder private var results: some View {
        let hits = found ?? Finder(store: store, reading: reading).quick(request)
        VStack(alignment: .leading, spacing: 0) {
            if found != nil {
                Text(hits.isEmpty ? "Nothing like that in your notebooks." : "Claude found").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.bottom, 8)
            } else if hits.isEmpty {
                Text("Press return to ask Claude.").foregroundStyle(.secondary)
            }
            ForEach(hits) { hit in
                Button { open(hit) } label: { HitRow(hit: hit) }.buttonStyle(.plain)
                if hit != hits.last { Divider().padding(.leading, 46) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    @ToolbarContentBuilder private var tools: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if id != nil { Button("Course", systemImage: "books.vertical") { course = true } }
            if writes {
                Menu {
                    Button("New notebook", systemImage: "book.closed") { start(.notebook) }
                    Button("New folder", systemImage: "folder.badge.plus") { start(.folder) }
                    Button("PDF to write on", systemImage: "pencil.and.outline") { writing = true }
                    Button("Other files", systemImage: "doc.badge.plus") { importing = true }
                } label: { Label("Add", systemImage: "plus") }
            }
            if Google.ready {
                Button("Google Drive", systemImage: !cloud.signedIn ? "icloud.slash" : cloud.trouble != nil ? "exclamationmark.icloud" : cloud.busy ? "arrow.triangle.2.circlepath.icloud" : "checkmark.icloud") { settings = true }
            }
            Button("Settings", systemImage: "gearshape") { settings = true }
        }
    }

    @ViewBuilder private func menu(_ item: Item) -> some View {
        if writes {
            if case .folder(let id) = item {
                Button("Open", systemImage: "folder") { path.append(.folder(id)) }
            }
            Button("Rename", systemImage: "pencil") {
                name = store.name(item)
                prompt = .rename(item)
            }
            Button("Move to…", systemImage: "folder") { moving = item }
            if case .notebook = item { Button("Make a PDF…", systemImage: "doc.richtext") { copying = item } }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = item }
        }
    }

    // MARK: Doing it

    private var title: String {
        switch prompt {
        case .notebook: "New notebook"
        case .folder: "New folder"
        case .rename: "Rename"
        case nil: ""
        }
    }

    private func start(_ new: Prompt) {
        name = ""
        prompt = new
    }

    private func finish(_ prompt: Prompt) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch prompt {
        case .notebook: path.append(.notebook(store.add(name.isEmpty ? "Notebook" : name, in: id).id))
        case .folder: withAnimation { _ = store.addFolder(name.isEmpty ? "Folder" : name, in: id) }
        case .rename(let item): if !name.isEmpty { store.rename(item, to: name) }
        }
    }

    private func warning(_ item: Item) -> String {
        switch item {
        case .notebook: return "It stays in Settings, under Recently deleted, for 30 days."
        case .document(let id): return id.hasPrefix("new-") ? "It isn't on Drive yet, so it will be gone for good." : "It goes to the bin of your Google Drive."
        case .folder(let id):
            let all = store.inside(id), books = store.notebooks.filter { $0.folder.map(all.contains) ?? false }.count
            return books == 0 ? "And everything in it." : "And everything in it. Its \(books) notebook\(books == 1 ? "" : "s") will stay in Settings, under Recently deleted, for 30 days."
        }
    }

    private func write(on url: URL) {
        do { path.append(.notebook(try store.importPDF(url, in: id).id)) } catch { trouble = error.localizedDescription }
    }

    private func open(_ notebook: UUID) { path = Route.to(store[notebook]?.folder, in: store) + [.notebook(notebook)] }

    private func open(_ hit: Hit) {
        switch hit.kind {
        case .folder(let id): path = Route.to(id, in: store)
        case .notebook(let id): open(id)
        case .page(let id, let page):
            store.update(id, quietly: true) { $0.open = page }
            open(id)
        case .document(let id): if let document = store.document(id) { show(document) }
        }
        if case .document = hit.kind {} else { request = "" }
    }

    private func ask() {
        let request = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty, asking == nil else { return }
        guard Key.saved != nil else {
            trouble = "Add your Claude API key in Settings, and you can ask in your own words."
            return
        }
        asking = Task {
            defer { if !Task.isCancelled { asking = nil } }
            do {
                let answer = try await Finder(store: store, reading: reading).ask(request)
                guard !Task.isCancelled else { return }
                found = answer.found
                if let hit = answer.open { open(hit) }
            } catch {
                if !Task.isCancelled { trouble = error.localizedDescription }
            }
        }
    }

    private func show(_ document: Document) {
        guard fetching == nil else { return }
        fetching = document.id
        Task {
            do {
                let file = try await cloud.file(document)
                if file.pathExtension.lowercased() == "pdf" { opened = Opened(url: file) } else { shown = file }
            } catch { trouble = error.localizedDescription }
            fetching = nil
        }
    }
}

// MARK: Cards

/// Takes what is dropped on it into a folder.
private struct Dropping: ViewModifier {
    let folder: UUID?
    @Binding var over: Bool
    @Environment(Store.self) private var store

    func body(content: Content) -> some View {
        content.dropDestination(for: String.self) { tags, _ in
            let items = tags.compactMap(Item.init)
            withAnimation { for item in items { store.move(item, to: folder) } }
            return !items.isEmpty
        } isTargeted: { over = $0 }
    }
}

private struct Crumb: View {
    let name: String
    let folder: UUID?
    let go: () -> Void
    @State private var over = false

    var body: some View {
        Button(name, action: go)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(over ? Color.accentColor.opacity(0.25) : .white.opacity(0.6), in: Capsule())
            .modifier(Dropping(folder: folder, over: $over))
    }
}

private struct FolderCard: View {
    let folder: Folder
    let go: () -> Void
    @Environment(Store.self) private var store
    @State private var over = false

    var body: some View {
        let count = store.folders(in: folder.id).count + store.notebooks(in: folder.id).count + store.documents(in: folder.id).count
        Button(action: go) {
            HStack(spacing: 13) {
                Image(systemName: "folder.fill").font(.title).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(folder.name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                    Text(count == 0 ? "Empty" : count == 1 ? "1 item" : "\(count) items").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 66)
            .background(over ? Color.accentColor.opacity(0.18) : .white, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .scaleEffect(over ? 1.03 : 1)
        .animation(.snappy(duration: 0.2), value: over)
        .draggable(Item.folder(folder.id).id)
        .modifier(Dropping(folder: folder.id, over: $over))
    }
}

private struct DocumentCard: View {
    let document: Document
    let busy: Bool

    private var look: (symbol: String, color: Color) {
        switch document.type {
        case "application/pdf": ("doc.richtext.fill", .red)
        case let type where type.hasPrefix("image/"): ("photo.fill", .teal)
        case "application/vnd.google-apps.spreadsheet": ("tablecells.fill", .green)
        case "application/vnd.google-apps.presentation": ("play.rectangle.fill", .orange)
        default: document.isText ? ("doc.text.fill", .blue) : ("doc.fill", .gray)
        }
    }

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: look.symbol).font(.title2).foregroundStyle(look.color).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(document.name).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                if document.waiting { Text("Waiting for Drive").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if busy { ProgressView() }
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

private struct NewTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .aspectRatio(840 / 1188, contentMode: .fit)
                .overlay { Image(systemName: "plus").font(.largeTitle) }
                .contentShape(Rectangle())
            Text("New notebook").font(.headline)
        }
    }
}

private struct Cover: View {
    let notebook: Notebook
    var path: String?
    @State private var picture: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Color.white
                .aspectRatio(840 / 1188, contentMode: .fit)
                .overlay(alignment: .top) { if let picture { Image(uiImage: picture).resizable().scaledToFit() } }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
            Text(notebook.name).font(path == nil ? .headline : .subheadline.weight(.semibold)).lineLimit(2)
            if let path {
                if !path.isEmpty { Text(path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head) }
            } else {
                Text(notebook.changed, format: .dateTime.day().month().hour().minute()).font(.caption).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .task(id: notebook.changed) {
            let notebook = notebook, page = notebook.pages[min(notebook.open, notebook.pages.count - 1)]
            picture = await Task.detached { Export.picture(notebook, page, scale: 0.6) }.value
        }
    }
}

private struct HitRow: View {
    let hit: Hit

    private var symbol: String {
        switch hit.kind {
        case .folder: "folder.fill"
        case .notebook: "book.closed.fill"
        case .page: "square.grid.3x3"
        case .document: "doc.fill"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).font(.body.weight(.medium))
                if !hit.detail.isEmpty { Text(hit.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// All folders as a tree, to move something into one of them.
struct MoveView: View {
    let item: Item
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    private struct Row: Identifiable {
        let folder: Folder?
        let depth: Int
        var id: UUID? { folder?.id }
    }

    private var rows: [Row] {
        var rows = [Row(folder: nil, depth: 0)]
        var closed: Set<UUID> = []
        if case .folder(let id) = item { closed = store.inside(id) }
        func add(_ parent: UUID?, _ depth: Int) {
            for folder in store.folders(in: parent) where !closed.contains(folder.id) {
                rows.append(Row(folder: folder, depth: depth))
                add(folder.id, depth + 1)
            }
        }
        add(nil, 1)
        return rows
    }

    var body: some View {
        NavigationStack {
            List(rows) { row in
                Button {
                    store.move(item, to: row.id)
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: row.folder == nil ? "square.stack" : "folder.fill").foregroundStyle(.tint)
                        Text(row.folder?.name ?? "Notebooks").foregroundStyle(.primary)
                        Spacer()
                        if store.parent(item) == row.id { Text("It is here").font(.caption).foregroundStyle(.secondary) }
                    }
                    .padding(.leading, CGFloat(row.depth) * 22)
                }
                .disabled(store.parent(item) == row.id)
            }
            .navigationTitle("Move “\(store.name(item))”")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
