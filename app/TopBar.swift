import SwiftUI

/// Everything that can stand in the bar above a notebook, and over its pages.
enum BarItem: String, Codable, CaseIterable, Identifiable {
    case home, pages, read, pen, marker, eraser, lasso, page, share, ai, undo, redo, photo, paste, template, bookmark, shape, note, text, all
    case fountain, liner, brush, pencil, laser, number, zoom, closer, away, ruler, colours, widths
    case sticker, tape, timer, speech, comment
    var id: String { rawValue }

    var name: String { String(localized: label) }
    private var label: LocalizedStringResource {
        switch self {
        case .home: "Home"
        case .pages: "Pages"
        case .read: "Read"
        case .pen: "Pen"
        case .marker: "Highlighter"
        case .eraser: "Eraser"
        case .lasso: "Lasso"
        case .page: "Page"
        case .share: "Share"
        case .ai: "\(Job.answers.name)"
        case .undo: "Undo"
        case .redo: "Redo"
        case .photo: "Insert"
        case .paste: "Paste"
        case .template: "Paper"
        case .bookmark: "Bookmark"
        case .shape: "Shape"
        case .note: "Note"
        case .text: "Text"
        case .all: "Show all"
        case .fountain: "Fountain pen"
        case .liner: "Fineliner"
        case .brush: "Brush"
        case .pencil: "Pencil"
        case .laser: "Laser pointer"
        case .number: "Page number"
        case .zoom: "Zoom level"
        case .closer: "Zoom in"
        case .away: "Zoom out"
        case .ruler: "Ruler"
        case .colours: "Colours"
        case .widths: "Width"
        case .sticker: "Stickers"
        case .tape: "Tape"
        case .timer: "Timer"
        case .speech: "Speech"
        case .comment: "Comment"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .pages: "sidebar.left"
        case .read: "book"
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .eraser: "eraser"
        case .lasso: "rectangle.dashed"
        case .page: "doc.badge.plus"
        case .share: "square.and.arrow.up"
        case .ai: "sparkle"
        case .undo: "arrow.uturn.backward"
        case .redo: "arrow.uturn.forward"
        case .photo: "plus"
        case .paste: "doc.on.clipboard"
        case .template: "squareshape.split.3x3"
        case .bookmark: "bookmark"
        case .shape: "square.on.circle"
        case .note: Thing.Kind.note.symbol
        case .text: Thing.Kind.text.symbol
        case .all: "arrow.up.left.and.arrow.down.right"
        // These are drawn here.
        case .fountain, .liner, .brush, .pencil, .laser, .tape: rawValue
        case .number: "number"
        case .zoom: "percent"
        case .closer: "plus.magnifyingglass"
        case .away: "minus.magnifyingglass"
        case .ruler: "ruler"
        case .colours: "paintpalette"
        case .widths: "lineweight"
        case .sticker: "face.smiling"
        case .timer: "timer"
        case .speech: "mic"
        case .comment: "text.bubble"
        }
    }

    /// Shows a number, and not a sign.
    var counts: Bool { self == .number || self == .zoom }
    /// Lies there with all that it has to choose, and not behind one sign.
    var spreads: Bool { self == .colours || self == .widths }
    /// How many of them, and how much room each takes.
    var parts: Int { self == .colours ? 5 : 3 }
    static let part = 33.0
    /// How much room it takes in a row.
    var long: Double { spreads ? Double(parts) * Self.part : counts ? 58 : 40 }
}

/// The buttons above a notebook as they were set up: which one is where, and how large it is. Every notebook has the
/// same.
struct TopBar: Codable, Equatable {
    /// Three places are in the bar, with the tools in the middle, three are below it, and three at the bottom of the
    /// page. What is over the page goes away while something is written.
    enum Zone: String, CaseIterable {
        case left, middle, right, below, belowMiddle = "below.middle", belowRight = "below.right"
        case foot, footMiddle = "foot.middle", footRight = "foot.right"
        static let row: [Zone] = [.left, .middle, .right]
        static let low: [Zone] = [.below, .belowMiddle, .belowRight]
        static let feet: [Zone] = [.foot, .footMiddle, .footRight]
        /// It and the places beside it.
        var line: [Zone] { [Self.row, Self.low, Self.feet].first { $0.contains(self) } ?? Self.row }
    }
    struct Piece: Codable, Equatable, Identifiable {
        var item: BarItem
        var size = 1.0
        var id: BarItem { item }

        static func row(_ items: BarItem...) -> [Piece] { items.map { Piece(item: $0) } }
    }

    /// Whether there is a bar across the top. Without one the buttons float over the page.
    static let solidKey = "bar.solid"
    /// How much of the page shines through the bar and the buttons over it. Until it is chosen, a little through the bar.
    static let glassKey = "bar.glass"
    static let key = "bar"
    /// A whiteboard has a bar of its own, without what is only for pages.
    static let boardKey = "bar.board"
    static let canvasKey = "bar.canvas"
    static let notOnBoards: Set<BarItem> = [.pages, .read, .page, .template, .bookmark, .number]
    /// Whose bar it is.
    enum Kind: CaseIterable {
        case book, board, canvas

        var name: String { String(localized: label) }
        private var label: LocalizedStringResource {
            switch self {
            case .book: "Notebooks"
            case .board: "Whiteboards"
            case .canvas: "Canvases"
            }
        }
        var key: String {
            switch self {
            case .book: TopBar.key
            case .board: TopBar.boardKey
            case .canvas: TopBar.canvasKey
            }
        }
        /// Until it is set up differently.
        var usual: TopBar {
            switch self {
            case .book: .usual
            case .board: .board
            case .canvas: .canvas
            }
        }
        /// What it was in the first builds, with only a few tools. A button for the paper came a little later.
        fileprivate func past(paper: Bool) -> TopBar {
            var few = usual
            switch self {
            case .book:
                few[.middle] = Piece.row(.pen, .marker, .eraser, .lasso)
                if paper { few[.right] = Piece.row(.photo, .template, .page, .share, .ai) }
            case .board: few[.middle] = Piece.row(.pen, .marker, .eraser, .lasso, .shape, .note, .text)
            case .canvas: few[.middle] = Piece.row(.pencil, .brush, .fountain, .shape, .eraser)
            }
            return few
        }
        /// What means nothing there. A canvas is always plain white.
        var without: Set<BarItem> {
            switch self {
            case .book: [.all]
            case .board: TopBar.notOnBoards
            case .canvas: [.all, .template]
            }
        }
    }
    /// Whether the number of the page and the zoom are always there, and not only for a moment when they change.
    static let staysKey = "number.stays"
    static let sizes = 0.7...1.6
    /// Every tool is there from the start, so that nobody has to look for one: what writes, what marks, takes away and
    /// moves, what is put on the page, and what only points.
    static let tools = Piece.row(.pen, .fountain, .liner, .pencil, .brush, .marker, .eraser, .lasso, .shape, .ruler, .text, .note, .laser)
    static let usual = TopBar(groups: [
        "left": Piece.row(.home, .pages, .read), "middle": tools, "right": Piece.row(.photo, .page, .share, .ai),
        "below": Piece.row(.undo, .redo), "foot.right": Piece.row(.number),
    ])
    static let board = TopBar(groups: [
        "left": Piece.row(.home, .all), "middle": tools, "right": Piece.row(.photo, .share, .ai), "below": Piece.row(.undo, .redo),
    ])
    /// A canvas has what one sketches with, and the pencil comes first.
    static let canvas = TopBar(groups: [
        "left": Piece.row(.home, .pages), "middle": Piece.row(.pencil, .liner, .fountain, .brush, .marker, .eraser, .lasso, .shape, .ruler),
        "right": Piece.row(.photo, .page, .share, .ai), "below": Piece.row(.undo, .redo),
    ])

    private var groups: [String: [Piece]]
    /// Whether the number of the page was known when it was set up.
    private var numbers: Bool?
    /// Only the builds before 203 kept this.
    private var paper: Bool?
    private enum CodingKeys: String, CodingKey { case groups, numbers, paper }

    subscript(_ zone: Zone) -> [Piece] {
        get { groups[zone.rawValue] ?? [] }
        set { groups[zone.rawValue] = newValue }
    }

    init(groups: [String: [Piece]]) { (self.groups, numbers) = (groups, true) }

    /// A button that this version doesn't know is left out. All others stay where they were put.
    init(from decoder: Decoder) throws {
        struct Some: Decodable {
            let piece: Piece?
            init(from decoder: Decoder) throws { piece = try? Piece(from: decoder) }
        }
        let kept = try decoder.container(keyedBy: CodingKeys.self)
        groups = try kept.decode([String: [Some]].self, forKey: .groups).mapValues { $0.compactMap(\.piece) }
        numbers = try kept.decodeIfPresent(Bool.self, forKey: .numbers)
        paper = try kept.decodeIfPresent(Bool.self, forKey: .paper)
    }

    /// The last ones that were read. They are asked for again and again while something moves, and hardly ever change.
    @MainActor private static var known: [Kind: (data: Data, bar: TopBar)] = [:]

    @MainActor static func kept(_ data: Data, _ kind: Kind) -> TopBar {
        if let last = known[kind], last.data == data { return last.bar }
        let bar = TopBar(data, kind)
        known[kind] = (data, bar)
        return bar
    }

    /// The one that is in use now.
    @MainActor static func kept(_ kind: Kind) -> TopBar { kept(UserDefaults.standard.data(forKey: kind.key) ?? Data(), kind) }

    /// The tools in it that let something hang down.
    var tools: [Tool] { Zone.allCases.flatMap { self[$0] }.compactMap { Tool(rawValue: $0.item.rawValue) }.filter { $0 != .note && $0 != .text } }

    init(_ data: Data, _ kind: Kind = .book) {
        self = (try? JSONDecoder().decode(TopBar.self, from: data)) ?? kind.usual
        let (old, withPaper) = (numbers != true || paper != nil, paper == true)
        // A bar from before gets it once. Put away again, it stays away.
        if numbers != true, kind == .book, place(of: .number) == nil { move(.number, to: .footRight) }
        (numbers, paper) = (true, nil)
        // The first builds also kept it when it was the usual one. Whoever never changed it gets the new one. Since then
        // whatever is kept was set up by somebody, and stays as it is.
        if old, looks(like: kind.past(paper: withPaper)) { self = kind.usual }
    }
    var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }

    func looks(like other: TopBar) -> Bool { Zone.allCases.allSatisfy { self[$0] == other[$0] } }

    /// What stands nowhere.
    var unused: [BarItem] { BarItem.allCases.filter { place(of: $0) == nil } }

    func place(of item: BarItem) -> (zone: Zone, index: Int)? {
        for zone in Zone.allCases { if let index = self[zone].firstIndex(where: { $0.item == item }) { return (zone, index) } }
        return nil
    }

    /// Puts a button somewhere else, or away. The way home can't be put away.
    mutating func move(_ item: BarItem, to zone: Zone?, at index: Int = 0) {
        guard zone != nil || item != .home else { return }
        var piece = Piece(item: item, size: common)
        if let old = place(of: item) { piece = self[old.zone].remove(at: old.index) }
        if let zone { self[zone].insert(piece, at: min(max(index, 0), self[zone].count)) }
    }

    /// Puts a button back to where it is at first, after those that come before it there.
    mutating func restore(_ item: BarItem, from usual: TopBar) {
        guard let place = usual.place(of: item) else { return }
        let before = usual[place.zone].prefix(place.index).map(\.item)
        move(item, to: place.zone, at: (self[place.zone].lastIndex { before.contains($0.item) } ?? -1) + 1)
    }

    /// How large the buttons are. One that comes back is no smaller or larger than the others.
    var common: Double { self[.middle].first?.size ?? self[.left].first?.size ?? 1 }

    func size(of item: BarItem) -> Double? { place(of: item).map { self[$0.zone][$0.index].size } }

    mutating func resize(_ item: BarItem?, to size: Double) {
        for zone in Zone.allCases { for index in self[zone].indices where item == nil || self[zone][index].item == item { self[zone][index].size = size } }
    }

    // MARK: Room

    /// How much longer the glass with the tools is, for the grip it is carried by.
    static let grip = 24.0
    /// How far what is below the bar reaches down, from there.
    static let low = 56.0

    /// How long the buttons of a place are in a row, or below each other, and how wide a glass around them is.
    func long(_ zone: Zone, upright: Bool = false) -> Double { self[zone].reduce(0) { $0 + (upright && !$1.item.spreads ? 40 : $1.item.long) * $1.size } }
    func wide(_ zone: Zone, _ fit: Double) -> Double { self[zone].isEmpty ? 0 : long(zone) * fit + 8 }

    /// How much smaller than they were set up the buttons have to be for all of these to fit beside each other.
    func fit(_ width: Double, _ zones: [Zone], solid: Bool = false) -> Double {
        let some = zones.filter { !self[$0].isEmpty }, edges = (solid ? 64 : 16 + 16 * Double(some.count)) + (some.contains(.middle) ? Self.grip - 8 : 0)
        return min(1, max(0.4, (width - edges) / max(some.reduce(0) { $0 + long($1) }, 1)))
    }

    /// In a narrow window the tools have a row of their own: beside the others, all buttons would be much smaller than
    /// they were set up.
    func stacks(_ width: Double, solid: Bool) -> Bool {
        !self[.middle].isEmpty && !(self[.left] + self[.right]).isEmpty && fit(width, Zone.row, solid: solid) < 0.85
    }

    /// Any smaller, and a finger misses the button.
    static let least = 0.8

    /// How much smaller the tools have to be in a row of their own. If that is too small they keep their size, and the row
    /// rolls.
    func alone(_ width: Double) -> Double { squeezed(width) < Self.least ? 1 : squeezed(width) }
    /// The same if all of them have to be in sight.
    func squeezed(_ width: Double) -> Double { min(1, max(0.4, (width - 16 - Self.grip) / max(long(.middle), 1))) }

    /// How high a row of these is.
    func tall(_ fit: Double, _ zones: [Zone] = Zone.row) -> Double { max(40, 44 * fit * (zones.flatMap { self[$0].map(\.size) }.max() ?? 1)) }
}

/// Left, middle and right. The middle stays in the middle for as long as the others leave it there.
struct BarLayout: Layout {
    func sizeThatFits(proposal size: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: size.width ?? 600, height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 44)
    }

    func placeSubviews(in box: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let wide = subviews.map { $0.sizeThatFits(.unspecified).width }
        let first = box.minX + wide[0] + 8, last = box.maxX - wide[2] - 8 - wide[1]
        subviews[0].place(at: CGPoint(x: box.minX, y: box.midY), anchor: .leading, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: max(first, min(last, box.midX - wide[1] / 2)), y: box.midY), anchor: .leading, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: box.maxX, y: box.midY), anchor: .trailing, proposal: .unspecified)
    }
}

/// The sign of a button in the bar.
struct BarSign: View {
    let item: BarItem
    let size: Double
    var symbol: String?
    /// The number it shows.
    var text: String?
    var on = true
    /// What it opens is open.
    var lit = false
    /// Where there is no room for all that it has to choose.
    var folded = false
    @Environment(\.dock) private var dock

    var body: some View {
        if item.spreads, !folded { Spread.Sample(item: item, size: size) } else { sign }
    }

    private var sign: some View {
        Group {
            if item == .ai { Mark(.answers, size: 24 * size).foregroundStyle(Color.sign) } else if item.counts || text != nil {
                Text(text ?? (item == .number ? "3/12" : "100%")).font(.system(size: 14 * size, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Color.sign.opacity(0.85))
            } else { ToolSign(symbol: symbol ?? item.symbol, color: color, size: 17 * size).opacity(on ? 1 : 0.3) }
        }
        .frame(width: (item.counts && !dock.upright ? item.long : 36) * size, height: 36 * size)
        .modifier(Lit(on: lit))
        .frame(width: (dock.upright ? 44 : folded ? 40 : item.long) * size, height: (dock.upright ? 40 : 44) * size)
        .contentShape(Rectangle())
        .modifier(Near(lift: on ? 1.14 : 1))
    }

    /// Only where the bar is set up: in a notebook the tools have buttons of their own.
    private var color: String? { Tool(rawValue: item.rawValue).flatMap { $0.coloured ? Ink.last($0) : nil } }
}

extension View {
    /// The ground of the bar, up to the edge of the screen.
    func barGround() -> some View { modifier(BarGround()) }

    /// Beside the buttons of a window that doesn't fill the screen. Asked for a whole row: one button alone would only be
    /// moved, and lie under the next one. What is read from the right has them on either side.
    @ViewBuilder func besideWindowButtons(_ on: Bool = true) -> some View {
        if #available(iOS 26, *), on { containerCornerOffset(Tongue.backwards ? .horizontal : .leading, sizeToFit: true) } else { self }
    }

    /// The same for a row whose buttons are as large as the room allows. The system looks at where something begins, and
    /// takes room from it. Asked for the row itself, which begins a little lower the smaller its buttons are, the two would
    /// chase each other without end. So it is asked for the strip with the signs, which is always at the same place.
    func rowBesideWindowButtons() -> some View {
        padding(.top, -12).frame(height: 20, alignment: .top).besideWindowButtons().padding(.top, 12)
    }
}

private struct BarGround: ViewModifier {
    @AppStorage(TopBar.glassKey) private var clear: Double?

    func body(content: Content) -> some View {
        // Faint things would blend with what is behind the material.
        content.environment(\.backgroundMaterial, nil)
            .background {
                Group {
                    if let clear, clear > 0 { Pane(shape: Rectangle(), clear: clear) } else if clear != nil { Color.card } else {
                        Rectangle().fill(.regularMaterial).overlay { Color.veil }
                    }
                }
                .ignoresSafeArea(edges: .top)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.13)).frame(height: 0.5).allowsHitTesting(false) }
    }
}

/// The ground of buttons that float over the page.
struct Pill: ViewModifier {
    var bare = false
    @AppStorage(TopBar.glassKey) private var clear: Double?
    func body(content: Content) -> some View { content.modifier(Glass(shape: Capsule(), steady: true, bare: bare, clear: clear)) }
}

// MARK: Setting it up

/// The top of an empty page, just as it will be: its buttons are dragged to where they should be. Anywhere else they are
/// put away, and one that is thrown needn't be carried there.
struct BarEditor: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TopBar.solidKey) private var solid = true
    @AppStorage(TopBar.key) private var pages = Data()
    @AppStorage(TopBar.boardKey) private var boards = Data()
    @AppStorage(TopBar.canvasKey) private var canvases = Data()
    /// Whose bar is set up.
    @State private var kind = TopBar.Kind.book
    @State private var bar = TopBar.usual
    /// The button under the finger, and the one that was tapped.
    @State private var held: BarItem?
    @State private var picked: BarItem?
    /// Where the finger took it from, and how large it was there. nil if it was put away.
    @State private var start: (zone: TopBar.Zone, index: Int, size: Double)?
    /// The one that was let go and is on its way to its place, and how large it is there.
    @State private var landing: BarItem?
    @State private var small: Double?
    @State private var finger = CGPoint.zero
    @State private var map = Map()

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // A tap beside the buttons.
                Color.clear.contentShape(Rectangle()).onTapGesture { withAnimation(.snappy(duration: 0.2)) { picked = nil } }
                // It begins without any size, where the tools would go to a row of their own.
                if proxy.size.width > 0 { all(proxy.size.width).transition(.identity) }
            }
            // One for the whole screen: a button that changes its place would lose a gesture of its own.
            .overlayPreferenceValue(Lies.self) { lies in
                GeometryReader { proxy in
                    Grip(map: map, boxes: lies.mapValues { proxy[$0] }, finds: { item(at: $0) != nil }, moves: follow, leaves: letGo, lost: { if let held { land(held) } })
                }
            }
            .overlay(alignment: .topLeading) {
                if let loose {
                    BarSign(item: loose, size: Self.big)
                        .background(Color.card.opacity(small == nil ? 1 : 0), in: RoundedRectangle(cornerRadius: 14))
                        .shadow(color: .black.opacity(small == nil ? 0.2 : 0), radius: 10, y: 4)
                        .scaleEffect(small ?? 1)
                        .position(finger)
                        .allowsHitTesting(false)
                }
            }
        }
        .background(Color.desk.ignoresSafeArea())
        // As in a notebook: left is left in every language.
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: kind, initial: true) {
            picked = nil
            bar = TopBar(kept.wrappedValue, kind)
        }
        // As long as it is the usual one, it goes along when that changes.
        .onChange(of: bar) { kept.wrappedValue = bar.looks(like: kind.usual) ? Data() : bar.data }
        // It may come back from iCloud just now.
        .onChange(of: kept.wrappedValue) {
            let new = TopBar(kept.wrappedValue, kind)
            if held == nil, !new.looks(like: bar) { withAnimation(.snappy) { bar = new } }
        }
        // Down from the top is how a button is thrown out of the bar.
        .defersSystemGestures(on: .top)
        .sensoryFeedback(.selection, trigger: held)
    }

    /// What isn't in its place now.
    private var loose: BarItem? { held ?? landing }
    private static let big = 1.25

    private var kept: Binding<Data> {
        switch kind {
        case .book: $pages
        case .board: $boards
        case .canvas: $canvases
        }
    }

    /// What is dragged is only looked at: the finger is heard by one view in front of everything.
    private func all(_ width: Double) -> some View {
        VStack(spacing: 0) {
            Group {
                top(width)
                BarLayout { ForEach(TopBar.Zone.low, id: \.self) { zone($0, bar.fit(width, TopBar.Zone.low), glass: true) } }
                    .padding(12)
            }
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            Group {
                Picker("Bar", selection: Binding { solid } set: { new in withAnimation(.snappy(duration: 0.3)) { solid = new } }) {
                    Text("With a bar").tag(true)
                    Text("Without a bar").tag(false)
                }
                .accessibilityIdentifier("bar-solid")
                Picker("For", selection: $kind) { ForEach(TopBar.Kind.allCases, id: \.self) { Text($0.name).tag($0) } }
            }
            .pickerStyle(.segmented).frame(maxWidth: 380).padding(.bottom, 14)
            Group {
                Text("Drag the buttons to where you want them. Swipe one out to put it away.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460).padding(.horizontal, 24)
                Spacer(minLength: 0)
                BarLayout { ForEach(TopBar.Zone.feet, id: \.self) { zone($0, bar.fit(width, TopBar.Zone.feet), glass: true) } }
                    .padding(12)
            }
            .allowsHitTesting(false)
            tray
        }
    }

    /// In a bar, or each place in a glass of its own.
    @ViewBuilder private func top(_ width: Double) -> some View {
        let stacked = bar.stacks(width, solid: solid), some = stacked ? [TopBar.Zone.left, .right] : TopBar.Zone.row, fit = bar.fit(width, some, solid: solid)
        let rows = VStack(spacing: 0) {
            BarLayout {
                zone(.left, fit, glass: !solid)
                if stacked { Color.clear.frame(width: 0, height: 0) } else { zone(.middle, fit, glass: !solid) }
                zone(.right, fit, glass: !solid)
            }
            .padding(.horizontal, 12)
            .besideWindowButtons()
            .frame(height: bar.tall(fit, some) + (stacked && solid ? 4 : solid ? 6 : 8))
            if stacked { zone(.middle, bar.squeezed(width), glass: !solid).frame(height: bar.tall(bar.squeezed(width), [.middle]) + (solid ? 4 : 8)) }
        }
        .lies(.bar)
        if solid { rows.barGround() } else { rows }
    }

    @ViewBuilder private func zone(_ zone: TopBar.Zone, _ fit: Double, glass: Bool) -> some View {
        let empty = bar[zone].isEmpty
        let row = HStack(spacing: 0) {
            ForEach(bar[zone]) { piece in sign(piece.item, piece.size * fit) }
            // An empty place can still be hit.
            if empty { Capsule().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [4])).frame(width: 64, height: 36).padding(.horizontal, 2) }
        }
        .padding(.horizontal, glass ? 4 : 0)
        .frame(height: bar.tall(fit, zone.line))
        .lies(.zone(zone))
        if glass, !empty { row.modifier(Pill()) } else { row }
    }

    private func sign(_ item: BarItem, _ size: Double, folded: Bool = false) -> some View {
        BarSign(item: item, size: size, folded: folded && item.spreads)
            .background { Truth(item: item) }
            .background { if picked == item { RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 2) } }
            .opacity(loose == item ? 0.2 : 1)
            .lies(.sign(item))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name)
            .accessibilityIdentifier("bar-" + item.rawValue)
            .accessibilityAddTraits(.isButton)
    }

    /// For the button that was tapped, or for all of them.
    private var sizes: some View {
        let size = Binding { picked.flatMap { bar.size(of: $0) } ?? bar.common } set: { bar.resize(picked, to: $0) }
        return VStack(spacing: 6) {
            Text(picked.map { "Size of “\($0.name)”" } ?? "Size of all buttons").font(.footnote.weight(.semibold))
            HStack(spacing: 14) {
                Image(systemName: "textformat.size.smaller")
                Slider(value: size, in: TopBar.sizes, step: 0.05) { Text("Size") }.frame(maxWidth: 320).accessibilityIdentifier("bar-size")
                Image(systemName: "textformat.size.larger")
            }
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var tray: some View {
        VStack(alignment: .leading, spacing: 10) {
            sizes
            HStack {
                Text("Not in use").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Reset") {
                    picked = nil
                    withAnimation(.snappy) { bar = kind.usual }
                }
                Button { dismiss() } label: { Text("Done").modifier(OnAccent()) }.buttonStyle(.borderedProminent)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 8) {
                ForEach(bar.unused.filter { !kind.without.contains($0) }) { item in
                    VStack(spacing: 0) {
                        sign(item, 1.1, folded: true)
                        Text(item.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
            .allowsHitTesting(false)
        }
        .padding(20)
        .asRead()
        .background { Color.card.ignoresSafeArea(edges: .bottom).allowsHitTesting(false) }
        .lies(.tray)
    }

    private func follow(_ pull: Pull) {
        guard take(pull), let held else { return }
        finger = pull.at
        bring(held, to: pull.at)
    }

    private func letGo(_ pull: Pull) {
        if take(pull), let held {
            bring(held, to: pull.at)
            let low = bar.place(of: held).map { TopBar.Zone.feet.contains($0.zone) }
            if thrown(held, pull) { change { $0.move(held, to: nil) } } else if start == nil, low ?? true, quick(-pull.speed.dy, pull) {
                // Thrown up from what is not in use, it goes back to where it is at first, or else to the bar above. On
                // its way it may just pass the bottom of the page.
                if kind.usual.place(of: held) != nil { change { $0.restore(held, from: kind.usual) } } else {
                    bring(held, to: CGPoint(x: pull.at.x + pull.speed.dx / 4, y: map.boxes[.bar]?.midY ?? 0))
                }
            }
            land(held)
        } else if pull.way <= Self.still {
            let hit = item(at: pull.at)
            withAnimation(.snappy(duration: 0.2)) { picked = hit == picked || hit.map { bar.size(of: $0) == nil } == true ? nil : hit }
        }
        if let one = picked, bar.size(of: one) == nil { picked = nil }
    }
    /// A finger that moves less than this only taps.
    private static let still = 6.0

    /// Whether the finger has a button. It takes the one it came down on as soon as it moves.
    private func take(_ pull: Pull) -> Bool {
        if held != nil { return true }
        guard pull.way > Self.still, let one = item(at: pull.from) else { return false }
        start = bar.place(of: one).map { ($0.zone, $0.index, bar[$0.zone][$0.index].size) }
        (held, landing, small, finger) = (one, nil, nil, pull.at)
        return true
    }

    /// The nearest button there. A finger may miss it by a little.
    private func item(at point: CGPoint) -> BarItem? {
        let near = BarItem.allCases.filter { map.boxes[.sign($0)]?.insetBy(dx: -6, dy: -6).contains(point) == true }
        func far(_ item: BarItem) -> Double { map.boxes[.sign(item)].map { hypot($0.midX - point.x, $0.midY - point.y) } ?? .infinity }
        return near.min { far($0) < far($1) }
    }

    private func change(_ act: (inout TopBar) -> Void) {
        var new = bar
        act(&new)
        guard new != bar else { return }
        withAnimation(.snappy(duration: 0.25)) { bar = new }
    }

    /// The button goes there at once, and the others make room.
    private func bring(_ item: BarItem, to point: CGPoint) {
        let place = spot(for: item, at: point)
        change {
            $0.move(item, to: place, at: place.map { index(of: item, in: $0, point.x) } ?? 0)
            guard let start else { return }
            // The way home can't be put away: it goes back.
            if place == nil, $0.place(of: item) != nil { $0.move(item, to: start.zone, at: start.index) }
            // On its way it may have been nowhere, where it has no size.
            $0.resize(item, to: start.size)
        }
    }

    /// The place a finger brings a button to. Away from all of them it is put away.
    private func spot(for item: BarItem, at point: CGPoint) -> TopBar.Zone? {
        let old = bar.place(of: item)?.zone
        guard let row = map.boxes[.bar], let tray = map.boxes[.tray] else { return old }
        func nearest(_ some: [TopBar.Zone]) -> TopBar.Zone { some.min { away($0, point) < away($1, point) } ?? .left }
        if point.y > tray.minY { return nil }
        // A finger that moves along the bar may slip a little below it.
        let low = nearest(TopBar.Zone.low), near = nearest([low] + TopBar.Zone.feet)
        if point.y < row.maxY + 26 { return point.y > row.maxY + 10 && away(low, point) < 8 ? low : nearest(TopBar.Zone.row) }
        return away(near, point) < (near == old ? 48 : 32) ? near : nil
    }

    /// Fast enough that way, and not mainly sideways.
    private func quick(_ speed: Double, _ pull: Pull) -> Bool { speed > 350 && speed > abs(pull.speed.dx) / 2 }

    /// Whether it was thrown out of the place it was taken from: down from the top, and either way from the bottom of the page.
    private func thrown(_ item: BarItem, _ pull: Pull) -> Bool {
        guard let start, let now = bar.place(of: item)?.zone else { return false }
        if TopBar.Zone.feet.contains(now) { return TopBar.Zone.feet.contains(start.zone) && quick(abs(pull.speed.dy), pull) }
        return quick(pull.speed.dy, pull)
    }

    /// From the finger to its place. Where that is, is known only after the others have made room.
    private func land(_ item: BarItem) {
        (held, landing) = (nil, item)
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            guard landing == item else { return }
            guard let place = map.boxes[.sign(item)] else { landing = nil; return }
            withAnimation(.snappy(duration: 0.3)) {
                (finger, small) = (CGPoint(x: place.midX, y: place.midY), place.height / (44 * Self.big))
            } completion: {
                if landing == item { (landing, small) = (nil, nil) }
            }
        }
    }

    private func away(_ zone: TopBar.Zone, _ point: CGPoint) -> Double {
        guard let box = map.boxes[.zone(zone)] else { return .infinity }
        return hypot(max(box.minX - point.x, point.x - box.maxX, 0), max(box.minY - point.y, point.y - box.maxY, 0))
    }

    private func index(of item: BarItem, in zone: TopBar.Zone, _ x: Double) -> Int {
        bar[zone].filter { $0.item != item && (map.boxes[.sign($0.item)]?.midX ?? 0) < x }.count
    }
}

/// Something in the editor whose place the finger has to know.
private enum Spot: Hashable { case sign(BarItem), zone(TopBar.Zone), bar, tray }

/// Where everything in the editor is. It is only asked when a finger does something: nothing is drawn anew for it.
@MainActor private final class Map { var boxes: [Spot: CGRect] = [:] }

/// Collects the places in one go whenever something moves, and only of what is there to stay: while the tools go to a row
/// of their own or come back from it, they are there twice for a moment.
private struct Lies: PreferenceKey {
    static var defaultValue: [Spot: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Spot: Anchor<CGRect>], nextValue: () -> [Spot: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

private extension View {
    func lies(_ spot: Spot) -> some View { transformAnchorPreference(key: Lies.self, value: .bounds) { $0[spot] = $1 } }
}

/// A finger that drags something: where it came down, where it is now, and how fast it moves.
struct Pull {
    var from: CGPoint
    var at: CGPoint
    var speed = CGVector.zero
    var way: Double { hypot(at.x - from.x, at.y - from.y) }
}

/// Hears one finger, but only where something to drag lies: everything else gets its touches as if this weren't there.
private struct Grip: UIViewRepresentable {
    let map: Map
    let boxes: [Spot: CGRect]
    var finds: @MainActor (CGPoint) -> Bool
    var moves: @MainActor (Pull) -> Void
    var leaves: @MainActor (Pull) -> Void
    /// The system took it away.
    var lost: @MainActor () -> Void

    func makeUIView(context: Context) -> Pad { Pad() }
    func updateUIView(_ pad: Pad, context: Context) {
        map.boxes = boxes
        Spots.signs = Spots.signs.filter { boxes[.sign($0.key)] != nil }
        for (spot, box) in boxes {
            switch spot {
            case .sign(let item): Spots.note(item, box)
            case .zone(let zone): Spots.zones[zone.rawValue] = box
            case .bar: Spots.zones["bar"] = box
            case .tray: Spots.zones["tray"] = box
            }
        }
        pad.grip = self
    }

    final class Pad: UIView {
        var grip: Grip?
        private var from: CGPoint?
        /// Where it was in the last moments.
        private var trail: [(at: CGPoint, time: Double)] = []

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { grip?.finds(point) == true }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            (from, trail) = (touch.location(in: self), [(touch.location(in: self), touch.timestamp)])
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { if let pull = pull(touches, event) { grip?.moves(pull) } }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let pull = pull(touches, event) { grip?.leaves(pull) }
            from = nil
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            from = nil
            grip?.lost()
        }

        private func pull(_ touches: Set<UITouch>, _ event: UIEvent?) -> Pull? {
            guard let from, let touch = touches.first else { return nil }
            let at = touch.location(in: self), now = touch.timestamp
            // Also what the screen noticed while the app was busy with something. Or a quick throw would seem to stand still.
            trail += (event?.coalescedTouches(for: touch) ?? []).map { ($0.location(in: self), $0.timestamp) }
            trail = trail.filter { now - $0.time < 0.08 } + [(at, now)]
            let old = trail[0], time = max(now - old.time, 0.001)
            return Pull(from: from, at: at, speed: CGVector(dx: (at.x - old.at.x) / time, dy: (at.y - old.at.y) / time))
        }
    }
}
