import PhotosUI
import SwiftUI

struct NotebookView: View {
    let id: UUID
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var width
    @AppStorage("pen.width") private var penWidth = Pen.usual
    @AppStorage("pen.feels") private var feels = Pen.feels
    @AppStorage("pen.touch") private var touch = Pen.touch
    @AppStorage("marker.width") private var markerWidth = Pen.marker
    @State private var desk = Desk()
    @State private var chat = Chat()
    @State private var removing = false
    @State private var copying = false
    @State private var importing = false
    @State private var laying = false
    @State private var shooting = false
    @State private var choosing = false
    /// The buttons as they were set up in Settings.
    @AppStorage(TopBar.key) private var layout = Data()
    @AppStorage(TopBar.boardKey) private var boardLayout = Data()
    /// How wide the window is, and where its first button begins: a small window has buttons of its own there.
    @State private var room = 800.0
    @State private var start = 12.0
    /// “2/7” is there for a moment when the page changes.
    @State private var counting = false

    private var isBoard: Bool { store[id]?.isBoard == true }
    private var bar: TopBar { TopBar.kept(isBoard ? boardLayout : layout, board: isBoard) }
    /// The window has room for the answers beside the page, and they are there.
    private var roomy: Bool { wide && writes && room >= AskPanel.least + AskPanel.page }
    private var stands: Bool { roomy && desk.beside }
    /// How wide they are, and how much of the right side they take now.
    private var column: Double { min(max(desk.column, AskPanel.least), max(room - AskPanel.page, AskPanel.least)) }
    private var side: Double { stands && desk.panel && !desk.still ? column : 0 }
    /// How much smaller the buttons are than they were set up, and whether all of them are in one row.
    private var row: (fit: Double, shy: Bool) { bar.share(room - side - max(start - 12, 0), tools: desk.dock == .top) }
    /// How much of the top they take.
    private var head: Double { bar.tall(row.fit) + 8 }
    /// On an iPhone the pages are only read.
    private var writes: Bool { !Cloud.reads }
    /// On a wide screen the answers float over the page; on a phone they come from below.
    private var wide: Bool { width != .compact }

    var body: some View {
        whole
        .onChange(of: head, initial: true) { desk.bar = writes ? head : 0 }
        .onChange(of: stands, initial: true) { desk.stands = stands }
        .onChange(of: side) { desk.side = side }
        .onAppear {
            desk.open(id, in: store, reading: !writes)
            chat.open(id)
            Qwen.around.withLock { $0.open = true }
        }
        .task {
            // The page for the answers is ready before the first question.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            chat.answers.show(chat.turns, busy: chat.busy)
            chat.answers.warm()
            chat.knows = Shelf.along(id, at: desk.at, store, cloud, reading).names
        }
        .onDisappear {
            desk.close()
            Qwen.around.withLock { $0.open = false }
            chat.answers.web.removeFromSuperview()
            Task {
                await reading.read(id)
                Task { await Organizer.tidy(store, reading) }
                cloud.sync()
            }
        }
        .onChange(of: phase) { if phase != .active { desk.flush() } }
    }

    /// The page with its sheets and questions.
    private var whole: some View {
        layers
        .background((desk.still ? Color.white : .desk).ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(writes)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarVisibility(desk.still || writes ? .hidden : .visible, for: .navigationBar)
        .statusBarHidden(desk.still)
        .persistentSystemOverlays(desk.still ? .hidden : .automatic)
        .toolbar { header }
        .sheet(isPresented: Binding(get: { !wide && desk.overview }, set: { if !$0, desk.overview { desk.toggleOverview() } })) {
            Overview(id: id, desk: desk).presentationDetents([.medium, .large])
        }
        .onChange(of: [penWidth, feels ? touch : -1, markerWidth]) { desk.strip.useTool() }
        .sheet(isPresented: $copying) { CopyView(id: id).presentationSizing(.page) }
        .alert("Delete this page?", isPresented: $removing) {
            Button("Delete", role: .destructive) { desk.removePage() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("That didn't work", isPresented: Binding(get: { desk.trouble != nil }, set: { if !$0 { desk.trouble = nil } })) {
            Button("OK") {}
        } message: {
            Text(desk.trouble ?? "")
        }
        .task(id: [desk.at, desk.count]) {
            // Not when the notebook is opened.
            guard desk.turns else { return }
            withAnimation(.easeOut(duration: 0.15)) { counting = true }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.4)) { counting = false } }
        }
        .modifier(Adding(desk: desk, importing: $importing, shooting: $shooting, choosing: $choosing))
    }

    private var layers: some View {
        ZStack {
            DeskCanvas(desk: desk).ignoresSafeArea()
            if desk.still {
                if writes, !isBoard { DeskCanvas(desk: desk, reads: true).background(Color.desk).ignoresSafeArea().transition(.opacity) }
            } else if writes {
                Edge()
                toolbox
                VStack(spacing: 0) {
                    pills.frame(height: head, alignment: .top)
                    ZStack { floating }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .onGeometryChange(for: Double.self) { $0.size.width } action: { room = $0 }
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if stands, desk.panel { asking(.column, CGSize(width: room, height: 0)).frame(width: column).transition(.move(edge: .trailing)) }
                }
                TraceCanvas(desk: desk).ignoresSafeArea().allowsHitTesting(false)
            } else {
                Bar()
                floating
            }
            counter
        }
        .coordinateSpace(.named(Self.space))
    }

    private static let space = "notebook"

    // MARK: Over the page

    @ViewBuilder private var floating: some View {
        if writes {
            GeometryReader { SqueezeMenu(desk: desk, area: free($0)) }.ignoresSafeArea(edges: .bottom)
        }
        // Where the row has no room for it, it is below.
        if writes, !row.shy, !bar[.shy].isEmpty {
            shy.padding(12).padding(.leading, beside)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .ignoresSafeArea(.keyboard)
        }
        if wide, desk.overview {
            let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
            Overview(id: id, desk: desk)
                .frame(width: Overview.width)
                .clipShape(shape)
                .modifier(Glass(shape: shape, steady: true))
                .shadow(color: .black.opacity(0.13), radius: 22, y: 8)
                .covers(desk, "pages")
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .transition(.move(edge: .leading).combined(with: .opacity))
        }
        if desk.panel, !stands {
            GeometryReader { asking(wide ? .window : .low, $0.size, typing: $0.safeAreaInsets.bottom > 120) }
                .transition(wide ? .opacity.combined(with: .scale(scale: 0.95)) : .move(edge: .bottom).combined(with: .opacity))
        }
        if writes {
            GeometryReader { Hanging(desk: desk, area: free($0)) }.ignoresSafeArea(edges: .bottom)
        }
    }

    private func asking(_ form: AskPanel.Form, _ area: CGSize, typing: Bool = false) -> some View {
        AskPanel(id: id, desk: desk, chat: chat, form: form, area: area, typing: typing, roomy: roomy)
    }

    /// The window without what the answers take of it.
    private func free(_ proxy: GeometryProxy) -> CGRect {
        let all = proxy.frame(in: .global)
        return CGRect(x: all.minX, y: all.minY, width: all.width - side, height: all.height)
    }

    /// Down on the right: the number of the page. Where pages are only read it stays.
    @ViewBuilder private var counter: some View {
        if !isBoard, !desk.panel || stands, counting || desk.still || !writes {
            Text("\(desk.at + 1)/\(desk.count)").font(.footnote.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                .padding(.horizontal, 13).frame(height: 32)
                .modifier(Glass(shape: Capsule(), steady: true))
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityLabel("Page \(desk.at + 1) of \(desk.count)")
                .accessibilityIdentifier("count")
                .padding(16).padding(.trailing, side)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .ignoresSafeArea(.keyboard)
        }
    }

    /// How far the overview pushes what is on the left.
    private var beside: Double { wide && desk.overview ? Overview.width + 12 : 0 }

    /// The way out: the last notebooks, the folder and the home page.
    @ViewBuilder private var ways: some View {
        Section {
            ForEach(store.recent.filter { $0.id != id }.prefix(5)) { other in
                Button { go(Route.to(other.folder, in: store) + [.notebook(other.id)]) } label: {
                    Text(other.name)
                    if let folder = store.folder(other.folder) { Text(folder.name) }
                }
            }
        }
        if let folder = store.folder(store[id]?.folder) {
            Button(folder.name, systemImage: "folder") { go(Route.to(folder.id, in: store)) }
        }
        Button("Home", systemImage: "house") { go([]) }
    }

    private func go(_ way: [Route]) {
        var plain = Transaction()
        // From one notebook to another without passing the folder.
        plain.disablesAnimations = !way.isEmpty
        withTransaction(plain) { path = way }
    }

    // MARK: The buttons

    /// The ways out on the left, and what else there is on the right. Between them is room for the tools.
    private var pills: some View {
        let bar = bar, row = row
        return ZStack(alignment: .top) {
            HStack(spacing: 8) {
                pill(bar, .left, row.fit).onGeometryChange(for: Double.self) { $0.frame(in: .named(Self.space)).minX } action: { start = $0 }
                if row.shy, !bar[.shy].isEmpty { shy }
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
            .besideWindowButtons()
            pill(bar, .right, row.fit).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 12 + side)
        }
        .padding(.top, 2)
    }

    /// Back and forth, or what else was put there. It makes room for the pen.
    private var shy: some View { pill(bar, .shy, row.fit).opacity(desk.writing ? 0 : 1).allowsHitTesting(!desk.writing) }

    @ViewBuilder private func pill(_ bar: TopBar, _ zone: TopBar.Zone, _ fit: Double) -> some View {
        if !bar[zone].isEmpty {
            HStack(spacing: 0) { ForEach(bar[zone]) { item($0.item, $0.size * fit) } }
                .padding(.horizontal, 4)
                .frame(height: bar.tall(fit))
                .modifier(Glass(shape: Capsule(), steady: true))
                .covers(desk, zone.rawValue)
        }
    }

    @ViewBuilder private var toolbox: some View {
        let bar = bar, row = row
        if !bar[.middle].isEmpty {
            let shy = row.shy && !bar[.shy].isEmpty ? 8 + bar.wide(.shy, row.fit) : 0
            Toolbox(desk: desk, bar: bar, left: start + bar.wide(.left, row.fit) + shy, right: 12 + bar.wide(.right, row.fit), head: head, beside: beside, side: side) { fit in
                ForEach(bar[.middle]) { item($0.item, $0.size * fit) }
            }
        }
    }

    @ViewBuilder private func item(_ item: BarItem, _ size: Double) -> some View {
        switch item {
        case .home: menu(item, size) { ways }.menuOrder(.fixed).accessibilityIdentifier("home")
        case .pages: button(item, size, lit: desk.overview) { desk.toggleOverview() }
        case .read: button(item, size) { desk.toggleStill() }
        case .pen: ToolButton(desk: desk, tool: .pen, size: size)
        case .marker: ToolButton(desk: desk, tool: .marker, size: size)
        case .eraser: ToolButton(desk: desk, tool: .eraser, size: size)
        case .lasso: ToolButton(desk: desk, tool: .lasso, size: size)
        case .shape: ToolButton(desk: desk, tool: .shape, size: size)
        case .note: ToolButton(desk: desk, tool: .note, size: size)
        case .text: ToolButton(desk: desk, tool: .text, size: size)
        case .all: button(item, size) { desk.showAll() }
        case .page: menu(item, size) { pageMenu }.popover(isPresented: Binding { laying && !papered } set: { laying = $0 }) { SheetPicker(desk: desk) }
        case .share: menu(item, size) { shareMenu }
        case .ai: button(item, size, lit: desk.panel) { desk.togglePanel() }
        case .undo: button(item, size, on: desk.canUndo) { desk.undo() }
        case .redo: button(item, size, on: desk.canRedo) { desk.redo() }
        case .photo: menu(item, size) { insertMenu }.menuOrder(.fixed)
        case .paste: button(item, size) { desk.paste() }
        case .template: button(item, size, lit: laying) { laying = true }.popover(isPresented: Binding { laying && papered } set: { laying = $0 }) { SheetPicker(desk: desk) }
        case .bookmark: button(item, size, symbol: marked ? "bookmark.fill" : "bookmark") { if let page = current { desk.mark(page) } }
        }
    }

    /// The paper has a button of its own, and is not only in the menu of the page.
    private var papered: Bool { bar.place(of: .template) != nil }

    private func button(_ item: BarItem, _ size: Double, symbol: String? = nil, on: Bool = true, lit: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { BarSign(item: item, size: size, symbol: symbol, on: on, lit: lit) }
            .buttonStyle(Springy(depth: 0.82, lift: 1)).disabled(!on).accessibilityLabel(item.name)
    }

    private func menu(_ item: BarItem, _ size: Double, @ViewBuilder _ inside: () -> some View) -> some View {
        Menu(content: inside) { BarSign(item: item, size: size) }
            .buttonStyle(.plain).accessibilityLabel(item == .home ? "Home and last notebooks" : item.name)
    }

    /// The page that is open.
    private var current: UUID? { store[id].flatMap { $0.pages.indices.contains(desk.at) ? $0.pages[desk.at] : nil } }
    private var marked: Bool { current.map { store[id]?.marks?.contains($0) == true } ?? false }

    /// What can be put on the page.
    @ViewBuilder private var insertMenu: some View {
        if Camera.there { Button("Take a photo", systemImage: "camera") { shooting = true } }
        Button("Choose a photo", systemImage: "photo") { choosing = true }
        Button("Paste", systemImage: "doc.on.clipboard") { desk.paste() }
    }

    @ViewBuilder private var pageMenu: some View {
        Section {
            Button("Add before", systemImage: "arrow.left") { desk.addPage(.before) }
            Button("Add after", systemImage: "arrow.right") { desk.addPage(.after) }
            Button("Add a PDF or slides", systemImage: "doc.richtext") { importing = true }
        }
        Section {
            // Without the plus in the bar, what it has is here.
            if bar.place(of: .photo) == nil { insertMenu }
            Button("Copy page", systemImage: "doc.on.doc") { desk.copyPage() }
        }
        Section {
            Button(BarItem.template.name, systemImage: BarItem.template.symbol) { laying = true }
        }
        Section {
            Button("Clear", systemImage: "eraser.line.dashed") { desk.clearPage() }
            Button("Delete", systemImage: "trash", role: .destructive) { if desk.blank { desk.removePage() } else { removing = true } }
        }
    }

    @ViewBuilder private var shareMenu: some View {
        if isBoard {
            Button("As a PDF", systemImage: "doc.richtext") { share(true) }
            Button("As a picture", systemImage: "photo") { shareBoard() }
        } else {
            Button("This page", systemImage: "doc") { share(false) }
            Button("Whole notebook", systemImage: "book.closed") { share(true) }
            Button("Typed, in LaTeX", systemImage: "function") {
                desk.flush()
                copying = true
            }
        }
    }

    /// The used part of the whiteboard as a picture on white.
    private func shareBoard() {
        desk.flush()
        guard let book = store[id] else { return }
        Task {
            let picture = await Studio.make { () -> UIImage? in
                let page = book.pages[0], area = book.area(page), scale = min(3, 4000 / max(area.width, area.height))
                let size = CGSize(width: area.width * scale, height: area.height * scale), inside = Export.picture(book, page, scale: scale)
                return UIImage(data: Desk.render(size) { _ in inside.draw(in: CGRect(origin: .zero, size: size)) })
            }
            if let picture { Front.show(UIActivityViewController(activityItems: [picture], applicationActivities: nil)) { CGRect(x: $0.maxX - 107, y: 36, width: 36, height: 36) } }
        }
    }

    // MARK: The header of a phone

    @ToolbarContentBuilder private var header: some ToolbarContent {
        if !writes {
            ToolbarItemGroup(placement: wide ? .topBarLeading : .topBarTrailing) {
                Button("Pages", systemImage: "sidebar.left") { desk.toggleOverview() }
                Button("Read", systemImage: "book") { desk.toggleStill() }
            }
            .plain
            ToolbarItem(placement: .principal) {
                Menu { others } label: {
                    HStack(spacing: 4) {
                        Text(store[id]?.name ?? "").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: wide ? 360 : 92).frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Springy(depth: 0.82, lift: 1))
            }
            .plain
            ToolbarItem(placement: .topBarTrailing) {
                Menu { shareMenu } label: { Label("Share", systemImage: "square.and.arrow.up") }
            }
            .plain
            if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
            ToolbarItem(placement: .topBarTrailing) {
                Button { desk.togglePanel() } label: { Label { Text(Job.answers.name) } icon: { Mark(.answers) } }
            }
            .plain
        }
    }

    /// Hands out a PDF of this page, or of all.
    private func share(_ all: Bool) {
        desk.flush()
        guard var book = store[id] else { return }
        let name = all ? book.name : "\(book.name), page \(desk.at + 1)"
        if !all { book.pages = [book.pages[desk.at]] }
        Task { [book] in
            do { try await Share.pages(book, named: name) } catch { desk.trouble = error.localizedDescription }
        }
    }

    /// The other notebooks of this folder, one tap away behind the title.
    @ViewBuilder private var others: some View {
        let folder = store.parent(.notebook(id))
        ForEach(store.notebooks(in: folder).filter { $0.id != id }.prefix(12)) { other in
            Button(other.name, systemImage: "book.closed") { path = path.dropLast() + [.notebook(other.id)] }
        }
        if let folder {
            Button("Show “\(store.folder(folder)?.name ?? "")”", systemImage: "folder") { path = Route.to(folder, in: store) }
        }
    }
}

/// What can be put on a page or behind it: files and photos.
private struct Adding: ViewModifier {
    let desk: Desk
    @Binding var importing: Bool
    @Binding var shooting: Bool
    @Binding var choosing: Bool
    @State private var chosen: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $importing, allowedContentTypes: Papers.types) { picked in
                Task { do { try await desk.addPages(picked.get()) } catch { desk.trouble = error.localizedDescription } }
            }
            .overlay { if desk.preparing { Preparing() } }
            .fullScreenCover(isPresented: $shooting) { Camera { desk.insert($0) }.ignoresSafeArea() }
            .photosPicker(isPresented: $choosing, selection: $chosen, matching: .images)
            .onChange(of: chosen) {
                guard let item = chosen else { return }
                chosen = nil
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { desk.insert(image) } else { desk.trouble = "This photo can't be opened." }
                }
            }
    }
}

/// Behind the clock, so that it can be read over the paper too.
private struct Edge: View {
    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            Rectangle().fill(.regularMaterial).frame(height: top + 8)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .offset(y: -top)
        }
        .allowsHitTesting(false)
    }
}

/// The ground of the header of a phone, with the page beginning below it.
private struct Bar: View {
    var body: some View {
        Color.clear.frame(height: 0)
            .background(Color.veil, ignoresSafeAreaEdges: .top)
            .background(.regularMaterial, ignoresSafeAreaEdges: .top)
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.13)).frame(height: 0.5) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}

private extension ToolbarContent {
    /// Without glass of its own: it lies on the bar.
    @ToolbarContentBuilder var plain: some ToolbarContent {
        if #available(iOS 26, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}
