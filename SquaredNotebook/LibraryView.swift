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
    /// On an iPhone: the folders and the notebook on top of each other.
    @State private var path: [Route] = []
    /// On an iPad: the folder beside the menu, and the notebook that lies over both.
    @State private var folder: UUID?
    @State private var open: [Route] = []
    @State private var arrived: [URL] = []
    static let pad = UIDevice.current.userInterfaceIdiom == .pad

    /// Both as one way, for everything that goes somewhere.
    private var way: Binding<[Route]> {
        Binding {
            Route.to(folder, in: store) + open
        } set: { new in
            folder = new.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last
            open = new.filter { if case .notebook = $0 { true } else { false } }
        }
    }

    var body: some View {
        Group { if Self.pad { desktop } else { phone } }
            // Files that another app hands over go into the folder that is open.
            .onOpenURL { if $0.isFileURL, !Cloud.reads { arrived = [$0] } }
            .modifier(Importing(files: $arrived, folder: Self.pad ? store.folder(folder)?.id : path.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last, path: Self.pad ? way : $path))
    }

    private var desktop: some View {
        NavigationStack(path: $open) {
            // A folder that was deleted leads back to the first page.
            FolderView(id: store.folder(folder)?.id, path: way)
                .navigationDestination(for: Route.self) { route in
                    if case .notebook(let id) = route { NotebookView(id: id, path: way).id(id) }
                }
        }
    }

    private var phone: some View {
        NavigationStack(path: $path) {
            FolderView(id: nil, path: $path)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .folder(let id): FolderView(id: id, path: $path)
                    case .notebook(let id): NotebookView(id: id, path: $path).id(id)
                    }
                }
        }
    }
}

/// Is there while slides become pages.
struct Preparing: View {
    var body: some View {
        HStack(spacing: 11) {
            ProgressView()
            Text("Preparing the slides…").font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .modifier(Glass(shape: Capsule()))
        .transition(.opacity)
    }
}

/// Takes files in: PDFs, slides and pictures become notebooks to write on, anything else a document.
/// One that is there already is not taken in again without asking.
private struct Importing: ViewModifier {
    @Binding var files: [URL]
    let folder: UUID?
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Reading.self) private var reading
    @State private var twin: (file: URL, notebook: Notebook)?
    @State private var trouble: String?
    @State private var preparing = false

    func body(content: Content) -> some View {
        content
            .onChange(of: files) { if !files.isEmpty { take() } }
            .overlay { if preparing { Preparing() } }
            .alert("“\(twin?.notebook.name ?? "")” is already here", isPresented: Binding(get: { twin != nil }, set: { if !$0 { twin = nil } }), presenting: twin) { twin in
                Button("Open it") { open(twin.notebook.id) }
                Button("Import again") { Task { await add(twin.file) } }
                Button("Cancel", role: .cancel) { done(twin.file) }
            } message: { twin in
                let place = store.pathName(twin.notebook.folder)
                Text(place.isEmpty ? "It is the same file." : "It is the same file, in \(place).")
            }
            .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
                Button("OK") {}
            } message: { Text(trouble ?? "") }
    }

    private func take() {
        let all = files
        files = []
        Task {
            var twins = 0
            for file in all {
                if let old = store.twin(of: file) {
                    if all.count == 1 { twin = (file, old) } else { twins += 1 }
                } else {
                    await add(file, opens: all.count == 1)
                }
            }
            if twins > 0, trouble == nil { trouble = twins == 1 ? "One of the files was here already, so it wasn't imported again." : "\(twins) of the files were here already, so they weren't imported again." }
        }
    }

    private func add(_ file: URL, opens: Bool = true) async {
        preparing = Papers.slides(file)
        defer {
            preparing = false
            done(file)
        }
        do {
            guard Papers.fits(file) else { return try store.take([file], into: folder) }
            let new = try await store.importPages(file, in: folder)
            if opens { open(new.id) } else { Task { await reading.read(new.id) } }
        } catch { trouble = error.localizedDescription }
    }

    private func open(_ notebook: UUID) { path = Route.to(store[notebook]?.folder, in: store) + [.notebook(notebook)] }

    /// iOS leaves a copy of what another app handed over, which nobody needs afterwards.
    private func done(_ file: URL) {
        if file.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: file) }
    }
}

/// What is in one folder, or at the top.
struct FolderView: View {
    let id: UUID?
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading

    private enum Prompt { case notebook, board, folder, inside(UUID), rename(Item) }
    @State private var prompt: Prompt?
    @State private var name = ""
    @State private var moving: Item?
    @State private var deleting: Item?
    @State private var importing = false
    @State private var picked: [URL] = []
    @State private var settings = false
    @State private var course = false
    @State private var trouble: String?

    @State private var request = ""
    @State private var found: [Hit]?
    /// What was clearly meant.
    @State private var best: Hit?
    @State private var asking: Task<Void, Never>?
    /// The request is on its way.
    @State private var looking = false
    /// Return was pressed: what is clearly meant opens.
    @State private var opens = false

    @State private var fetching: String?
    @State private var shown: URL?
    @State private var opened: Opened?
    @State private var copying: Item?
    /// What was deleted a moment ago.
    @State private var gone: Store.Gone?

    /// The menu on the left. In a narrow window it lies over the notebooks, and starts closed.
    @AppStorage("menu") private var menuOpen = true
    @State private var menuOver = false
    /// Folders whose own folders are folded away.
    @AppStorage("menu.folded") private var folded = ""
    @Environment(\.horizontalSizeClass) private var width

    private struct Opened: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var writes: Bool { !Cloud.reads }
    /// So many of the last opened are at the top.
    private static let row = 8

    var body: some View {
        page
            .overlay(alignment: .bottom) { taken }
            .sheet(isPresented: $settings) { SettingsView() }
            .sheet(isPresented: $course) { if let id { CourseView(folder: id) } }
            .sheet(item: $moving) { MoveView(item: $0) }
            .quickLookPreview($shown)
            .fullScreenCover(item: $opened) { DocumentView(url: $0.url) }
            .modifier(Importing(files: $picked, folder: id, path: $path))
            .sheet(item: $copying) { if case .notebook(let id) = $0 { CopyView(id: id).presentationSizing(.page) } }
            .onChange(of: id) { request = "" }
    }

    private var page: some View {
        looks
            .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                do { picked = try result.get() } catch { trouble = error.localizedDescription }
            }
            .alert(title, isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }), presenting: prompt) { prompt in
                TextField("Name", text: $name)
                Button("OK") { finish(prompt) }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Delete “\(deleting.map(store.name) ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
                Button("Delete", role: .destructive) { delete(item) }
                Button("Cancel", role: .cancel) {}
            } message: { Text(warning($0)) }
            .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
                Button("OK") {}
            } message: { Text(trouble ?? "") }
    }

    @ViewBuilder private var looks: some View {
        if LibraryView.pad {
            desktop.background(Color.desk.ignoresSafeArea()).toolbarVisibility(.hidden, for: .navigationBar)
        } else {
            phone
        }
    }

    private var phone: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if id != nil { crumbs }
                finder.background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                if request.isEmpty { content } else { results }
            }
            .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 60)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.desk.ignoresSafeArea())
        .navigationTitle(id.map { store.folder($0)?.name ?? "" } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { tools }
        .refreshable { await cloud.sync()?.value }
    }

    // MARK: On an iPad

    private var narrow: Bool { width == .compact }
    private var isOpen: Bool { narrow ? menuOver : menuOpen }
    private static let side = 256.0

    private var desktop: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                if isOpen, !narrow { side.transition(.move(edge: .leading)) }
                shelves
            }
            if isOpen, narrow {
                Color.black.opacity(0.2).ignoresSafeArea().onTapGesture { toggle() }.transition(.opacity)
                side.background(Color.desk.ignoresSafeArea()).transition(.move(edge: .leading))
            }
        }
    }

    private func toggle() {
        withAnimation(.smooth(duration: 0.3)) { if narrow { menuOver.toggle() } else { menuOpen.toggle() } }
    }

    private var lever: some View {
        Button(isOpen ? "Close the menu" : "Open the menu", systemImage: "sidebar.left", action: toggle)
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(.plain)
            .frame(width: 44, height: 44).contentShape(Circle())
    }

    /// What is chosen in the menu, below the search and the plus.
    private var shelves: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if request.isEmpty {
                    if let id { heading(id) }
                    if id == nil { first } else { content }
                } else { results }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 80)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await cloud.sync()?.value }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 12) {
                if !isOpen || narrow { lever.modifier(Glass(shape: Circle())).besideWindowButtons() }
                Spacer(minLength: 0)
                finder.frame(maxWidth: 320).modifier(Glass(shape: Capsule()))
                if writes {
                    Menu { adding } label: {
                        Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(width: 44, height: 44).contentShape(Circle())
                    }
                    .buttonStyle(.plain).modifier(Glass(shape: Circle())).accessibilityLabel("Add")
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
        }
    }

    private func heading(_ id: UUID) -> some View {
        HStack(spacing: 12) {
            Text(store.folder(id)?.name ?? "").font(.title2.bold()).lineLimit(1)
            Button("Instructions for \(Provider.current.name)", systemImage: "list.clipboard") { course = true }
                .labelStyle(.iconOnly).font(.system(size: 17)).foregroundStyle(.secondary).buttonStyle(.plain)
                .frame(width: 40, height: 40).contentShape(Rectangle())
        }
    }

    /// The first page: what is pinned, and then every notebook, the last opened first.
    @ViewBuilder private var first: some View {
        pinned
        let all = store.documents(in: nil), rest = store.recent.filter { $0.pinned != true }
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                label("Last opened")
                LazyVGrid(columns: Self.columns, spacing: 26) { ForEach(rest) { cover($0) } }
            }
        }
        // Files at the top have no folder in the menu that would show them.
        if !all.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) { ForEach(all) { card($0) } }
        }
        if store.notebooks.isEmpty, all.isEmpty {
            ContentUnavailableView("Nothing here yet", systemImage: "book.closed", description: Text("The plus makes your first notebook.")).padding(.top, 60)
        }
    }

    private static let columns = [GridItem(.adaptive(minimum: 150, maximum: 250), spacing: 22, alignment: .top)]

    private func label(_ text: String) -> some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }

    /// Pinned folders and notebooks. Without any, nothing is there.
    @ViewBuilder private var pinned: some View {
        let folders = store.folders.filter { $0.pinned == true }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let notebooks = store.notebooks.filter { $0.pinned == true }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if !folders.isEmpty || !notebooks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                label("Pinned")
                if !folders.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                        ForEach(folders) { folder in
                            FolderCard(folder: folder) { path = Route.to(folder.id, in: store) }.contextMenu { menu(.folder(folder.id)) }
                        }
                    }
                }
                if !notebooks.isEmpty { LazyVGrid(columns: Self.columns, spacing: 26) { ForEach(notebooks) { cover($0) } } }
            }
        }
    }

    /// A notebook on the first page, with the folder it is in.
    private func cover(_ notebook: Notebook) -> some View {
        Button { path.append(.notebook(notebook.id)) } label: { Cover(notebook: notebook, path: store.pathName(notebook.folder)) }
            .buttonStyle(.plain)
            .draggable(Item.notebook(notebook.id).id)
            .contextMenu { menu(.notebook(notebook.id)) }
    }

    private func card(_ document: Document) -> some View {
        Button { show(document) } label: { DocumentCard(document: document, busy: fetching == document.id) }
            .buttonStyle(.plain)
            .draggable(Item.document(document.id).id)
            .contextMenu { menu(.document(document.id)) }
    }

    // MARK: The menu on the left

    private struct Branch: Identifiable {
        let folder: Folder
        let depth: Int
        let holds: Bool
        var id: UUID { folder.id }
    }

    private var closed: Set<String> { Set(folded.split(separator: " ").map(String.init)) }

    /// The folders with their folders below them, except where they are folded away.
    private var tree: [Branch] {
        var rows: [Branch] = []
        let closed = closed
        func add(_ parent: UUID?, _ depth: Int) {
            for folder in store.folders(in: parent) {
                let holds = !store.folders(in: folder.id).isEmpty
                rows.append(Branch(folder: folder, depth: depth, holds: holds))
                if holds, !closed.contains(folder.id.uuidString) { add(folder.id, depth + 1) }
            }
        }
        add(nil, 0)
        return rows
    }

    private func fold(_ id: UUID) {
        var all = closed
        if all.remove(id.uuidString) == nil { all.insert(id.uuidString) }
        withAnimation(.smooth(duration: 0.22)) { folded = all.sorted().joined(separator: " ") }
    }

    private func go(_ new: [Route]) {
        path = new
        request = ""
        if narrow, menuOver { toggle() }
    }

    private var side: some View {
        VStack(alignment: .leading, spacing: 0) {
            lever.padding(.horizontal, 10).padding(.vertical, 8).besideWindowButtons()
            ScrollView {
                LazyVStack(spacing: 2) {
                    SideRow(name: "Last opened", symbol: "clock", on: id == nil, folder: nil) { go([]) }
                        .padding(.bottom, 10)
                    ForEach(tree) { branch in
                        let id = branch.folder.id, inside = store.notebooks(in: id).count
                        SideRow(name: branch.folder.name, symbol: "folder.fill", on: self.id == id, folder: id, count: inside, depth: branch.depth,
                                fold: branch.holds ? { fold(id) } : nil, folded: closed.contains(id.uuidString)) { go(Route.to(id, in: store)) }
                            .draggable(Item.folder(id).id)
                            .contextMenu { menu(.folder(id)) }
                    }
                }
                .padding(.horizontal, 10)
            }
            Divider().padding(.horizontal, 16)
            HStack(spacing: 0) {
                Button { settings = true } label: {
                    Label("Settings", systemImage: "gearshape").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                }
                if Google.ready {
                    Button("Google Drive", systemImage: drive) { settings = true }.labelStyle(.iconOnly).frame(width: 44, height: 48).contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain).padding(.leading, 20).padding(.trailing, 8)
        }
        .frame(width: Self.side)
        .background(.white.opacity(0.5), ignoresSafeAreaEdges: [.vertical, .leading])
        .overlay(alignment: .trailing) { Rectangle().fill(.black.opacity(0.1)).frame(width: 0.5).ignoresSafeArea() }
    }

    private var drive: String { !cloud.signedIn ? "icloud.slash" : cloud.trouble != nil ? "exclamationmark.icloud" : cloud.busy ? "arrow.triangle.2.circlepath.icloud" : "checkmark.icloud" }

    // MARK: Taking it back

    private func delete(_ item: Item) {
        withAnimation { gone = store.delete(item) }
    }

    /// For a few seconds, what was deleted can be taken back.
    @ViewBuilder private var taken: some View {
        if let last = gone {
            HStack(spacing: 16) {
                Text("“\(last.name)” deleted").lineLimit(1)
                Button("Undo") {
                    withAnimation {
                        store.takeBack(last)
                        gone = nil
                    }
                }
                .fontWeight(.semibold)
            }
            .font(.subheadline)
            .padding(.horizontal, 20).frame(height: 46)
            .modifier(Glass(shape: Capsule()))
            .padding(.horizontal, 24).padding(.bottom, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: last) {
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { withAnimation { gone = nil } }
            }
        }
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
            TextField("Search", text: $request)
                .submitLabel(.search)
                .onSubmit { ask(opening: true) }
                .autocorrectionDisabled()
                .accessibilityLabel("Find")
                .accessibilityIdentifier("find")
            if asking != nil { ProgressView() }
            if !request.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { request = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).frame(height: 44)
        .onChange(of: request) {
            asking?.cancel()
            (found, best, asking, looking) = (nil, nil, nil, false)
            // Claude looks once nothing has been typed for a moment.
            ask(after: 0.8)
        }
    }

    @ViewBuilder private var content: some View {
        let all = store.documents(in: id), folders = store.folders(in: id)
        // PDFs look like notebooks, and become one when they are opened.
        let sheets = all.filter { $0.type == "application/pdf" }, documents = all.filter { $0.type != "application/pdf" }
        // At the top, the last opened ones are there already.
        let shown = id == nil ? Set(store.recent.prefix(Self.row).map(\.id)) : [], notebooks = store.notebooks(in: id).filter { !shown.contains($0.id) }
        if Cloud.reads, !cloud.signedIn {
            VStack(spacing: 14) {
                Text("Everything you write on your iPad is on your Google Drive. Sign in to see it here.").multilineTextAlignment(.center)
                GoogleButton().buttonStyle(.borderedProminent)
            }
            .padding(24).frame(maxWidth: .infinity)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
        }
        if id == nil { pinned }
        if id == nil, !store.notebooks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Last opened").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(store.recent.prefix(Self.row)) { notebook in
                            Button { open(notebook.id) } label: { Cover(notebook: notebook, path: store.pathName(notebook.folder)).frame(width: 118) }
                                .buttonStyle(.plain)
                                .draggable(Item.notebook(notebook.id).id)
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
        if !notebooks.isEmpty || !sheets.isEmpty {
            LazyVGrid(columns: Self.columns, spacing: 26) {
                ForEach(notebooks) { notebook in
                    Button { path.append(.notebook(notebook.id)) } label: { Cover(notebook: notebook) }
                        .buttonStyle(.plain)
                        .draggable(Item.notebook(notebook.id).id)
                        .contextMenu { menu(.notebook(notebook.id)) }
                }
                ForEach(sheets) { document in
                    Button { show(document) } label: { SheetCover(document: document, busy: fetching == document.id) }
                        .buttonStyle(.plain)
                        .draggable(Item.document(document.id).id)
                        .contextMenu { menu(.document(document.id)) }
                }
            }
        }
        if !documents.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], spacing: 14) {
                ForEach(documents) { card($0) }
            }
        }
        if !writes, cloud.signedIn, folders.isEmpty, notebooks.isEmpty, all.isEmpty, id != nil || store.notebooks.isEmpty {
            Text(cloud.busy ? "Looking at your Drive…" : cloud.trouble ?? "Nothing here yet.")
                .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
        }
    }

    @ViewBuilder private var results: some View {
        if let found {
            VStack(alignment: .leading, spacing: 0) {
                if found.isEmpty { Text("Nothing like that in your notebooks.").foregroundStyle(.secondary) }
                ForEach(found) { hit in
                    Button { open(hit) } label: { HitRow(hit: hit) }.buttonStyle(.plain)
                    if hit != found.last { Divider().padding(.leading, 46) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    @ToolbarContentBuilder private var tools: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if id != nil { Button("Instructions for \(Provider.current.name)", systemImage: "list.clipboard") { course = true } }
            if writes {
                Menu { adding } label: { Label("Add", systemImage: "plus") }
            }
            if Google.ready {
                Button("Google Drive", systemImage: drive) { settings = true }
            }
            Button("Settings", systemImage: "gearshape") { settings = true }
        }
    }

    @ViewBuilder private var adding: some View {
        Button("New notebook", systemImage: "book.closed") { start(.notebook) }
        Button("New whiteboard", systemImage: "scribble.variable") { start(.board) }
        Button("New folder", systemImage: "folder.badge.plus") { start(.folder) }
        Button("Import file", systemImage: "square.and.arrow.down") { importing = true }
    }

    @ViewBuilder private func menu(_ item: Item) -> some View {
        if writes {
            if case .folder(let id) = item {
                Button("Open", systemImage: "folder") { path = Route.to(id, in: store) }
                Button("New folder inside", systemImage: "folder.badge.plus") { start(.inside(id)) }
            }
            if case .document = item {} else {
                let on = store.pinned(item)
                Button(on ? "Unpin" : "Pin", systemImage: on ? "pin.slash" : "pin") { withAnimation { store.pin(item, !on) } }
            }
            Button("Rename", systemImage: "pencil") {
                name = store.name(item)
                prompt = .rename(item)
            }
            Button("Move to…", systemImage: "folder") { moving = item }
            if case .notebook = item { Button("Typed, in LaTeX", systemImage: "function") { copying = item } }
            Button("Delete", systemImage: "trash", role: .destructive) {
                // A notebook can be taken back, so nothing is asked first.
                if case .notebook = item { delete(item) } else { deleting = item }
            }
        }
    }

    // MARK: Doing it

    private var title: String {
        switch prompt {
        case .notebook: "New notebook"
        case .board: "New whiteboard"
        case .folder, .inside: "New folder"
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
        case .board: path.append(.notebook(store.add(name.isEmpty ? "Whiteboard" : name, in: id, board: true).id))
        case .folder: withAnimation { _ = store.addFolder(name.isEmpty ? "Folder" : name, in: id) }
        case .inside(let parent): withAnimation { _ = store.addFolder(name.isEmpty ? "Folder" : name, in: parent) }
        case .rename(let item): if !name.isEmpty { store.rename(item, to: name) }
        }
    }

    private func warning(_ item: Item) -> String {
        switch item {
        case .notebook: return "It stays in the trash, in Settings, for 30 days."
        case .document(let id): return id.hasPrefix("new-") ? "It isn't on Drive yet, so it will be gone for good." : "It goes to the bin of your Google Drive."
        case .folder(let id):
            let all = store.inside(id), books = store.notebooks.filter { $0.folder.map(all.contains) ?? false }.count
            return books == 0 ? "And everything in it." : "And everything in it. Its \(books) notebook\(books == 1 ? "" : "s") will stay in the trash, in Settings, for 30 days."
        }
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

    /// Has Claude look for it, or, without a key, goes by the names.
    private func ask(opening: Bool = false, after pause: Double = 0) {
        let request = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        opens = opening
        if opening, let best { return open(best) }
        // It is on its way already, or nothing was clearly meant.
        if opening, looking || found != nil { return }
        asking?.cancel()
        let finder = Finder(store: store, reading: reading)
        guard Key.saved != nil else {
            found = finder.named(request)
            return
        }
        asking = Task {
            defer { if !Task.isCancelled { (asking, looking) = (nil, false) } }
            do {
                if pause > 0 { try await Task.sleep(for: .seconds(pause)) }
                looking = true
                let answer = try await finder.ask(request)
                try Task.checkCancellation()
                (found, best) = (answer.found, answer.open)
                if opens, let best { open(best) }
            } catch {
                guard !Task.isCancelled else { return }
                found = finder.named(request)
                if opens { trouble = error.localizedDescription }
            }
        }
    }

    private func show(_ document: Document) {
        guard fetching == nil else { return }
        fetching = document.id
        Task {
            do {
                let file = try await cloud.file(document)
                if writes, document.type == "application/pdf" {
                    path.append(.notebook(try await store.write(on: document, at: file).id))
                } else if Papers.slides(file) {
                    if writes, let old = store.twin(of: file) {
                        open(old.id)
                    } else if writes {
                        // The slides stay on Drive as they are, and the notebook lies beside them.
                        let new = try await store.importPages(file, in: document.folder)
                        store.update(new.id) { $0.name = (document.name as NSString).deletingPathExtension }
                        open(new.id)
                    } else {
                        let pdf = file.deletingPathExtension().appendingPathExtension("pdf")
                        if !FileManager.default.fileExists(atPath: pdf.path) { try Disk.write(await Papers.read(file).pdf, to: pdf) }
                        opened = Opened(url: pdf)
                    }
                } else if file.pathExtension.lowercased() == "pdf" {
                    opened = Opened(url: file)
                } else {
                    shown = file
                }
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

/// A line of the menu on the left. Things can be dropped on it.
private struct SideRow: View {
    let name: String
    let symbol: String
    let on: Bool
    let folder: UUID?
    var count = 0
    var depth = 0
    /// Folds the folders inside away, where there are any.
    var fold: (() -> Void)?
    var folded = false
    let go: () -> Void
    @State private var over = false

    var body: some View {
        HStack(spacing: 0) {
            // The arrow is a button of its own beside the name.
            if let fold {
                Button(folded ? "Unfold" : "Fold", systemImage: "chevron.right", action: fold)
                    .labelStyle(.iconOnly).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(folded ? 0 : 90))
                    .frame(width: 26, height: 42).contentShape(Rectangle())
            } else { Color.clear.frame(width: 26, height: 42) }
            Button(action: go) {
                HStack(spacing: 10) {
                    Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(.tint).frame(width: 22)
                    Text(name).font(.subheadline.weight(on ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 4)
                    if count > 0 { Text("\(count)").font(.footnote).monospacedDigit().foregroundStyle(.secondary) }
                }
                .frame(height: 42).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, Double(min(depth, 6)) * 16).padding(.trailing, 12)
        .background(over ? Color.accentColor.opacity(0.22) : on ? Color.black.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 11))
        .contentShape(RoundedRectangle(cornerRadius: 11))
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
        case "application/vnd.google-apps.presentation", "application/vnd.openxmlformats-officedocument.presentationml.presentation": ("play.rectangle.fill", .orange)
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

/// A PDF that lies on Drive and wasn't opened yet.
private struct SheetCover: View {
    let document: Document
    let busy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Color.white
                .aspectRatio(840 / 1188, contentMode: .fit)
                .overlay {
                    if busy { ProgressView() } else { Image(systemName: "doc.richtext").font(.system(size: 34, weight: .light)).foregroundStyle(.secondary) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
            Text((document.name as NSString).deletingPathExtension).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
        }
        .contentShape(Rectangle())
    }
}

struct Cover: View {
    let notebook: Notebook
    var path: String?
    @State private var picture: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Color.white
                .aspectRatio(840 / 1188, contentMode: .fit)
                .overlay(alignment: .top) { if let picture { Image(uiImage: picture).resizable().scaledToFit() } }
                .overlay(alignment: .bottomTrailing) {
                    // An empty whiteboard would look like an empty notebook.
                    if notebook.isBoard {
                        Image(systemName: "scribble.variable").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32).background(.tint, in: Circle()).padding(8)
                            .accessibilityLabel("Whiteboard")
                    }
                }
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
            if let new = await Studio.picture(notebook, notebook.pages[min(notebook.open, notebook.pages.count - 1)], scale: 0.6) { picture = new }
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
                // Behind the bar are words for finding it.
                if !hit.detail.isEmpty { Text(hit.detail.components(separatedBy: " | ")[0]).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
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
