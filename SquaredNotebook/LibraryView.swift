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
            .onAppear { Look.use() }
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
            // A scan has no name of its own yet.
            if file.lastPathComponent.hasPrefix(Scanner.name) { store.update(new.id, quietly: true) { $0.quick = true } }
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

    private enum Prompt { case notebook, board, folder, top, inside(UUID), rename(Item) }
    @State private var prompt: Prompt?
    @State private var name = ""
    @State private var moving: Item?
    @State private var deleting: Item?
    @State private var importing = false
    @State private var scanning = false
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
    @State private var paper: Shown?
    @State private var copying: Item?
    @State private var organizing = false
    @FocusState private var typing: Bool
    private let home = Home.shared
    @Environment(\.horizontalSizeClass) private var width

    private struct Shown: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var writes: Bool { !Cloud.reads }
    /// So many of the last opened are at the top.
    private static let row = 8
    private static let last = 3

    var body: some View {
        page
            .overlay(alignment: .bottom) { taken }
            .sheet(isPresented: $settings) { SettingsView() }
            .sheet(isPresented: $organizing) { OrganizeView() }
            .sheet(isPresented: $course) { if let id { CourseView(folder: id) } }
            .sheet(item: $moving) { MoveView(item: $0) }
            .quickLookPreview($shown)
            .fullScreenCover(item: $paper) { DocumentView(url: $0.url) }
            .modifier(Importing(files: $picked, folder: id, path: $path))
            .sheet(item: $copying) { if case .notebook(let id) = $0 { CopyView(id: id).presentationSizing(.page) } }
            .onChange(of: id) {
                request = ""
                home.low = false
            }
            .fullScreenCover(isPresented: $scanning) {
                Scanner { result in
                    do { picked = [try result.get()] } catch { trouble = error.localizedDescription }
                }
                .ignoresSafeArea()
            }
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
                finder.background(Color.card, in: RoundedRectangle(cornerRadius: 14))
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
    private var isOpen: Bool { home.isOpen(narrow) }

    private var desktop: some View { Split(home: home, narrow: narrow, side: side, main: shelves) }

    private var lever: some View {
        Button(isOpen ? "Close the menu" : "Open the menu", systemImage: "sidebar.left") { home.toggle(narrow) }
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Large())
    }

    /// The whole circle is the button.
    private struct Large: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.frame(width: 44, height: 44).contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.86 : 1)
                .animation(.spring(duration: 0.35, bounce: 0.5), value: configuration.isPressed)
                .modifier(Near(lift: 1.12))
        }
    }

    /// What is chosen in the menu, under a header that stays.
    private var shelves: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if request.isEmpty {
                        if id == nil { first }
                        storage
                    } else { results }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26).padding(.top, 122).padding(.bottom, 80)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await cloud.sync()?.value }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 18 } action: { _, low in
                withAnimation(.glide) { home.low = low }
            }
            // Another folder comes in softly, from its top.
            .id(id)
            .transition(.opacity)
            header
        }
    }

    /// The name of the page, the search and the plus. When the page is moved up, the name goes up between the
    /// buttons, and the search becomes a button too.
    private var header: some View {
        let low = home.low, seeking = home.seeking || typing || !request.isEmpty, short = low && !seeking, leading = !isOpen || narrow
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 12) {
                if leading { lever.modifier(Glass(shape: Circle(), lively: true)).besideWindowButtons().transition(.scale(scale: 0.6).combined(with: .opacity)) }
                search(short)
                    .frame(maxWidth: short ? 44 : .infinity)
                    .modifier(Glass(shape: Capsule(), lively: true))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if id != nil {
                    Button("Instructions for \(Provider.current.name)", systemImage: "list.clipboard") { course = true }
                        .labelStyle(.iconOnly).font(.system(size: 17, weight: .medium)).buttonStyle(Large())
                        .modifier(Glass(shape: Circle(), lively: true))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                if writes {
                    Menu { adding } label: {
                        Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(width: 44, height: 44).contentShape(Circle()).modifier(Near(lift: 1.12))
                    }
                    .buttonStyle(.plain).modifier(Glass(shape: Circle(), lively: true)).accessibilityLabel("Add")
                }
            }
            HStack(spacing: 12) {
                Image(systemName: id == nil ? "house" : "folder").font(.system(size: 24, weight: .medium))
                Text(id.map { store.folder($0)?.name ?? "" } ?? "Main").font(.largeTitle.bold()).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 44)
            .scaleEffect(low ? 0.6 : 1, anchor: .leading)
            .offset(x: low ? (leading ? 58 : 6) : 6, y: low ? 0 : 56)
            .opacity(low && seeking ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .background(alignment: .top) {
            // What is moved up fades away under it.
            LinearGradient(stops: [.init(color: .desk, location: 0), .init(color: .desk.opacity(0.92), location: 0.6), .init(color: .desk.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: low ? 84 : 128)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    /// The search, or only its sign when there is no room for more.
    @ViewBuilder private func search(_ short: Bool) -> some View {
        if short {
            Button("Search", systemImage: "magnifyingglass") {
                withAnimation(.glide) { home.seeking = true }
                // The field has to be there before it can be typed in.
                Task { typing = true }
            }
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Large())
            .transition(.opacity)
        } else {
            finder
                .focused($typing)
                .onChange(of: typing) { if !typing { withAnimation(.glide) { home.seeking = false } } }
                .transition(.opacity)
        }
    }

    /// On the main page, the three notebooks that were open last come before everything else.
    @ViewBuilder private var first: some View {
        if !store.notebooks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                label("Last opened")
                Tiles { ForEach(store.recent.prefix(Self.last)) { cover($0, path: store.pathName($0.folder)) } }
            }
            label("Folders and notebooks").padding(.bottom, -12)
        } else if store.folders.isEmpty, store.documents.isEmpty {
            ContentUnavailableView("Nothing here yet", systemImage: "book.closed", description: Text("The plus makes your first notebook.")).padding(.top, 60)
        }
    }

    /// Everything that lies in this place, side by side: folders, notebooks and other files.
    private var storage: some View {
        Tiles {
            ForEach(store.folders(in: id)) { folder in
                Button { go(Route.to(folder.id, in: store)) } label: { FolderTile(folder: folder) }
                    .buttonStyle(Springy())
                    .draggable(Item.folder(folder.id).id)
                    .contextMenu { menu(.folder(folder.id)) }
            }
            ForEach(store.notebooks(in: id)) { cover($0) }
            ForEach(store.documents(in: id)) { card($0) }
        }
    }

    private func label(_ text: String) -> some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }

    private func named<Each>(_ things: [Each], _ name: KeyPath<Each, String>) -> [Each] {
        things.sorted { $0[keyPath: name].localizedStandardCompare($1[keyPath: name]) == .orderedAscending }
    }

    private var pinnedFolders: [Folder] { named(store.folders.filter { $0.pinned == true }, \.name) }
    private var pinnedNotebooks: [Notebook] { named(store.notebooks.filter { $0.pinned == true }, \.name) }

    private func cover(_ notebook: Notebook, path place: String? = nil) -> some View {
        Button { path.append(.notebook(notebook.id)) } label: { Cover(notebook: notebook, path: place) }
            .buttonStyle(Springy())
            .draggable(Item.notebook(notebook.id).id)
            .contextMenu { menu(.notebook(notebook.id)) }
    }

    private func card(_ document: Document) -> some View {
        Button { show(document) } label: { DocumentTile(document: document, busy: fetching == document.id) }
            .buttonStyle(Springy())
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

    /// The folders, and below those that were opened their own folders.
    private var tree: [Branch] {
        var rows: [Branch] = []
        let opened = home.unfolded
        func add(_ parent: UUID?, _ depth: Int) {
            for folder in store.folders(in: parent) {
                let holds = !store.folders(in: folder.id).isEmpty
                rows.append(Branch(folder: folder, depth: depth, holds: holds))
                if holds, opened.contains(folder.id) { add(folder.id, depth + 1) }
            }
        }
        add(nil, 1)
        return rows
    }

    private func fold(_ id: UUID) {
        withAnimation(.glide) { if home.unfolded.remove(id) == nil { home.unfolded.insert(id) } }
    }

    private func go(_ new: [Route]) {
        // On an iPhone, a folder is a page of its own.
        guard LibraryView.pad else { return path = new }
        withAnimation(.smooth(duration: 0.35)) {
            path = new
            request = ""
            home.low = false
        }
        if narrow, home.over { home.toggle(true) }
    }

    /// The main page, what is pinned, all folders, and the settings below.
    private var side: some View {
        VStack(alignment: .leading, spacing: 0) {
            lever.padding(.horizontal, 12).padding(.vertical, 8).besideWindowButtons()
            ScrollView {
                VStack(spacing: 2) {
                    SideRow(name: "Main", symbol: "house", on: id == nil, folder: nil, drops: true) { go([]) }
                    pins
                    folderRows
                }
                .padding(.horizontal, 10).padding(.bottom, 20)
            }
            VStack(spacing: 2) {
                if writes { SideRow(name: "Organize", symbol: "", mark: true) { organizing = true } }
                SideRow(name: "Settings", symbol: "gearshape") { settings = true }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
        }
    }

    @ViewBuilder private var pins: some View {
        let folders = pinnedFolders, notebooks = pinnedNotebooks, count = folders.count + notebooks.count
        let flip = { withAnimation(.glide) { home.pinsOpen.toggle() } }
        SideRow(name: "Pinned", symbol: "pin", count: count, fold: count > 0 ? flip : nil, folded: !home.pinsOpen, go: flip)
        if home.pinsOpen {
            ForEach(folders) { folder in
                SideRow(name: folder.name, symbol: "folder", folder: folder.id, depth: 1, drops: true) { go(Route.to(folder.id, in: store)) }
                    .contextMenu { menu(.folder(folder.id)) }
                    .transition(.opacity)
            }
            ForEach(notebooks) { notebook in
                SideRow(name: notebook.name, symbol: notebook.isBoard ? "scribble.variable" : "book.closed", depth: 1) { open(notebook.id) }
                    .contextMenu { menu(.notebook(notebook.id)) }
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder private var folderRows: some View {
        let count = store.folders(in: nil).count, flip = { withAnimation(.glide) { home.foldersOpen.toggle() } }
        SideRow(name: "Folders", symbol: "folder", on: id != nil && !home.foldersOpen, count: count, fold: count > 0 ? flip : nil, folded: !home.foldersOpen, add: writes ? { start(.top) } : nil, go: flip)
        if home.foldersOpen {
            ForEach(tree) { branch in
                let id = branch.folder.id
                SideRow(name: branch.folder.name, symbol: "folder", on: self.id == id, folder: id, count: store.notebooks(in: id).count, depth: branch.depth, drops: true,
                        fold: branch.holds ? { fold(id) } : nil, folded: !home.unfolded.contains(id)) { go(Route.to(id, in: store)) }
                    .draggable(Item.folder(id).id)
                    .contextMenu { menu(.folder(id)) }
                    .transition(.opacity)
            }
        }
    }

    // MARK: Taking it back

    private func delete(_ item: Item) {
        let gone = withAnimation(.glide) { store.delete(item) }
        guard let gone else { return }
        home.say("“\(gone.name)” deleted") { store.takeBack(gone) }
    }

    /// For a few seconds, what was done can be taken back.
    @ViewBuilder private var taken: some View {
        if let word = home.word {
            HStack(spacing: 16) {
                Text(word.text).lineLimit(2)
                if let undo = word.undo {
                    Button("Undo") {
                        withAnimation(.glide) {
                            undo()
                            home.word = nil
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 20).frame(minHeight: 46)
            .modifier(Glass(shape: Capsule(), lively: true))
            .padding(.horizontal, 24).padding(.bottom, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: word.id) {
                try? await Task.sleep(for: .seconds(7))
                if !Task.isCancelled, home.word?.id == word.id { withAnimation(.glide) { home.word = nil } }
            }
        }
    }

    // MARK: The parts

    /// The way here. Each step can be tapped, and things can be dropped on it.
    private var crumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Crumb(name: "Main", folder: nil) { path = [] }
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
            TextField(Key.saved == nil ? "Search" : "Ask \(Provider.current.name) to find anything", text: $request)
                .submitLabel(.search)
                .onSubmit { ask(opening: true) }
                .autocorrectionDisabled()
                .accessibilityLabel("Find")
                .accessibilityIdentifier("find")
            if asking != nil { ProgressView() }
            if !request.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { request = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
            // Whoever looks for it.
            if Key.saved != nil { Mark(size: 22).accessibilityHidden(true) }
        }
        .padding(.horizontal, 14).frame(height: 44)
        .onChange(of: request) {
            asking?.cancel()
            (found, best, asking, looking) = (nil, nil, nil, false)
            // Claude looks once nothing has been typed for a moment.
            ask(after: 0.8)
        }
    }

    /// On an iPhone: what is pinned, the last opened in a row, and everything in this place.
    @ViewBuilder private var content: some View {
        if Cloud.reads, !cloud.signedIn {
            VStack(spacing: 14) {
                Text("Everything you write on your iPad is on your Google Drive. Sign in to see it here.").multilineTextAlignment(.center)
                GoogleButton().buttonStyle(.borderedProminent)
            }
            .padding(24).frame(maxWidth: .infinity)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
        }
        if id == nil, !pinnedFolders.isEmpty || !pinnedNotebooks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                label("Pinned")
                Tiles {
                    ForEach(pinnedFolders) { folder in
                        Button { go(Route.to(folder.id, in: store)) } label: { FolderTile(folder: folder) }.buttonStyle(Springy()).contextMenu { menu(.folder(folder.id)) }
                    }
                    ForEach(pinnedNotebooks) { cover($0, path: store.pathName($0.folder)) }
                }
            }
        }
        if id == nil, !store.notebooks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                label("Last opened")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(store.recent.prefix(Self.row)) { cover($0, path: store.pathName($0.folder)).frame(width: 118) }
                    }
                    .padding(.vertical, 4)
                }
                .scrollClipDisabled()
            }
        }
        storage
        if !writes, cloud.signedIn, store.folders(in: id).isEmpty, store.notebooks(in: id).isEmpty, store.documents(in: id).isEmpty, id != nil || store.notebooks.isEmpty {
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
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    @ToolbarContentBuilder private var tools: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if id != nil { Button("Instructions for \(Provider.current.name)", systemImage: "list.clipboard") { course = true } }
            if writes {
                Menu { adding } label: { Label("Add", systemImage: "plus") }
            }
            Button("Settings", systemImage: "gearshape") { settings = true }
        }
    }

    @ViewBuilder private var adding: some View {
        Button("Quick note", systemImage: "square.and.pencil") { path.append(.notebook(store.quick(in: id).id)) }
        Button("Notebook", systemImage: "book.closed") { start(.notebook) }
        Button("Whiteboard", systemImage: "scribble.variable") { start(.board) }
        if id == nil {
            Button("Folder", systemImage: "folder.badge.plus") { start(.folder) }
        } else {
            Button("Folder in here", systemImage: "folder.badge.plus") { start(.folder) }
            Button("Folder on Main", systemImage: "house") { start(.top) }
        }
        Divider()
        Button("Import", systemImage: "square.and.arrow.down") { importing = true }
        if Scanner.works { Button("Scan", systemImage: "doc.viewfinder") { scanning = true } }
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
        case .folder, .top, .inside: "New folder"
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
        case .folder: make(name, in: id)
        case .top: make(name, in: nil)
        case .inside(let parent): make(name, in: parent)
        case .rename(let item): if !name.isEmpty { store.rename(item, to: name) }
        }
    }

    /// The menu shows the new folder at once.
    private func make(_ folder: String, in parent: UUID?) {
        withAnimation(.glide) {
            _ = store.addFolder(folder.isEmpty ? "Folder" : folder, in: parent)
            home.foldersOpen = true
            if let parent { home.unfolded.formUnion(store.path(parent).map(\.id)) }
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
                        paper = Shown(url: pdf)
                    }
                } else if file.pathExtension.lowercased() == "pdf" {
                    paper = Shown(url: file)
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
struct Dropping: ViewModifier {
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
            .background(over ? Color.accentColor.opacity(0.25) : .card, in: Capsule())
            .modifier(Dropping(folder: folder, over: $over))
    }
}

/// A line of the menu on the left: a sign in lines, the name, how many, and an arrow where something is folded away.
private struct SideRow: View {
    let name: String
    let symbol: String
    var on = false
    var folder: UUID?
    var count = 0
    var depth = 0
    /// Things can be dropped on it.
    var drops = false
    var fold: (() -> Void)?
    var folded = false
    /// Makes a new one.
    var add: (() -> Void)?
    /// The sign is that of whoever answers.
    var mark = false
    let go: () -> Void
    @State private var over = false
    @State private var near = false
    @Environment(\.slim) private var slim

    var body: some View {
        if drops { row.modifier(Dropping(folder: folder, over: $over)) } else { row }
    }

    private var row: some View {
        HStack(spacing: 0) {
            Button(action: go) {
                HStack(spacing: 12) {
                    Group { if mark { Mark(size: 22) } else { Image(systemName: symbol).font(.system(size: 18)) } }.frame(width: 26)
                    Text(name).font(.body.weight(depth == 0 ? .medium : .regular)).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    if count > 0, !slim { Text("\(count)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary).padding(.trailing, 6) }
                }
                .frame(height: 46).contentShape(Rectangle())
            }
            if let add, !slim {
                Button("New folder", systemImage: "plus", action: add).labelStyle(.iconOnly).font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.tint).frame(width: 36, height: 46).contentShape(Rectangle())
            }
            // The arrow is a button of its own beside the name.
            if let fold {
                Button(folded ? "Unfold" : "Fold", systemImage: "chevron.right", action: fold)
                    .labelStyle(.iconOnly).font(.system(size: 14, weight: .semibold)).foregroundStyle(.tint)
                    .rotationEffect(.degrees(folded ? 0 : 90))
                    .frame(width: slim ? 26 : 34, height: 46).contentShape(Rectangle())
            } else { Color.clear.frame(width: slim ? 8 : 34, height: 46) }
        }
        .buttonStyle(Springy(depth: 0.96, lift: 1))
        .padding(.leading, 12 + Double(min(depth, 6)) * (slim ? 6 : 16))
        .background(over ? Color.accentColor.opacity(0.3) : .primary.opacity(on ? 0.13 : near ? 0.07 : 0), in: Capsule())
        .contentShape(Capsule())
        .scaleEffect(near ? 1.02 : 1)
        .animation(.spring(duration: 0.28), value: near)
        .onContinuousHover { near = $0.isNear }
    }
}

private struct HitRow: View {
    let hit: Hit

    private var symbol: String {
        switch hit.kind {
        case .folder: "folder"
        case .notebook: "book.closed"
        case .page: "square.grid.3x3"
        case .document: "doc"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).frame(width: 30)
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
                        Image(systemName: row.folder == nil ? "house" : "folder").foregroundStyle(.primary)
                        Text(row.folder?.name ?? "Main").foregroundStyle(.primary)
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
