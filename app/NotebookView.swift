import PhotosUI
import SwiftUI

struct NotebookView: View {
    let id: UUID
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @Environment(Tabs.self) private var open: Tabs?
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.colorScheme) private var scheme
    @State private var desk = Desk()
    @State private var chat: Chat
    @State private var removing = false
    @State private var copying = false
    @State private var importing = false
    @State private var laying = false
    @State private var shooting = false
    @State private var choosing = false
    /// Whether there is a bar across the top, and the buttons as they were set up in Customize.
    @AppStorage(TopBar.solidKey) private var solid = true
    @AppStorage(TopBar.key) private var layout = Data()
    @AppStorage(TopBar.boardKey) private var boardLayout = Data()
    @AppStorage(TopBar.canvasKey) private var canvasLayout = Data()
    @AppStorage(Tabs.key) private var tabbed = true
    @AppStorage(Tabs.lowKey) private var lowTabs = false
    @AppStorage(Tabs.sizeKey) private var tabSize = 1.0
    @AppStorage(Tabs.homeKey) private var homeTabbed = true
    /// How wide the window is, and where its first button begins: a small window has buttons of its own there.
    @State private var room = 800.0
    @State private var start = 12.0

    init(id: UUID, path: Binding<[Route]>) {
        (self.id, _path, _chat) = (id, path, State(initialValue: .of(id)))
    }

    private var isBoard: Bool { store.boards.contains(id) }
    private var isCanvas: Bool { store.canvases.contains(id) }
    private var bar: TopBar { homeUp ? full.without(.home) : full }
    /// The same with the way home, which stands beside the tabs while there are some.
    private var full: TopBar { isBoard ? .kept(boardLayout, .board) : isCanvas ? .kept(canvasLayout, .canvas) : .kept(layout, .book) }
    /// The window has room for the answers beside the page, and they are there.
    private var roomy: Bool { wide && writes && room >= AskPanel.least + AskPanel.page }
    private var stands: Bool { roomy && desk.beside }
    /// How wide they are, and how much of the right side they take now.
    private var column: Double { min(max(desk.column, AskPanel.least), max(room - AskPanel.page, AskPanel.least)) }
    private var side: Double { stands && desk.panel && !desk.still ? column : 0 }
    /// How much room the buttons at the top have.
    private var span: Double { room - max(start - 12, 0) - (solid ? 0 : side) }
    /// In a narrow window the tools stand below the other buttons.
    private var stacked: Bool { desk.dock == .top && bar.stacks(span, solid: solid) }
    /// How much smaller the buttons are than they were set up, so that all fit into the window.
    private var fit: Double { bar.fit(span, desk.dock == .top && !stacked ? TopBar.Zone.row : [.left, .right], solid: solid) }
    /// How high the row of the open notebooks is, if there is one.
    private var tabs: Double {
        guard writes, tabbed, let tall = open?.tall(tabSize), tall > 0 else { return 0 }
        // Without a bar for the buttons they have one of their own, and there is a gap between it and the glasses below it.
        return tall + (solid ? 0 : TabRow.base + Self.gap)
    }
    private static let gap = 6.0
    /// Their own bar is always at the top.
    private var tabsLow: Bool { solid && lowTabs }
    /// How much of the top has no page behind it. What else there is floats over the paper.
    private var ground: Double { solid ? head : tabs > 0 ? tabs - Self.gap : 0 }
    /// The row below the bar, if the colours or widths are in it: that is more than a few buttons at the side, and the page
    /// begins below it.
    private var second: Double { solid && !isBoard && TopBar.Zone.low.contains { bar[$0].contains(where: \.item.spreads) } ? TopBar.low + 4 : 0 }
    private var homeUp: Bool { tabs > 0 && homeTabbed }
    /// How high the row above the tools is in a narrow window, and how much all buttons take, and the tabs with them.
    private var above: Double { stacked ? bar.tall(fit, [.left, .right]) + (solid ? 4 : 8) : 0 }
    private var head: Double { buttons + tabs }
    private var buttons: Double {
        if stacked { return above + bar.tall(bar.alone(room - (solid ? 0 : side)), [.middle]) + (solid ? 4 : 8) }
        return bar.tall(fit) + (solid ? 6 : 8)
    }
    /// How much what is below them takes of each side.
    private var under: [Dock: Double] { [.left: bar[.below].isEmpty ? 0 : TopBar.low, .right: bar[.belowRight].isEmpty ? 0 : TopBar.low] }
    /// On an iPhone the pages are only read.
    private var writes: Bool { !Phone.here }
    /// On a wide screen the answers float over the page; on a phone they come from below.
    private var wide: Bool { width != .compact }

    var body: some View {
        let _ = Beat.note(start, room, stacked, fit)
        whole
        .onChange(of: [head, ground, second], initial: true) { desk.cover(writes ? head + second : 0, afloat: writes ? head - ground : 0) }
        .onChange(of: stands, initial: true) { desk.stands = stands }
        .onChange(of: side) { desk.side = side }
        .onAppear {
            if writes { open?.came(id, store) }
            desk.open(id, in: store, reading: !writes)
            chat.open(id, on: desk)
            Qwen.around.withLock { $0.open = true }
        }
        .task {
            // The page for the answers is ready before the first question.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            chat.answers.show(chat.turns, busy: chat.busy, doing: chat.doing)
            chat.answers.warm()
            chat.knows = Shelf.along(id, at: desk.at, store, cloud, reading).names
        }
        .onDisappear {
            desk.close()
            // With tabs, another one is open already.
            let open = !Desk.opened.isEmpty
            Qwen.around.withLock { $0.open = open }
            chat.close(desk)
            Task {
                Task { await Organizer.tidy(store, reading, closed: id) }
                await reading.read(id)
                cloud.sync()
            }
        }
        .onChange(of: phase) { if phase != .active { desk.flush() } }
        .onChange(of: desk.gone) { path = store[id].map { Route.to($0.folder, in: store) } ?? path.filter { $0 != .notebook(id) } }
    }

    /// The page with its sheets and questions.
    private var whole: some View {
        // The page and what lies around it have their places on the left or the right in every language.
        layers.environment(\.layoutDirection, .leftToRight).environment(\.dusk, desk.dark)
        .background((desk.still && isBoard ? Color.white : .desk).ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(writes)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarVisibility(desk.still || writes ? .hidden : .visible, for: .navigationBar)
        .statusBarHidden(desk.still)
        .persistentSystemOverlays(desk.still ? .hidden : .automatic)
        .toolbar { header }
        .sheet(isPresented: Binding(get: { !wide && desk.overview }, set: { if !$0, desk.overview { desk.toggleOverview() } })) {
            // The first time, a sheet asks for its content before it has passed the store on to it.
            Overview(id: id, desk: desk).environment(store).presentationDetents([.medium, .large])
        }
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
        .modifier(Going(id: id, desk: desk, chat: chat, go: go))
        .modifier(Adding(desk: desk, importing: $importing, shooting: $shooting, choosing: $choosing))
    }

    private var layers: some View {
        ZStack {
            DeskCanvas(desk: desk).ignoresSafeArea()
            if desk.still {
                EmptyView()
            } else if writes {
                if !solid, tabs == 0, (scheme == .dark) != desk.dark { clock }
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if stands, desk.panel { asking(.column, CGSize(width: room, height: 0)).frame(width: column).transition(.move(edge: .trailing)) }
                }
                // Below the bar, or as high as the window.
                .padding(.top, ground)
                VStack(spacing: 0) {
                    if solid { across } else {
                        if tabs > 0 {
                            VStack(spacing: 0) {
                                tabRow
                                // The open tab runs out into this.
                                Color.clear.frame(height: TabRow.base)
                            }
                            .barGround()
                            .covers(desk, "tabs")
                            .padding(.bottom, Self.gap)
                        }
                        pills.frame(height: buttons, alignment: .top)
                    }
                    Spacer(minLength: 0)
                }
                .onGeometryChange(for: Double.self) { $0.size.width } action: { if !Beat.stuck { take(room: $0) } }
                toolbox
                ZStack { floating }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.top, head)
                TraceCanvas(desk: desk).ignoresSafeArea().allowsHitTesting(false)
            } else {
                Bar()
                floating
            }
            if desk.still || !writes, !isBoard, !desk.panel || stands { Counter(desk: desk) }
            VStack(spacing: 8) {
                if writes {
                    SetUpWord()
                    Dictating(desk: desk)
                }
                RemarkBar(desk: desk, covered: desk.panel && !stands)
            }
                .padding(.bottom, 60).padding(.trailing, side)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.keyboard)
                .modifier(Shy(desk: desk))
            if writes { LaserCanvas(desk: desk).ignoresSafeArea().allowsHitTesting(false) }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { if !writes { take(room: $0) } }
        .coordinateSpace(.named(Self.space))
    }

    private static let space = "notebook"

    /// Where nothing else is at the top, the clock and the battery lie on the paper. They are as light or dark as the app:
    /// on paper that is too, nobody could read them.
    private var clock: some View {
        Color.clear.frame(height: 6)
            .background { LinearGradient(colors: [.desk, .desk.opacity(0.75), .desk.opacity(0)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .top) }
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }

    // MARK: Over the page

    @ViewBuilder private var floating: some View {
        if writes {
            GeometryReader { SqueezeMenu(desk: desk, area: free($0)) }.ignoresSafeArea(edges: .bottom)
        }
        if writes {
            low
            feet
        }
        if wide, desk.overview {
            let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
            Overview(id: id, desk: desk)
                .frame(width: Overview.width)
                .clipShape(shape)
                .modifier(Glass(shape: shape, steady: true, high: true))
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
            GeometryReader { Hanging(desk: desk, area: free($0), tools: bar.tools) }.ignoresSafeArea(edges: .bottom)
        }
    }

    private func asking(_ form: AskPanel.Form, _ area: CGSize, typing: Bool = false) -> some View {
        AskPanel(id: id, desk: desk, chat: chat, form: form, area: area, under: under, typing: typing, roomy: roomy)
    }

    /// The window without what the answers take of it.
    private func free(_ proxy: GeometryProxy) -> CGRect {
        let all = proxy.frame(in: .global)
        return CGRect(x: all.minX, y: all.minY, width: all.width - side, height: all.height)
    }

    /// How far the overview pushes what is on the left.
    private var beside: Double { wide && desk.overview ? Overview.width + 12 : 0 }

    private func go(_ way: [Route]) {
        var plain = Transaction()
        // From one notebook to another without passing the folder.
        plain.disablesAnimations = !way.isEmpty
        withTransaction(plain) { path = way }
    }

    // MARK: The buttons

    /// What was measured counts only if it really is another size. A row that is as wide as the window can be wider by the
    /// very last digit. Its buttons would then be of another size, which gives another last digit, and so on without end.
    private func take(room new: Double) { if abs(new - room) > 0.5 { room = new } }
    private func take(start new: Double) { if abs(new - start) > 0.5 { start = new } }

    /// In one bar, up to the edge of the screen. The tools lie on it, until they are taken to another side.
    private var across: some View {
        let bar = bar, fit = fit
        return VStack(spacing: 0) {
            if !tabsLow { tabRow }
            HStack(spacing: 0) {
                row(bar, .left, fit).onGeometryChange(for: Double.self) { $0.frame(in: .named(Self.space)).minX } action: { if !Beat.stuck { take(start: $0) } }
                Spacer(minLength: 0)
                row(bar, .right, fit)
            }
            .padding(.horizontal, 12)
            .frame(height: stacked ? above : buttons)
            .rowBesideWindowButtons()
            .frame(height: buttons, alignment: .top)
            if tabsLow { tabRow }
        }
        .barGround()
        .covers(desk, "bar")
    }

    /// The open notebooks, once there is more than one, with the way home before them.
    @ViewBuilder private var tabRow: some View {
        if tabs > 0, let open {
            // The button is higher than the row, and may not make it higher: its shade would lie twice at the edge.
            let all = HStack(spacing: 0) {
                HStack(spacing: 0) { if homeUp { homeButton(0.9 * tabSize).frame(height: 30 * tabSize).padding(tabsLow ? .bottom : .top, TabRow.top) } }
                    .frame(maxHeight: .infinity)
                    .padding(.leading, 12)
                    // Also under the buttons of a window.
                    .background { TabShade().padding(.leading, -400) }
                TabRow(id: id, tabs: open, desk: desk, size: tabSize, low: tabsLow) { other in go(Route.to(store[other]?.folder, in: store) + [.notebook(other)]) }
            }
            all.besideWindowButtons().frame(height: open.tall(tabSize))
                .background(alignment: .top) { if !tabsLow { Color.clear.frame(height: 0).background { TabShade().ignoresSafeArea(edges: .top) } } }
        }
    }

    private func homeButton(_ size: Double) -> some View {
        button(.home, size) { path = Route.to(store[id]?.folder, in: store) }.accessibilityIdentifier("home")
    }

    private func row(_ bar: TopBar, _ zone: TopBar.Zone, _ fit: Double) -> some View {
        HStack(spacing: 0) { ForEach(bar[zone]) { item($0.item, $0.size * fit) } }
    }

    /// Without a bar: the ways out on the left, and what else there is on the right. Between them is room for the tools.
    private var pills: some View {
        let bar = bar, fit = fit
        return ZStack(alignment: .top) {
            pill(bar, .left, fit).onGeometryChange(for: Double.self) { $0.frame(in: .named(Self.space)).minX } action: { if !Beat.stuck { take(start: $0) } }
                .covers(desk, "left")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)
                .rowBesideWindowButtons()
            pill(bar, .right, fit).covers(desk, "right").frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 12 + side)
        }
        .padding(.top, 2)
    }

    /// Below the bar: back and forth, or what else was put there. It makes room for the pen.
    private var low: some View {
        let bar = bar, fit = bar.fit(room - side - beside, TopBar.Zone.low)
        return BarLayout { ForEach(TopBar.Zone.low, id: \.self) { zone in HStack(spacing: 0) { pill(bar, zone, fit) } } }
            .padding(12).padding(.leading, beside).padding(.trailing, side)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea(.keyboard)
            .modifier(Shy(desk: desk))
    }

    /// At the bottom of the page: its number, or what else was put there.
    private var feet: some View {
        let bar = bar, fit = bar.fit(room - side - beside, TopBar.Zone.feet)
        return BarLayout { ForEach(TopBar.Zone.feet, id: \.self) { zone in HStack(spacing: 0) { pill(bar, zone, fit) } } }
            .padding(12).padding(.leading, beside).padding(.trailing, side)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .ignoresSafeArea(.keyboard)
            .modifier(Shy(desk: desk))
    }

    @ViewBuilder private func pill(_ bar: TopBar, _ zone: TopBar.Zone, _ fit: Double) -> some View {
        if !bar[zone].isEmpty {
            row(bar, zone, fit)
                .padding(.horizontal, 4)
                .frame(height: bar.tall(fit, zone.line))
                .modifier(Pill())
                .modifier(Passing(desk: desk, items: bar[zone].map(\.item)))
        }
    }

    @ViewBuilder private var toolbox: some View {
        let bar = bar, fit = fit
        if !bar[.middle].isEmpty {
            Toolbox(desk: desk, bar: bar, left: stacked ? 0 : start + bar.wide(.left, fit), right: stacked ? 0 : 12 + bar.wide(.right, fit), above: above + (tabsLow ? 0 : tabs), head: head, below: tabsLow ? tabs : 0, under: under, beside: beside, side: side, solid: solid) { fit in
                ForEach(bar[.middle]) { item($0.item, $0.size * fit) }
            }
        }
    }

    @ViewBuilder private func item(_ item: BarItem, _ size: Double) -> some View {
        switch item {
        case .home: homeButton(size)
        case .pages: button(item, size, lit: desk.overview) { desk.toggleOverview() }
        case .read: button(item, size) { desk.toggleStill() }
        case .pen, .fountain, .liner, .brush, .pencil, .marker, .eraser, .lasso, .shape, .note, .text, .laser, .tape:
            if let tool = Tool(rawValue: item.rawValue) { ToolButton(desk: desk, tool: tool, size: size) }
        case .all: button(item, size) { desk.showAll() }
        case .page: menu(item, size) { pageMenu }.popover(isPresented: Binding { laying && !papered } set: { laying = $0 }) { SheetPicker(desk: desk) }
        case .share: menu(item, size) { shareMenu }
        case .ai: button(item, size, lit: desk.panel) { desk.togglePanel() }
        case .undo, .redo: Step(desk: desk, item: item, size: size)
        case .photo: menu(item, size) { insertMenu }.menuOrder(.fixed)
        case .paste: button(item, size) { desk.paste() }
        case .template: button(item, size, lit: laying) { laying = true }.popover(isPresented: Binding { laying && papered } set: { laying = $0 }) { SheetPicker(desk: desk) }
        case .bookmark: Ribbon(id: id, desk: desk, size: size)
        case .number, .zoom: Count(desk: desk, item: item, size: size)
        case .closer: button(item, size) { desk.zoom(closer: true) }
        case .away: button(item, size) { desk.zoom(closer: false) }
        case .sticker: StickerButton(desk: desk, size: size)
        case .timer: TimerButton(size: size)
        case .speech: SpeechButton(desk: desk, size: size)
        case .ruler: button(item, size, lit: desk.ruled) { desk.rule() }
        case .colours, .widths: Spread(desk: desk, item: item, size: size)
        }
    }

    /// The paper has a button of its own, and is not only in the menu of the page.
    private var papered: Bool { bar.place(of: .template) != nil }

    private func button(_ item: BarItem, _ size: Double, lit: Bool = false, _ act: @escaping () -> Void) -> some View { BarButton(item: item, size: size, lit: lit, act: act) }

    private func menu(_ item: BarItem, _ size: Double, @ViewBuilder _ inside: () -> some View) -> some View {
        Menu(content: inside) { BarSign(item: item, size: size) }
            .buttonStyle(.plain).accessibilityLabel(item.name)
    }

    /// What can be put on the page.
    @ViewBuilder private var insertMenu: some View {
        if Camera.there { Button("Take a photo", systemImage: "camera") { shooting = true } }
        Button("Choose a photo", systemImage: "photo") { choosing = true }
        Button("Paste", systemImage: "doc.on.clipboard") { desk.paste() }
    }

    @ViewBuilder private var pageMenu: some View {
        Section {
            Button("Add before", systemImage: desk.down ? "arrow.up" : "arrow.left") { desk.addPage(.before) }
            Button("Add after", systemImage: desk.down ? "arrow.down" : "arrow.right") { desk.addPage(.after) }
            Button("Add a PDF or slides", systemImage: "doc.richtext") { importing = true }
        }
        Section {
            if desk.turns {
                Picker(selection: Binding { desk.wide } set: { desk.turn(wide: $0) }) {
                    Label("Portrait", systemImage: "rectangle.portrait").tag(false)
                    Label("Landscape", systemImage: "rectangle").tag(true)
                } label: { Label("This page", systemImage: desk.wide ? "rectangle" : "rectangle.portrait") }
                .pickerStyle(.menu)
            }
            Picker(selection: Binding { desk.down } set: { desk.scroll(down: $0) }) {
                Label("Sideways", systemImage: "arrow.left.and.right").tag(false)
                Label("Downwards", systemImage: "arrow.up.and.down").tag(true)
            } label: { Label("Scrolling", systemImage: desk.down ? "arrow.up.and.down" : "arrow.left.and.right") }
            .pickerStyle(.menu)
        }
        Section {
            // Without the plus in the bar, what it has is here.
            if bar.place(of: .photo) == nil { insertMenu }
            Button("Copy page", systemImage: "doc.on.doc") { desk.copyPage() }
        }
        if !isCanvas { Section {
            Button(BarItem.template.name, systemImage: BarItem.template.symbol) { laying = true }
        } }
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
            Button(isCanvas ? "All pages" : "Whole notebook", systemImage: "book.closed") { share(true) }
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
                let size = CGSize(width: area.width * scale, height: area.height * scale), inside = Export.picture(book, page, scale: scale, shown: true)
                return UIImage(data: Desk.render(size) { _ in inside.draw(in: CGRect(origin: .zero, size: size)) })
            }
            if let picture { Front.show(UIActivityViewController(activityItems: [picture], applicationActivities: nil)) { CGRect(x: $0.maxX - 107, y: 36, width: 36, height: 36) } }
        }
    }

    // MARK: The header of a phone

    /// Whether there is room for four buttons beside the name. Where there isn't, iOS would put the last one, the AI's,
    /// behind three dots, or leave the name out. The number of the page leads to the pages too.
    private var ample: Bool { if #available(iOS 26, *) { room >= 400 } else { room >= 500 } }

    @ToolbarContentBuilder private var header: some ToolbarContent {
        if !writes {
            ToolbarItemGroup(placement: wide ? .topBarLeading : .topBarTrailing) {
                if ample { Button("Pages", systemImage: "sidebar.left") { desk.toggleOverview() } }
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
                Button {
                    First.shared.found(.ask)
                    desk.togglePanel()
                } label: { Label { Text(Job.answers.name) } icon: { Mark(.answers).modifier(Hopping(clues: [.ask])) } }
            }
            .plain
        }
    }

    /// Hands out a PDF of this page, or of all.
    private func share(_ all: Bool) {
        desk.flush()
        guard var book = store[id] else { return }
        let name = all ? book.name : String(localized: "\(book.name), page \(desk.at + 1)")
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

// MARK: What changes while something is written
// Each of these is drawn again on its own, and not the whole screen with it.

/// A button that does one thing.
private struct BarButton: View {
    let item: BarItem
    let size: Double
    var symbol: String?
    var text: String?
    var on = true
    var lit = false
    let act: () -> Void

    var body: some View {
        Button(action: act) { BarSign(item: item, size: size, symbol: symbol, text: text, on: on, lit: lit) }
            .buttonStyle(Springy(depth: 0.82, lift: 1)).disabled(!on).accessibilityLabel(item.name)
    }
}

/// Back and forth.
private struct Step: View {
    let desk: Desk
    let item: BarItem
    let size: Double

    var body: some View {
        let back = item == .undo
        BarButton(item: item, size: size, on: back ? desk.canUndo : desk.canRedo) { if back { desk.undo() } else { desk.redo() } }
    }
}

/// The number of the open page, with all of them behind it, or how large it is. A tap makes it as wide as the screen.
private struct Count: View {
    let desk: Desk
    let item: BarItem
    let size: Double

    var body: some View {
        if item == .number {
            BarButton(item: item, size: size, text: "\(desk.at + 1)/\(desk.count)") { desk.toggleOverview() }
                .accessibilityValue("\(desk.at + 1) of \(desk.count)").accessibilityIdentifier("count")
        } else {
            BarButton(item: item, size: size, text: "\(desk.zoom)%") { desk.fitWidth() }
                .accessibilityValue("\(desk.zoom) percent").accessibilityIdentifier("zoom")
        }
    }
}

/// A glass with nothing but numbers comes up for a moment when they change, if they aren't always to be there.
private struct Passing: ViewModifier {
    let desk: Desk
    let items: [BarItem]
    @AppStorage(TopBar.staysKey) private var stays = false
    @State private var shown = false
    /// Not when the notebook is opened.
    @State private var began = Date.now

    func body(content: Content) -> some View {
        if stays || !items.allSatisfy(\.counts) { content } else {
            content.opacity(shown ? 1 : 0).allowsHitTesting(shown)
                .task(id: [items.contains(.number) ? [desk.at, desk.count] : [], items.contains(.zoom) ? [desk.zoom] : []]) {
                    guard began.timeIntervalSinceNow < -1 else { return }
                    withAnimation(.easeOut(duration: 0.15)) { shown = true }
                    try? await Task.sleep(for: .seconds(1.6))
                    if !Task.isCancelled { withAnimation(.easeOut(duration: 0.4)) { shown = false } }
                }
        }
    }
}

/// The bookmark of the open page.
private struct Ribbon: View {
    let id: UUID
    let desk: Desk
    let size: Double
    @Environment(Store.self) private var store

    var body: some View {
        let book = store[id], page = book.flatMap { $0.pages.indices.contains(desk.at) ? $0.pages[desk.at] : nil }
        BarButton(item: .bookmark, size: size, symbol: page.map { book?.marks?.contains($0) == true } == true ? "bookmark.fill" : "bookmark") { if let page { desk.mark(page) } }
    }
}

/// Goes away while something is written.
private struct Shy: ViewModifier {
    let desk: Desk
    func body(content: Content) -> some View { content.opacity(desk.writing ? 0 : 1).allowsHitTesting(!desk.writing) }
}

/// Down on the right: the number of the page, where pages are only read. On an iPhone all of them are behind it.
private struct Counter: View {
    let desk: Desk

    var body: some View {
        let opens = Phone.here && !desk.still
        Text("\(desk.at + 1)/\(desk.count)").font(.footnote.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
            .padding(.horizontal, 13).frame(height: 32)
            .modifier(Glass(shape: Capsule(), steady: true))
            .accessibilityLabel("Page \(desk.at + 1) of \(desk.count)")
            .accessibilityIdentifier("count")
            .accessibilityAddTraits(opens ? .isButton : [])
            .padding(16)
            .contentShape(Rectangle())
            .onTapGesture { desk.toggleOverview() }
            .allowsHitTesting(opens)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .transition(.opacity)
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
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { desk.insert(image) } else { desk.trouble = String(localized: "This photo can't be opened.") }
                }
            }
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
