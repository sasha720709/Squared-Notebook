import PencilKit
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

enum Route: Hashable {
    case folder(UUID), notebook(UUID)
    /// On an iPhone: the page with the notes, and a new note for a folder. It is made once something stands in it.
    case notes, note(UUID, UUID?)

    @MainActor static func to(_ folder: UUID?, in store: Store) -> [Route] { store.path(folder).map { .folder($0.id) } }

    /// Where the way out of a notebook leads: to its folder, or to the notes if it was opened there.
    @MainActor static func out(of id: UUID, _ path: [Route], in store: Store) -> [Route] { path.first == .notes ? [.notes] : to(store[id]?.folder, in: store) }
}

struct LibraryView: View {
    @Environment(Store.self) private var store
    /// On an iPhone: the folders and the notebook on top of each other.
    @State private var path: [Route] = Note.offered && Phone.here ? [.notes] : []
    /// On an iPad: the folder beside the menu, and the notebook that lies over both.
    @State private var folder: UUID?
    @State private var open: [Route] = []
    @State private var arrived: [URL] = []
    /// Files that another app has opened here. First it is asked where they go.
    @State private var asked: [URL] = []
    /// What is open in this window.
    @State private var tabs = Tabs()
    /// The round button of this window.
    @State private var talk = Talk()
    /// The files over the open notebook.
    @State private var drawer = Drawer()
    @Environment(\.scenePhase) private var phase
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
            .modifier(Announcing())
            .modifier(TellingTally())
            .modifier(Welcoming(away: (Self.pad ? open : path).contains { if case .notebook = $0 { true } else { false } }))
            .modifier(Moved())
            .modifier(Called(path: Self.pad ? way : $path))
            .environment(tabs)
            .environment(talk)
            .onAppear {
                tabs.begin()
                Look.use()
            }
            // Classic leaves the switches green, as the system has them.
            .tint(ColorTheme.now == .classic ? nil : Color.vivid)
            .onOpenURL { if $0.isFileURL { if Asking.can { asked.append($0) } else { arrived.append($0) } } }
            .background { Turning().ignoresSafeArea().accessibilityHidden(true) }
            // What was put down in the share menu of another app meanwhile.
            .onChange(of: phase, initial: true) { if phase == .active { arrived += Handed.take() } }
            .onReceive(NotificationCenter.default.publisher(for: Handed.came)) { _ in if phase == .active { arrived += Handed.take() } }
            .modifier(Asking(files: $asked, chosen: $arrived))
            .modifier(Telling())
            .modifier(Importing(files: $arrived, folder: Self.pad ? store.folder(folder)?.id : path.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last, path: Self.pad ? way : $path))
    }

    private var desktop: some View {
        Pile(path: $open) {
            // A folder that was deleted leads back to the first page.
            FolderView(id: store.folder(folder)?.id, path: way)
                .navigationDestination(for: Route.self) { route in
                    if case .notebook(let id) = route { NotebookView(id: id, path: way).id(id) }
                }
        }
        .overlay { DrawerView(drawer: drawer) { new in
            var plain = Transaction()
            // From one notebook to another without passing the folder.
            plain.disablesAnimations = true
            withTransaction(plain) { way.wrappedValue = new }
        } }
        .background { DrawerPull(drawer: drawer, on: !open.isEmpty) { store[book]?.folder }.accessibilityHidden(true) }
        .onChange(of: open.isEmpty) { if open.isEmpty { drawer.drop() } }
        // The first swipe from the edge is the app's own, where iPadOS has one there too.
        .defersSystemGestures(on: open.isEmpty ? [] : .leading)
    }

    /// The open notebook.
    private var book: UUID { if case .notebook(let id) = open.last { id } else { UUID() } }

    private var phone: some View {
        Pile(path: $path) {
            FolderView(id: nil, path: $path)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .folder(let id): FolderView(id: id, path: $path)
                    case .notebook(let id): BookView(id: id, path: $path).id(id)
                    case .notes: FolderView(id: nil, path: $path, notes: true)
                    case .note(let id, let folder): NoteView(id: id, folder: folder, path: $path).id(id)
                    }
                }
        }
    }
}

/// Is there while a file becomes pages. Most are there at once, so it only comes when one takes longer.
struct Preparing: View {
    let file: URL
    @State private var late = false

    var body: some View {
        ZStack {
            if late {
                HStack(spacing: 11) {
                    ProgressView()
                    Text(Papers.slides(file) ? "Preparing the slides…" : "One moment…").font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
                .modifier(Glass(shape: Capsule()))
                .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .task {
            try? await Task.sleep(for: .seconds(0.5))
            if !Task.isCancelled { withAnimation { late = true } }
        }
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
    @State private var preparing: URL?
    /// Whether one that was imported opens by itself.
    @AppStorage("import.opens") private var opening = true

    func body(content: Content) -> some View {
        content
            .onChange(of: files) { if !files.isEmpty { take() } }
            .overlay { if let preparing { Preparing(file: preparing) } }
            .alert("“\(twin?.notebook.name ?? "")” is already here", isPresented: Binding(get: { twin != nil }, set: { if !$0 { twin = nil } }), presenting: twin) { twin in
                Button("Open it") {
                    done(twin.file)
                    open(twin.notebook.id)
                }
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
            var twins = 0, zips: [URL] = []
            // Several files for one notebook come one behind the other.
            var last: [UUID: UUID] = [:]
            for file in all {
                // Looking whether it is here already can take a while too, if it is large or still in iCloud.
                preparing = file
                defer { preparing = nil }
                if await Mover.fits(file) {
                    zips.append(file)
                } else if case .book(let id)? = Asking.wish(file)?.goal, store[id] != nil {
                    last[id] = await lay(file, into: id, behind: last[id], opens: all.count == 1)
                } else if let old = await store.twin(of: file) {
                    if all.count == 1 { twin = (file, old) } else {
                        twins += 1
                        done(file)
                    }
                } else {
                    await add(file, opens: all.count == 1)
                }
            }
            if !zips.isEmpty { Mover.shared.start(zips, in: folder, store) { [zips] in zips.forEach(done) } }
            if twins > 0, trouble == nil { trouble = twins == 1 ? String(localized: "One of the files was here already, so it wasn't imported again.") : String(localized: "\(twins) of the files were here already, so they weren't imported again.") }
        }
    }

    private func add(_ file: URL, opens: Bool = true) async {
        preparing = file
        defer {
            preparing = nil
            done(file)
        }
        do {
            let wish = Asking.wish(file)
            // The folder that is open, unless another one was chosen. One that is gone by now is the main page.
            let folder: UUID? = switch wish?.goal {
            case nil: self.folder
            case .folder(let id): store.folder(id)?.id
            case .ai, .book: nil
            }
            guard Papers.fits(file) else { return try await store.fetch(file, into: folder) }
            let new = try await store.importPages(file, in: folder, named: wish?.name)
            Tally.did("pdf")
            if wish?.goal == .ai { Organizer.house(new.id, naming: wish?.name == nil, store) }
            // A scan has no name of its own yet.
            if file.lastPathComponent.hasPrefix(Scanner.name) { store.update(new.id, quietly: true) { $0.quick = true } }
            if opens, opening { return open(new.id) }
            if opens { Home.shared.say("“\(new.name)” imported") }
            Task { await reading.read(new.id) }
        } catch { trouble = error.localizedDescription }
    }

    /// The pages go into a notebook that is there. Returns the last of them.
    private func lay(_ file: URL, into id: UUID, behind last: UUID?, opens: Bool) async -> UUID? {
        preparing = file
        defer {
            preparing = nil
            done(file)
        }
        do {
            guard let new = try await store.addPages(file, to: id, behind: last), let book = store[id] else { return last }
            if opens, opening { open(id) } else { Home.shared.say("Added to “\(book.name)”") }
            // One that is open is read when it is closed.
            if !store.inUse.contains(id) { Task { await reading.read(id) } }
            return new
        } catch {
            trouble = error.localizedDescription
            return last
        }
    }

    private func open(_ notebook: UUID) { path = Route.to(store[notebook]?.folder, in: store) + [.notebook(notebook)] }

    /// iOS leaves a copy of what another app handed over, which nobody needs afterwards.
    private func done(_ file: URL) {
        if file.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: file) }
        Handed.done(file)
        Asking.wishes[file] = nil
    }
}

/// Another app has opened a file here: the same choice as in the share menu, in a small window.
private struct Asking: ViewModifier {
    @Binding var files: [URL]
    @Binding var chosen: [URL]
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var width
    @Doer(.naming) private var namer
    @State private var choice: Choice?
    /// They are taken in once the window is gone: a question about one of them could not come while it goes.
    @State private var waiting: [URL] = []

    /// What was chosen here, until the file is in.
    static var wishes: [URL: Wish] = [:]
    /// What was chosen for a file, here or in the share menu.
    static func wish(_ file: URL) -> Wish? { wishes[file] ?? Handed.wish(file) }

    /// Not while something else lies over everything: then this window would never be seen.
    static var can: Bool {
        guard !First.shared.open else { return false }
        guard let over = Front.window?.rootViewController?.presentedViewController else { return true }
        return over.isBeingDismissed || shown
    }
    private static var shown = false

    func body(content: Content) -> some View {
        content
            .onChange(of: files) { if !files.isEmpty { ask() } }
            .sheet(isPresented: Binding(get: { choice != nil }, set: { if !$0 { end() } }), onDismiss: {
                chosen += waiting
                waiting = []
            }) {
                if let choice {
                    Window(choice: choice, close: end) { save(choice) }.modifier(SmallWindow(width: width == .compact ? nil : 480))
                }
            }
    }

    /// Follows what is chosen in it by itself.
    private struct Window: View {
        let choice: Choice
        let close: () -> Void
        let save: () -> Void

        var body: some View {
            VStack(spacing: 16) {
                PaneHead(title: "Import", action: "Save", ready: choice.ready, close: close, act: save)
                Choosing(choice: choice, most: 330)
            }
            .tint(ColorTheme.now == .classic ? nil : Color.vivid)
        }
    }

    private func ask() {
        // A whole library in a zip keeps its own folders.
        let those = files.filter(Papers.fits), others = files.filter { !Papers.fits($0) }
        files = []
        chosen += others
        guard !those.isEmpty else { return }
        let new = those.map { Choice.File(id: $0.absoluteString, name: $0.deletingPathExtension().lastPathComponent) }
        // Several come one after the other.
        if let choice { choice.files += new } else {
            choice = Choice(Rack(store, namer), new)
            Self.shown = true
        }
    }

    private func save(_ choice: Choice) {
        let all = choice.files.compactMap { file in URL(string: file.id).map { ($0, choice.wish(file)) } }
        for (file, wish) in all { Self.wishes[file] = wish }
        Rack.keep(choice.goal)
        waiting += all.map(\.0)
        (self.choice, Self.shown) = (nil, false)
    }

    /// Nothing is taken in.
    private func end() {
        for file in choice?.files ?? [] {
            if let url = URL(string: file.id), url.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: url) }
        }
        (choice, Self.shown) = (nil, false)
    }
}

/// Writes down for the share menu which folders there are, and what was opened last.
private struct Telling: ViewModifier {
    @Environment(Store.self) private var store
    @Doer(.naming) private var namer

    func body(content: Content) -> some View {
        content.onChange(of: Rack(store, namer), initial: true) { _, new in new.write() }
    }
}

extension Rack {
    @MainActor init(_ store: Store, _ namer: Job) {
        folders = store.folders.map { Folder(id: $0.id, name: $0.name, parent: store.folder($0.parent)?.id) }
        // On an iPhone, notebooks are only read.
        let last = Phone.here ? nil : store.notebooks.filter { $0.seen != nil && !$0.isBoard && !$0.isCanvas && !Guide.fresh($0) }.max { ($0.seen ?? .distantPast) < ($1.seen ?? .distantPast) }
        book = last.map { Book(id: $0.id, name: $0.name) }
        ai = namer.ready ? namer.name : nil
    }
}

/// What is in one folder, or at the top.
struct FolderView: View {
    let id: UUID?
    @Binding var path: [Route]
    /// It lies over an open notebook.
    let drawer: Drawer?
    /// It is the page with the notes, which lies over the folders of an iPhone: a swipe leads to them.
    let notes: Bool
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    private var keeper: (any Kept)? { Keeping.shared.keeper }
    @Environment(Reading.self) private var reading
    /// While its card is there, what was done waits below it.
    @Environment(Talk.self) private var talk

    private enum Prompt { case board, folder, top, rename(Item) }
    @State private var prompt: Prompt?
    @State private var name = ""
    @State private var moving: Moving?
    @State private var deleting: [Item]?
    /// What is selected, while several are being selected.
    @State private var chosen: Set<Item>?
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
    @State private var customizing = false
    /// The languages of the handwriting are being chosen.
    @State private var teaching = false
    @AppStorage("handwriting") private var languages = ""
    @State private var creating = false
    /// The notebook that gets another cover.
    @State private var covering: Item?
    @AppStorage(Organizer.key) private var tidies = false
    /// Who names new notes.
    @Doer(.naming) private var namer
    @FocusState private var typing: Bool
    private var home: Home { drawer?.home ?? .shared }
    /// The header on an iPhone, where pages lie on top of each other.
    @State private var top = Top()
    @Environment(\.horizontalSizeClass) private var width
    /// On an iPad: the way back to the folder above.
    @State private var ascent = Ascent()

    private struct Moving: Identifiable {
        let id = UUID()
        let items: [Item]
    }

    private struct Shown: Identifiable {
        let url: URL
        var id: URL { url }
    }

    /// So many of the last opened are at the top.
    private static let row = 8
    private static let last = 3

    init(id: UUID?, path: Binding<[Route]>, drawer: Drawer? = nil, notes: Bool = false) { (self.id, _path, self.drawer, self.notes) = (id, path, drawer, notes) }

    var body: some View {
        page
            .overlay(alignment: .bottom) { if chosen != nil { selection } else if !talk.open { taken } }
            .sheet(isPresented: $settings) { SettingsView().environment(store).environment(cloud).environment(reading) }
            .sheet(isPresented: $customizing, onDismiss: { Keeping.shared.sync() }) { Customize() }
            .sheet(isPresented: $teaching, onDismiss: { ask() }) {
                NavigationStack {
                    Sheeted { HandwritingSection() }.navigationTitle("Handwriting").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { teaching = false } }
                }
                .environment(reading)
            }
            .sheet(isPresented: $creating) {
                NewNotebook(namer: tidies && namer.ready ? namer.name : nil, narrow: width == .compact) { name, cover in
                    creating = false
                    // One without a name gets it from the AI, if that names notes.
                    let new = name.isEmpty && tidies && namer.ready ? store.quick(in: id, cover: cover) : store.add(name.isEmpty ? String(localized: "Notebook") : name, in: id, cover: cover)
                    path.append(.notebook(new.id))
                }
            }
            .sheet(item: $covering) { if case .notebook(let id) = $0 { ChangeCover(id: id, narrow: width == .compact).environment(store) } }
            .sheet(isPresented: $course) { if let id { CourseView(folder: id).environment(store) } }
            .sheet(item: $moving) { MoveView(items: $0.items) { withAnimation(.glide) { chosen = nil } }.environment(store) }
            .quickLookPreview($shown)
            .fullScreenCover(item: $paper) { DocumentView(url: $0.url) }
            .modifier(Importing(files: $picked, folder: id, path: $path))
            .sheet(item: $copying) { if case .notebook(let id) = $0 { CopyView(id: id).environment(store).environment(reading).presentationSizing(.page) } }
            .onChange(of: id) {
                request = ""
                home.top.low = ascent.low.contains(id)
                chosen = nil
            }
            .onChange(of: request) { if !request.isEmpty, chosen != nil { withAnimation(.glide) { chosen = nil } } }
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
            .alert(deleting.map { $0.count == 1 ? String(localized: "Delete “\(store.name($0[0]))”?") : String(localized: "Delete \($0.count) items?") } ?? "", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { items in
                Button("Delete", role: .destructive) { delete(items) }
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
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if request.isEmpty {
                        if typing { TalkHint() }
                        if id != nil { crumbs }
                        if notes { written } else {
                            if id == nil, Note.offered { toNotes }
                            content
                        }
                    } else { results }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28).padding(.bottom, 100)
            }
            // Below the header, and so is the sign that shows when it is pulled down.
            .contentMargins(.top, 122, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await cloud.sync()?.value }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 18 } action: { _, low in
                withAnimation(.glide) { top.low = low }
            }
            HeaderBar(home: home, top: top, narrow: true, phone: true, back: id == nil && !notes ? nil : { if !path.isEmpty { path.removeLast() } }, leads: notes ? "folder" : "chevron.backward", title: notes ? String(localized: "Notes") : heading(id), symbol: notes ? "note.text" : id == nil ? "house" : "folder",
                      asked: !request.isEmpty, typing: $typing, field: finder, more: phoneButtons)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            TalkLayer(folder: id, front: path.last == (notes ? .notes : id.map { .folder($0) }), busy: chosen != nil || typing || top.seeking || !request.isEmpty, search: seek, follow: follow)
        }
        .background(Color.desk.ignoresSafeArea())
        .background { SwipesBack().accessibilityHidden(true) }
        .navigationTitle(notes ? String(localized: "Notes") : id.map { store.folder($0)?.name ?? "" } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    /// What was said to an AI that can't look for it itself is searched.
    private func seek(_ said: String) { request = said }

    /// Where the AI leads.
    private func follow(_ goal: Goal) {
        switch goal {
        case .folder(let folder): path = Route.to(folder, in: store)
        case .notebook(let book, let page):
            guard let there = store[book] else { return }
            if let page { store.update(book, quietly: true) { $0.open = min(page, there.pages.count - 1) } }
            open(book)
        case .document(let document): if let document = store.document(document) { show(document) }
        }
    }

    @ViewBuilder private var phoneButtons: some View {
        if notes { compose } else { plus }
        Button { settings = true } label: { Image(systemName: "gearshape").modifier(Hopping(clues: [.settings])) }
            .font(.system(size: 18, weight: .medium)).buttonStyle(Round())
            .modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round).accessibilityLabel("Settings")
    }

    /// A tap begins a note, and a long press offers the rest.
    private var compose: some View {
        Menu { adding } label: {
            Image(systemName: "square.and.pencil").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.sign).frame(width: 44, height: 44).contentShape(Circle())
        } primaryAction: { path.append(.note(UUID(), nil)) }
        .buttonStyle(.plain).modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round).accessibilityLabel("New note")
    }

    /// What was written, the last first.
    @ViewBuilder private var written: some View {
        if store.notebooks.isEmpty {
            if let keeper, keeper.coming > 0 || keeper.reachable != false && !keeper.compared { empty } else { Text("Nothing here yet.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40) }
        } else { NotesList(open: open) { menu($0) } }
    }

    /// From the folders back to the notes.
    private var toNotes: some View {
        Button { path = [.notes] } label: {
            HStack(spacing: 14) {
                Image(systemName: "note.text").foregroundStyle(Color.sign)
                Text("Notes").font(.body.weight(.medium))
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(16).background(Color.card, in: RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func heading(_ id: UUID?) -> String { id.map { store.folder($0)?.name ?? "" } ?? String(localized: "Main") }

    // MARK: On an iPad

    private var narrow: Bool { width == .compact || drawer != nil }

    @ViewBuilder private var desktop: some View {
        if let drawer { DrawerSplit(drawer: drawer, least: least, side: side, main: shelves) } else { Split(home: home, narrow: narrow, least: least, side: side, main: shelves) }
    }

    /// How wide the menu has to be so that no name in it is cut off. Only a very long one may be.
    private var least: Double {
        func line(_ name: String, _ depth: Int, _ more: Double) -> Double {
            let font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize, weight: depth == 0 ? .medium : .regular)
            return 78 + Double(min(depth, 6)) * 16 + Double((name as NSString).size(withAttributes: [.font: font]).width.rounded(.up)) + more
        }
        // Behind a name: the arrow or its room, how many, and the plus.
        var all = [line(String(localized: "Appearance"), 0, 40), line(String(localized: "Settings"), 0, 40), line(String(localized: "Pinned"), 0, 76), line(String(localized: "Folders"), 0, 112)]
        if home.pinsOpen { all += pinnedFolders.map { line($0.name, 1, 40) } + pinnedNotebooks.map { line($0.name, 1, 40) } }
        if home.foldersOpen { all += tree.map { line($0.folder.name, $0.depth, 76) } }
        return min(max(all.max() ?? 0, 230), 400)
    }

    /// What is chosen in the menu, under a header that stays.
    private var shelves: some View {
        ZStack(alignment: .top) {
            ZStack { ForEach(levels, id: \.self) { level($0) } }
                // Not while things are selected or searched: they would be gone. Over a notebook, a swipe brings the folders.
                .modifier(Upward(home: home, narrow: narrow, ascent: ascent, folder: id, above: above, first: id == nil && drawer == nil, go: id == nil || drawer != nil || chosen != nil || !request.isEmpty ? nil : climb))
                .modifier(Outward(home: home, narrow: narrow, on: drawer == nil))
                // The folder above is made ready when nothing else happens.
                .task(id: id) {
                    guard drawer == nil else { return }
                    repeat { try? await Task.sleep(for: .seconds(0.4)) } while Upward.busy && !Task.isCancelled
                    if !Task.isCancelled { ascent.held = id == nil ? [nil] : [id, above?.id] }
                }
            Ahead(ascent: ascent) { header($0 ? above?.id : id) }
            // An open notebook has the AI in its own bar.
            if drawer == nil {
                TalkLayer(folder: id, front: path.last == id.map { .folder($0) }, busy: chosen != nil || typing || home.top.seeking || !request.isEmpty, wide: !narrow, search: seek, follow: follow)
            }
        }
    }

    /// The folder that is open, and below it the one above, ready for a swipe.
    private var levels: [UUID?] {
        id != nil && drawer == nil && ascent.held.contains(above?.id) ? [above?.id, id] : [id]
    }

    /// What lies in one folder.
    private func level(_ folder: UUID?) -> some View {
        let here = folder == id, count = store.folders(in: folder).count + store.notebooks(in: folder).count + store.documents(in: folder).count
        return ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if request.isEmpty || !here {
                    if typing, here, drawer == nil { TalkHint().modifier(Beside()) }
                    if folder == nil { first } else if drawer != nil { crumbs }
                    Gradually(ascent: ascent, here: here, count: count) { storage(folder, $0) }
                } else { results.modifier(Beside()) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // No room for the menu here: with it, all of this would be laid out in every picture while it opens.
            .padding(.horizontal, 26).padding(.bottom, 100)
        }
        // Below the header, and so is the sign that shows when it is pulled down.
        .contentMargins(.top, 122, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            async let new: Void = Moodle.shared.look(now: true)
            await cloud.sync()?.value
            await new
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 18 } action: { _, low in
            if low { ascent.low.insert(folder) } else { ascent.low.remove(folder) }
            if here { withAnimation(.glide) { home.top.low = low } }
        }
        // Its line would come in at the side of the finger.
        .scrollIndicators(here ? .automatic : .never)
        .modifier(Level(ascent: ascent, below: folder != levels.last))
        .accessibilityElement(children: .contain).accessibilityHidden(!here)
        .transition(.opacity)
        .onDisappear { ascent.low.remove(folder) }
    }

    /// By a swipe.
    private func climb() {
        // Something else may have opened meanwhile.
        if path == Route.to(id, in: store) { path = Route.to(above?.id, in: store) }
    }

    /// The folder that this one lies in. Nil for the main page.
    private var above: Folder? { store.path(id).dropLast().last }

    private func header(_ id: UUID?) -> some View {
        HeaderBar(home: home, top: home.top, narrow: narrow, title: heading(id), symbol: id == nil ? "house" : "folder", asked: !request.isEmpty, typing: $typing, field: finder, more: buttons(id))
            // It has one height, so its words don't grow out of it.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private func buttons(_ id: UUID?) -> some View {
        if id != nil {
            Button("Instructions for \(Job.answers.name)", systemImage: "list.clipboard") { course = true }
                .labelStyle(.iconOnly).font(.system(size: 17, weight: .medium)).buttonStyle(Round())
                .modifier(Glass(shape: Circle(), lively: true))
                .modifier(Near.round)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
        plus
    }

    private var plus: some View {
        Menu { adding } label: {
            Image(systemName: "plus").font(.system(size: 19, weight: .medium)).foregroundStyle(Color.sign).frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain).modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round).accessibilityLabel("Add")
    }

    /// On the main page, the three notebooks that were open last come before everything else.
    @ViewBuilder private var first: some View {
        if !store.notebooks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                label("Last opened").modifier(Along())
                Tiles { ForEach(store.recent.prefix(Self.last)) { cover($0, path: store.pathName($0.folder)) } }
            }
            homework
            label("Folders and notebooks").padding(.bottom, -12).modifier(Along())
        } else {
            let moodle = Moodle.shared
            homework
            if store.folders.isEmpty, store.documents.isEmpty {
                if let coming = keeper?.coming, coming > 0 {
                    ContentUnavailableView("Your notebooks are coming back", systemImage: "icloud.and.arrow.down", description: keeper is Vault ? Text("\(coming) on the way from the Open Write cloud.") : keeper is OnDrive ? Text("\(coming) on the way from your Google Drive.") : Text("\(coming) on the way from your iCloud.")).padding(.top, 60).modifier(Beside())
                } else if moodle.row.isEmpty, moodle.lectures.isEmpty, !moodle.ended {
                    ContentUnavailableView("Nothing here yet", systemImage: "book.closed", description: Text("The plus makes your first notebook.")).padding(.top, 60).modifier(Beside())
                }
            }
        }
    }

    /// What is to be done for the university. Not over an open notebook.
    @ViewBuilder private var homework: some View {
        if drawer == nil {
            // It can take a while. Whoever writes somewhere else by then isn't taken away from there.
            let late: (UUID) -> Void = { if path.isEmpty { open($0) } }
            HomeworkList(open: late)
            LectureList(open: late)
        }
    }

    /// Everything that lies in this place, side by side: folders, notebooks and other files.
    private func storage(_ id: UUID?, _ most: Int) -> some View {
        // Over a notebook, more than can be seen comes once the finger has left.
        let most = drawer?.whole == false ? 12 : most, folders = store.folders(in: id).prefix(most)
        let notebooks = store.notebooks(in: id).prefix(most - folders.count), documents = store.documents(in: id).prefix(most - folders.count - notebooks.count)
        return Tiles {
            ForEach(folders) { folder in
                tile(folder)
            }
            ForEach(notebooks) { cover($0) }
            ForEach(documents) { card($0) }
        }
    }

    private func label(_ text: LocalizedStringKey) -> some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }

    private func named<Each>(_ things: [Each], _ name: KeyPath<Each, String>) -> [Each] {
        things.sorted { $0[keyPath: name].localizedStandardCompare($1[keyPath: name]) == .orderedAscending }
    }

    private var pinnedFolders: [Folder] { named(store.folders.filter { $0.pinned == true }, \.name) }
    private var pinnedNotebooks: [Notebook] { named(store.notebooks.filter { $0.pinned == true }, \.name) }

    private func cover(_ notebook: Notebook, path place: String? = nil) -> some View {
        tile(.notebook(notebook.id)) { path.append(.notebook(notebook.id)) } label: { Cover(notebook: notebook, path: place) }
    }

    private func tile(_ folder: Folder) -> some View {
        tile(.folder(folder.id)) { go(Route.to(folder.id, in: store)) } label: { FolderTile(folder: folder) }
    }

    /// What every tile does. While several are being selected, a tap selects.
    private func tile<Face: View>(_ item: Item, _ open: @escaping () -> Void, @ViewBuilder label: () -> Face) -> some View {
        let on = chosen?.contains(item)
        return label()
        .environment(\.touch, Touch(open: { if Upward.busy {} else if chosen != nil { choose(item) } else { open() } }, rename: chosen == nil ? { store.rename(item, to: $0) } : nil))
        .opacity(on == false ? 0.75 : 1)
        .overlay(alignment: .topLeading) {
            if let on {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 25, weight: .medium))
                    .foregroundStyle(on ? Color.onAccent : .secondary, Color.vivid)
                    .background(Color.card, in: Circle())
                    .padding(4)
                    .transition(.scale.combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        // Dragged, one that is selected takes the others along.
        .draggable(on == true ? selected.map(\.id).joined(separator: "\n") : item.id)
        .contextMenu { if chosen == nil { menu(item, tile: true) } }
        .accessibilityAddTraits(on == true ? .isSelected : [])
    }

    private func card(_ document: Document) -> some View {
        tile(.document(document.id)) { show(document) } label: { DocumentTile(document: document, busy: fetching == document.id) }
    }

    // MARK: Several at once

    private func choose(_ item: Item) {
        withAnimation(.snappy(duration: 0.2)) { if chosen?.remove(item) == nil { chosen?.insert(item) } }
    }

    /// Everything in this place.
    private var here: [Item] {
        store.folders(in: id).map { .folder($0.id) } + store.notebooks(in: id).map { .notebook($0.id) } + store.documents(in: id).map { .document($0.id) }
    }

    /// What is selected and still there. What lies in a selected folder goes with that folder.
    private var selected: [Item] {
        let all = chosen ?? []
        let within = all.reduce(into: Set<UUID>()) { if case .folder(let id) = $1 { $0.formUnion(store.inside(id)) } }
        return all.filter { item in
            let there = switch item {
            case .folder(let id): store.folder(id) != nil
            case .notebook(let id): store[id] != nil
            case .document(let id): store.document(id) != nil
            }
            return there && !(store.parent(item).map(within.contains) ?? false)
        }
        .sorted { $0.id < $1.id }
    }

    /// The bar below while several are being selected.
    private var selection: some View {
        // On an iPhone there is not enough room for all the words.
        ViewThatFits(in: .horizontal) {
            selection(short: false)
            selection(short: true)
        }
        .font(.body)
        .buttonStyle(Reach(high: 54))
        .padding(.leading, 22).padding(.trailing, 10)
        .modifier(Below())
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func selection(short: Bool) -> some View {
        let items = selected, every = !here.isEmpty && Set(here).isSubset(of: chosen ?? [])
        let all = { withAnimation(.snappy(duration: 0.2)) { chosen = every ? [] : (chosen ?? []).union(here) } }
        return HStack(spacing: 2) {
            let count = Text(items.isEmpty ? "Tap to select" : "\(items.count) selected")
            Group { if short { Text(items.count, format: .number).accessibilityLabel(count) } else { count } }
                .monospacedDigit().foregroundStyle(.secondary).lineLimit(1).padding(.trailing, 6)
            if short {
                Button(every ? "Select none" : "Select all", systemImage: every ? "circle" : "checkmark.circle", action: all).labelStyle(.iconOnly)
            } else {
                Button(every ? "Select none" : "Select all", action: all)
            }
            Button("Share", systemImage: "square.and.arrow.up") { share(items) }.labelStyle(.iconOnly).disabled(!shareable(items))
            Button("Move to…", systemImage: "folder") { moving = Moving(items: items) }.labelStyle(.iconOnly).disabled(items.isEmpty)
            Button("Delete", systemImage: "trash", role: .destructive) { remove(items) }.labelStyle(.iconOnly).disabled(items.isEmpty)
            Button("Done") { withAnimation(.glide) { chosen = nil } }.fontWeight(.semibold)
        }
    }

    /// Notebooks can be taken back, so nothing is asked first when there is nothing else.
    private func remove(_ items: [Item]) {
        if items.allSatisfy({ if case .notebook = $0 { true } else { false } }) { delete(items) } else { deleting = items }
    }

    // MARK: Handing it to another app

    /// The notebooks and files among these, and those in their folders.
    private func files(_ items: [Item]) -> (notebooks: [Notebook], documents: [Document]) {
        let folders = items.reduce(into: Set<UUID>()) { if case .folder(let id) = $1 { $0.formUnion(store.inside(id)) } }
        let within = { (folder: UUID?) in folder.map(folders.contains) ?? false }
        return (store.notebooks.filter { items.contains(.notebook($0.id)) || within($0.folder) },
                store.documents.filter { items.contains(.document($0.id)) || within($0.folder) && !$0.brief })
    }

    private func shareable(_ items: [Item]) -> Bool {
        let all = files(items)
        return !all.notebooks.isEmpty || !all.documents.isEmpty
    }

    private func share(_ items: [Item]) {
        let all = files(items)
        withAnimation(.glide) { chosen = nil }
        Share.files(all.notebooks, all.documents, cloud) { trouble = $0 }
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
        // A finger that swipes over a row of the menu doesn't mean it.
        if drawer != nil, Upward.busy { return }
        // On an iPhone, a folder is a page of its own.
        guard LibraryView.pad else { return path = new }
        ascent.rest()
        withAnimation(.smooth(duration: 0.35)) {
            path = new
            request = ""
            home.top.low = false
        }
        if narrow, home.over { home.toggle(true) }
    }

    /// The main page, what is pinned, all folders, and the settings below.
    private var side: some View {
        VStack(alignment: .leading, spacing: 0) {
            Lever(home: home, narrow: narrow).padding(.horizontal, 12).padding(.vertical, 8).besideWindowButtons()
            ScrollView {
                VStack(spacing: 2) {
                    SideRow(name: String(localized: "Main"), symbol: "house", on: id == nil, folder: nil, drops: true) { go([]) }
                    pins
                    folderRows
                }
                .padding(.horizontal, 10).padding(.bottom, 20)
            }
            // Over a notebook there are only the files.
            if drawer == nil { VStack(spacing: 2) {
                SideRow(name: String(localized: "Appearance"), symbol: "paintbrush", clue: .customize) { customizing = true }
                SideRow(name: String(localized: "Settings"), symbol: "gearshape", clue: .settings) { settings = true }
            }
            .padding(.horizontal, 10).padding(.vertical, 6) }
        }
    }

    @ViewBuilder private var pins: some View {
        let folders = pinnedFolders, notebooks = pinnedNotebooks, count = folders.count + notebooks.count
        let flip = { withAnimation(.glide) { home.pinsOpen.toggle() } }
        SideRow(name: String(localized: "Pinned"), symbol: "pin", count: count, fold: flip, folded: !home.pinsOpen, go: flip)
        if home.pinsOpen {
            if count == 0 { nothing("Hold a folder or a notebook to pin it.") }
            ForEach(folders) { folder in
                SideRow(name: folder.name, symbol: "folder", folder: folder.id, depth: 1, drops: true) { go(Route.to(folder.id, in: store)) }
                    .contextMenu { menu(.folder(folder.id)) }
                    .transition(.opacity)
            }
            ForEach(notebooks) { notebook in
                SideRow(name: notebook.name, symbol: notebook.isBoard ? "scribble.variable" : notebook.isCanvas ? "paintpalette" : "book.closed", depth: 1) { open(notebook.id) }
                    .contextMenu { menu(.notebook(notebook.id)) }
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder private var folderRows: some View {
        let count = store.folders(in: nil).count, flip = { withAnimation(.glide) { home.foldersOpen.toggle() } }
        SideRow(name: String(localized: "Folders"), symbol: "folder", on: id != nil && !home.foldersOpen, count: count, fold: flip, folded: !home.foldersOpen, add: { start(.top) }, go: flip)
        if home.foldersOpen {
            if count == 0 { nothing("No folders yet. The plus makes one.") }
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

    /// Opened, and there is nothing in it.
    private func nothing(_ words: LocalizedStringKey) -> some View {
        Text(words).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 50).padding(.trailing, 12).padding(.vertical, 8)
            .transition(.opacity)
    }

    // MARK: Taking it back

    private func delete(_ items: [Item]) {
        let gone = withAnimation(.glide) {
            chosen = nil
            return items.compactMap { store.delete($0) }
        }
        guard let one = gone.first else { return }
        if gone.count == 1 { home.say("“\(one.name)” deleted") { store.takeBack(one) } } else {
            home.say("\(gone.count) items deleted") { for one in gone { store.takeBack(one) } }
        }
    }

    /// For a few seconds, what was done can be taken back.
    @ViewBuilder private var taken: some View {
        if let word = home.word {
            HStack(spacing: 6) {
                if word.stop != nil { ProgressView().padding(.trailing, 6) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(word.text).lineLimit(3)
                    Lines(all: word.more, most: 6)
                }
                .padding(.vertical, word.more.isEmpty ? 0 : 10).padding(.trailing, word.stop == nil && word.undo == nil ? 10 : 0)
                if let stop = word.stop { Button("Stop", action: stop).fontWeight(.semibold) }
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
            .buttonStyle(Reach(high: 48))
            .padding(.leading, 20).padding(.trailing, 10).frame(minHeight: 48)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { home.tall = $0 }
            .modifier(Below(tall: !word.more.isEmpty))
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: word.id) {
                guard word.stop == nil else { return }
                // Longer, the more there is to read.
                try? await Task.sleep(for: .seconds(7 + 2 * Double(min(word.more.count, 6))))
                if !Task.isCancelled, home.word?.id == word.id { withAnimation(.glide) { home.word = nil } }
            }
        }
    }

    // MARK: The parts

    /// The way here. Each step can be tapped, and things can be dropped on it.
    private var crumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Crumb(name: String(localized: "Main"), folder: nil) { path = [] }
                ForEach(store.path(id).dropLast()) { folder in
                    Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.secondary)
                    Crumb(name: folder.name, folder: folder.id) { path = Route.to(folder.id, in: store) }
                }
            }
        }
    }

    private var finder: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            // An AI that is there helps with it, and nothing on the home screen makes a point of that.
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
        .background { TapAway(on: typing) { typing = false }.accessibilityHidden(true) }
        .onChange(of: request) {
            asking?.cancel()
            (found, best, asking, looking) = (nil, nil, nil, false)
            // Claude looks once nothing has been typed for a moment.
            ask(after: 0.8)
        }
    }

    /// On an iPhone: what is pinned, the last opened in a row, and everything in this place.
    @ViewBuilder private var content: some View {
        if id == nil, !pinnedFolders.isEmpty || !pinnedNotebooks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                label("Pinned")
                Tiles {
                    ForEach(pinnedFolders) { folder in
                        tile(folder)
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
        let count = store.folders(in: id).count + store.notebooks(in: id).count + store.documents(in: id).count
        Gradually(ascent: ascent, here: true, count: count) { storage(id, $0) }
        if count == 0, id != nil || store.notebooks.isEmpty { empty }
    }

    /// On an iPhone, where everything comes from the iPad: why there is nothing.
    @ViewBuilder private var empty: some View {
        Group {
            if id != nil || !store.folders.isEmpty {
                Text("Nothing here yet.")
            } else if keeper == nil {
                Text("Your notebooks are kept only on this iPhone. To see those from your iPad, choose the same place in Settings that the iPad uses.")
            } else if keeper?.reachable == false, keeper is OnDrive {
                Text("Sign in to Google again in Settings.")
            } else if keeper?.reachable == false {
                Text("Sign in to iCloud in the Settings app, with the same Apple Account as on your iPad, and switch on iCloud Drive.")
            } else if let trouble = keeper?.trouble {
                Text(trouble)
            } else if let moved = Keeping.shared.moved {
                Elsewhere(place: moved)
            } else if let keeper, keeper.coming > 0 || !keeper.compared {
                VStack(spacing: 14) {
                    ProgressView()
                    if keeper is Vault { Text("Looking for your notebooks in the Open Write cloud…") } else if keeper is OnDrive { Text("Looking for your notebooks on your Google Drive…") } else { Text("Looking for your notebooks in your iCloud…") }
                }
            } else if keeper is Vault {
                Text("What you write on your iPad appears here, if it is signed in to the same Open Write account.")
            } else if keeper is OnDrive {
                Text("What you write on your iPad appears here, if it uses the same Google Drive.")
            } else {
                Text("What you write on your iPad appears here, if it uses the same Apple Account.")
            }
        }
        .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
    }

    @ViewBuilder private var results: some View {
        if let found {
            VStack(alignment: .leading, spacing: 0) {
                if found.isEmpty {
                    Text("Nothing like that in your notebooks.").foregroundStyle(.secondary)
                    if unread { unlock }
                }
                ForEach(found) { hit in
                    Button { open(hit) } label: { HitRow(hit: hit, note: hit.book.flatMap { store[$0] }?.isNote == true) }.buttonStyle(.plain)
                    if hit != found.last { Divider().padding(.leading, 46) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    /// Without an AI and without a language, what is written by hand can't be found.
    private var unread: Bool { !Phone.here && !Job.finding.ready && languages.isEmpty && !store.notebooks.isEmpty }

    private var unlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose the language you write in, and search finds your handwriting too.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Handwriting language") { teaching = true }
        }
        .padding(.top, 12)
    }

    @ViewBuilder private var adding: some View {
        // Nothing is written on an iPhone, so an empty notebook would be of no use there.
        if !Phone.here {
            Button("Quick note", systemImage: "square.and.pencil") { path.append(.notebook(store.quick(in: id).id)) }
            Button("Notebook", systemImage: "book.closed") { creating = true }
            Button("Whiteboard", systemImage: "scribble.variable") { start(.board) }
            Button("Canvas", systemImage: "paintpalette") { path.append(.notebook(store.sketch(in: id).id)) }
        }
        if Phone.here, Note.offered { Button("New note", systemImage: "square.and.pencil") { path.append(.note(UUID(), id)) } }
        if id == nil {
            Button("Folder", systemImage: "folder.badge.plus") { start(.folder) }
        } else {
            Button("Folder in here", systemImage: "folder.badge.plus") { start(.folder) }
            Button("Folder on Main", systemImage: "house") { start(.top) }
        }
        Divider()
        Button("Import", systemImage: "square.and.arrow.down") { importing = true }
        if Scanner.works { Button("Scan", systemImage: "doc.viewfinder") { scanning = true } }
        // On an iPad it has a button of its own.
        if Phone.here, id != nil {
            Divider()
            Button("Instructions for \(Job.answers.name)", systemImage: "list.clipboard") { course = true }
        }
    }

    /// Several can be selected only among the tiles.
    @ViewBuilder private func menu(_ item: Item, tile: Bool = false) -> some View {
        if tile { Button("Select", systemImage: "checkmark.circle") { withAnimation(.glide) { chosen = [item] } } }
        if case .folder(let id) = item {
            Button("Open", systemImage: "folder") { path = Route.to(id, in: store) }
        }
        if case .document = item {} else {
            let on = store.pinned(item)
            Button(on ? "Unpin" : "Pin", systemImage: on ? "pin.slash" : "pin") { withAnimation { store.pin(item, !on) } }
        }
        Button("Rename", systemImage: "pencil") {
            name = store.name(item)
            prompt = .rename(item)
        }
        Button("Share", systemImage: "square.and.arrow.up") { share([item]) }.disabled(!shareable([item]))
        Button("Move to…", systemImage: "folder") { moving = Moving(items: [item]) }
        if case .notebook(let id) = item, let book = store[id], !book.isBoard, !book.isCanvas, !book.isNote { Button("Cover", systemImage: "book.closed") { covering = item } }
        if case .notebook(let id) = item, store[id]?.isNote != true { Button("Typed, in LaTeX", systemImage: "function") { copying = item } }
        Button("Delete", systemImage: "trash", role: .destructive) { remove([item]) }
    }

    // MARK: Doing it

    private var title: String {
        switch prompt {
        case .board: String(localized: "New whiteboard")
        case .folder, .top: String(localized: "New folder")
        case .rename: String(localized: "Rename")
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
        case .board: path.append(.notebook(store.add(name.isEmpty ? String(localized: "Whiteboard") : name, in: id, board: true).id))
        case .folder: make(name, in: id)
        case .top: make(name, in: nil)
        case .rename(let item): if !name.isEmpty { store.rename(item, to: name) }
        }
    }

    /// The menu shows the new folder at once.
    private func make(_ folder: String, in parent: UUID?) {
        withAnimation(.glide) {
            _ = store.addFolder(folder.isEmpty ? String(localized: "Folder") : folder, in: parent)
            home.foldersOpen = true
            if let parent { home.unfolded.formUnion(store.path(parent).map(\.id)) }
        }
    }

    private func warning(_ items: [Item]) -> String {
        let folders = items.contains { if case .folder = $0 { true } else { false } }
        guard folders || items.count > 1 else { return String(localized: "It stays in the trash, in Settings, for 30 days.") }
        let stay = String(localized: "Notebooks and files stay in the trash, in Settings, for 30 days.")
        guard folders else { return stay }
        return (items.count == 1 ? String(localized: "And everything in it.") : String(localized: "Folders go with everything in them.")) + " " + stay
    }

    private func open(_ notebook: UUID) { path = notes ? [.notes, .notebook(notebook)] : Route.to(store[notebook]?.folder, in: store) + [.notebook(notebook)] }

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
        Tally.did("search")
        opens = opening
        if opening, let best { return open(best) }
        // It is on its way already, or nothing was clearly meant.
        if opening, looking || found != nil { return }
        asking?.cancel()
        let finder = Finder(store: store, reading: reading)
        guard Job.finding.ready else {
            asking = Task {
                let new = await finder.named(request)
                if !Task.isCancelled { (found, asking) = (new, nil) }
            }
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
                let new = await finder.named(request)
                guard !Task.isCancelled else { return }
                found = new
                if opens { trouble = error.localizedDescription }
            }
        }
    }

    private func show(_ document: Document) {
        guard fetching == nil else { return }
        fetching = document.id
        Task {
            do {
                let file = try cloud.file(document)
                if document.type == "application/pdf" {
                    path.append(.notebook(try await store.write(on: document, at: file).id))
                } else if Papers.slides(file) {
                    if let old = await store.twin(of: file) {
                        open(old.id)
                    } else {
                        // The slides stay as they are, and the notebook lies beside them.
                        let new = try await store.importPages(file, in: document.folder)
                        Tally.did("pdf")
                        store.update(new.id) { $0.name = (document.name as NSString).deletingPathExtension }
                        open(new.id)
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
            // Several that were selected come as one.
            let items = tags.flatMap { $0.split(separator: "\n").map(String.init) }.compactMap(Item.init)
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
            .background(over ? Color.vivid.opacity(0.25) : .card, in: Capsule())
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
    /// Its sign jumps when it is time to look here.
    var clue: First.Clue?
    let go: () -> Void
    @Environment(\.layoutDirection) private var way
    @State private var over = false
    @State private var near = false

    var body: some View {
        if drops { row.modifier(Dropping(folder: folder, over: $over)) } else { row }
    }

    private var row: some View {
        HStack(spacing: 0) {
            Button { if !Upward.busy { go() } } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(Color.sign).frame(width: 26).modifier(Hopping(clues: clue.map { [$0] } ?? []))
                    // The menu is as wide as its names, up to a limit. A longer one goes on in a second line.
                    Text(name).font(.body.weight(depth == 0 ? .medium : .regular)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if count > 0 { Text("\(count)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary).padding(.trailing, 6) }
                }
                .frame(minHeight: 46).contentShape(Rectangle())
            }
            if let add {
                Button("New folder", systemImage: "plus") { if !Upward.busy { add() } }.labelStyle(.iconOnly).font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.sign).frame(width: 36, height: 46).contentShape(Rectangle())
            }
            // The arrow is a button of its own beside the name.
            if let fold {
                Button(folded ? "Unfold" : "Fold", systemImage: "chevron.forward") { if !Upward.busy { fold() } }
                    .labelStyle(.iconOnly).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.sign)
                    .rotationEffect(.degrees(folded ? 0 : way == .rightToLeft ? -90 : 90))
                    .frame(width: 34, height: 46).contentShape(Rectangle())
            } else { Color.clear.frame(width: 34, height: 46) }
        }
        .buttonStyle(Springy(depth: 0.96, lift: 1))
        .padding(.leading, 12 + Double(min(depth, 6)) * 16)
        .background(over ? Color.vivid.opacity(0.3) : Color.lit.opacity(on ? 0.13 : near ? 0.07 : 0), in: Capsule())
        .contentShape(Capsule())
        .scaleEffect(near ? 1.02 : 1)
        .animation(.spring(duration: 0.28), value: near)
        .onContinuousHover { near = $0.isNear }
    }
}

private struct HitRow: View {
    let hit: Hit
    var note = false

    private var symbol: String {
        switch hit.kind {
        case .folder: "folder"
        case .notebook where note, .page where note: "note.text"
        case .notebook: "book.closed"
        case .page: "square.grid.3x3"
        case .document: "doc"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).foregroundStyle(Color.sign).frame(width: 30)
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
    let items: [Item]
    var moved: () -> Void = {}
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
        for case .folder(let id) in items { closed.formUnion(store.inside(id)) }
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
                let here = items.allSatisfy { store.parent($0) == row.id }
                Button {
                    withAnimation(.glide) { for item in items { store.move(item, to: row.id) } }
                    moved()
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: row.folder == nil ? "house" : "folder").foregroundStyle(Color.sign)
                        Text(row.folder?.name ?? String(localized: "Main")).foregroundStyle(.primary)
                        Spacer()
                        if here { Text(items.count == 1 ? "It is here" : "They are here").font(.caption).foregroundStyle(.secondary) }
                    }
                    .padding(.leading, CGFloat(row.depth) * 22)
                }
                .disabled(here)
            }
            .navigationTitle(items.count == 1 ? String(localized: "Move “\(store.name(items[0]))”") : String(localized: "Move \(items.count) items"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
