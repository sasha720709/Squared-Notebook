import SwiftUI

/// Everything that can stand in the bar above a notebook.
enum BarItem: String, Codable, CaseIterable, Identifiable {
    case home, pages, read, pen, marker, eraser, lasso, page, share, ai, undo, redo, photo, paste, template, bookmark, shape, note, text, all
    var id: String { rawValue }

    var name: String {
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
        case .ai: Job.answers.name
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
        }
    }
}

/// The buttons above a notebook as they were set up: which one is where, and how large it is. Every notebook has the
/// same.
struct TopBar: Codable, Equatable {
    /// Three places are in the bar, with the tools in the middle, and three are below it. What is below goes away
    /// while something is written.
    enum Zone: String, CaseIterable {
        case left, middle, right, below, belowMiddle = "below.middle", belowRight = "below.right"
        static let row: [Zone] = [.left, .middle, .right]
        static let low: [Zone] = [.below, .belowMiddle, .belowRight]
    }
    struct Piece: Codable, Equatable, Identifiable {
        var item: BarItem
        var size = 1.0
        var id: BarItem { item }
    }

    /// Whether there is a bar across the top. Without one the buttons float over the page, and the tools can be taken
    /// to any side.
    static let solidKey = "bar.solid"
    static let key = "bar"
    /// A whiteboard has a bar of its own, without what is only for pages.
    static let boardKey = "bar.board"
    static let notOnBoards: Set<BarItem> = [.pages, .read, .page, .template, .bookmark]
    static let board = TopBar(groups: [
        "left": [.init(item: .home), .init(item: .all)],
        "middle": [.init(item: .pen), .init(item: .marker), .init(item: .eraser), .init(item: .lasso), .init(item: .shape), .init(item: .note), .init(item: .text)],
        "right": [.init(item: .photo), .init(item: .share), .init(item: .ai)],
        "below": [.init(item: .undo), .init(item: .redo)],
    ])
    static let sizes = 0.7...1.6
    static let usual = TopBar(groups: [
        "left": [.init(item: .home), .init(item: .pages), .init(item: .read)],
        "middle": [.init(item: .pen), .init(item: .marker), .init(item: .eraser), .init(item: .lasso)],
        "right": [.init(item: .photo), .init(item: .template), .init(item: .page), .init(item: .share), .init(item: .ai)],
        "below": [.init(item: .undo), .init(item: .redo)],
    ])

    private var groups: [String: [Piece]]
    /// Whether the button for the paper was known when it was set up.
    private var paper: Bool?

    subscript(_ zone: Zone) -> [Piece] {
        get { groups[zone.rawValue] ?? [] }
        set { groups[zone.rawValue] = newValue }
    }

    init(groups: [String: [Piece]]) { (self.groups, paper) = (groups, true) }

    /// The last ones that were read. They are asked for again and again while something moves, and hardly ever change.
    @MainActor private static var known: [Bool: (data: Data, bar: TopBar)] = [:]

    @MainActor static func kept(_ data: Data, board: Bool) -> TopBar {
        if let last = known[board], last.data == data { return last.bar }
        let bar = TopBar(data, board: board)
        known[board] = (data, bar)
        return bar
    }

    init(_ data: Data, board: Bool = false) {
        self = (try? JSONDecoder().decode(TopBar.self, from: data)) ?? (board ? .board : .usual)
        guard paper != true else { return }
        paper = true
        // A bar from before gets it once. Put away again, it stays away.
        if !board, place(of: .template) == nil { move(.template, to: .right, at: place(of: .photo).map { $0.zone == .right ? $0.index + 1 : 0 } ?? 0) }
    }
    var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }

    /// What stands nowhere.
    var unused: [BarItem] { BarItem.allCases.filter { place(of: $0) == nil } }

    func place(of item: BarItem) -> (zone: Zone, index: Int)? {
        for zone in Zone.allCases { if let index = self[zone].firstIndex(where: { $0.item == item }) { return (zone, index) } }
        return nil
    }

    /// Puts a button somewhere else, or away. The way home can't be put away.
    mutating func move(_ item: BarItem, to zone: Zone?, at index: Int = 0) {
        guard zone != nil || item != .home else { return }
        var piece = Piece(item: item)
        if let old = place(of: item) { piece = self[old.zone].remove(at: old.index) }
        if let zone { self[zone].insert(piece, at: min(max(index, 0), self[zone].count)) }
    }

    func size(of item: BarItem) -> Double? { place(of: item).map { self[$0.zone][$0.index].size } }

    mutating func resize(_ item: BarItem?, to size: Double) {
        for zone in Zone.allCases { for index in self[zone].indices where item == nil || self[zone][index].item == item { self[zone][index].size = size } }
    }

    // MARK: Room

    /// How much longer the glass with the tools is, for the grip it is carried by.
    static let grip = 24.0
    /// How far what is below the bar reaches down, from there.
    static let low = 56.0

    /// How long the buttons of a place are in a row, and how wide a glass around them is.
    func long(_ zone: Zone) -> Double { self[zone].reduce(0) { $0 + 40 * $1.size } }
    func wide(_ zone: Zone, _ fit: Double) -> Double { self[zone].isEmpty ? 0 : long(zone) * fit + 8 }

    /// How much smaller than they were set up the buttons have to be for all of these to fit beside each other.
    func fit(_ width: Double, _ zones: [Zone], solid: Bool = false) -> Double {
        let some = zones.filter { !self[$0].isEmpty }, edges = solid ? 60 : 16 + 16 * Double(some.count) + (some.contains(.middle) ? Self.grip - 8 : 0)
        return min(1, max(0.4, (width - edges) / max(some.map(long).reduce(0, +), 1)))
    }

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
    var on = true
    /// What it opens is open.
    var lit = false
    @Environment(\.dock) private var dock

    var body: some View {
        Group {
            if item == .ai { Mark(.answers, size: 24 * size) } else { ToolSign(symbol: symbol ?? item.symbol, color: color, size: 17 * size).opacity(on ? 1 : 0.3) }
        }
        .frame(width: 36 * size, height: 36 * size)
        .modifier(Lit(on: lit))
        .frame(width: (dock.upright ? 44 : 40) * size, height: (dock.upright ? 40 : 44) * size)
        .contentShape(Rectangle())
        .modifier(Near(lift: on ? 1.14 : 1))
    }

    /// Only where the bar is set up: in a notebook the tools have buttons of their own.
    private var color: String? {
        switch item {
        case .pen: UserDefaults.standard.string(forKey: "color") ?? Ink.all[0]
        case .marker: UserDefaults.standard.string(forKey: "light") ?? Ink.lights[0]
        default: nil
        }
    }
}

extension View {
    /// The ground of the bar, up to the edge of the screen.
    func barGround() -> some View {
        // Faint things would blend with what is behind the material.
        environment(\.backgroundMaterial, nil).background(Color.veil, ignoresSafeAreaEdges: .top)
            .background(.regularMaterial, ignoresSafeAreaEdges: .top)
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.13)).frame(height: 0.5).allowsHitTesting(false) }
    }

    /// Beside the buttons of a window that doesn't fill the screen.
    @ViewBuilder func besideWindowButtons() -> some View {
        if #available(iOS 26, *) { containerCornerOffset(.leading, sizeToFit: true) } else { self }
    }
}

// MARK: Setting it up

/// The top of an empty page, just as it will be: its buttons are dragged to where they should be.
struct BarEditor: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TopBar.solidKey) private var solid = true
    @AppStorage(TopBar.key) private var pages = Data()
    @AppStorage(TopBar.boardKey) private var boards = Data()
    /// The bar of the whiteboards, and not that of the notebooks.
    @State private var board: Bool
    @State private var bar = TopBar.usual
    /// The button under the finger, and the one that was tapped.
    @State private var held: BarItem?
    @State private var picked: BarItem?
    @State private var finger = CGPoint.zero
    @State private var places: [BarItem: CGRect] = [:]
    @State private var zones: [String: CGRect] = [:]
    private static let space = "editor"

    init(board: Bool = false) { _board = State(initialValue: board) }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                top(bar.fit(proxy.size.width, TopBar.Zone.row, solid: solid))
                BarLayout { ForEach(TopBar.Zone.low, id: \.self) { zone($0, bar.fit(proxy.size.width, TopBar.Zone.low), glass: true) } }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { zones["low"] = $0 }
                    .padding(12)
                Spacer(minLength: 0)
                Group {
                    Picker("Bar", selection: $solid.animation(.snappy(duration: 0.3))) {
                        Text("With a bar").tag(true)
                        Text("Without a bar").tag(false)
                    }
                    .accessibilityIdentifier("bar-solid")
                    Picker("For", selection: $board) {
                        Text("Notebooks").tag(false)
                        Text("Whiteboards").tag(true)
                    }
                }
                .pickerStyle(.segmented).frame(maxWidth: 320).padding(.bottom, 14)
                Text("Drag the buttons to where you want them, at the top or below it. What is below goes away while you write." + (solid ? "" : " In a notebook, drag the tools to any side of the page."))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460).padding(.horizontal, 24)
                Spacer(minLength: 0)
                sizes.padding(.bottom, 16)
                tray
            }
            .contentShape(Rectangle())
            .coordinateSpace(.named(Self.space))
            .gesture(drag)
            .overlay(alignment: .topLeading) {
                if let held {
                    BarSign(item: held, size: 1.25)
                        .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                        .position(finger)
                        .allowsHitTesting(false)
                }
            }
        }
        .background(Color.desk.ignoresSafeArea())
        .onChange(of: board, initial: true) {
            picked = nil
            bar = board ? TopBar(boards, board: true) : TopBar(pages)
        }
        .onChange(of: bar) { if board { boards = bar.data } else { pages = bar.data } }
        .sensoryFeedback(.selection, trigger: held)
    }

    /// In a bar, or each place in a glass of its own.
    @ViewBuilder private func top(_ fit: Double) -> some View {
        let row = BarLayout { ForEach(TopBar.Zone.row, id: \.self) { zone($0, fit, glass: !solid) } }
            .padding(.horizontal, 12)
            .besideWindowButtons()
            .frame(height: bar.tall(fit) + (solid ? 6 : 8))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { zones["bar"] = $0 }
        if solid { row.barGround() } else { row }
    }

    @ViewBuilder private func zone(_ zone: TopBar.Zone, _ fit: Double, glass: Bool) -> some View {
        let empty = bar[zone].isEmpty, low = TopBar.Zone.low.contains(zone)
        let row = HStack(spacing: 0) {
            ForEach(bar[zone]) { piece in sign(piece.item, piece.size * fit) }
            // An empty place can still be hit.
            if empty { Capsule().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [4])).frame(width: 64, height: 36).padding(.horizontal, 2) }
        }
        .padding(.horizontal, glass ? 4 : 0)
        .frame(height: bar.tall(fit, low ? TopBar.Zone.low : TopBar.Zone.row))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { zones[zone.rawValue] = $0 }
        if glass, !empty { row.modifier(Glass(shape: Capsule(), steady: true)) } else { row }
    }

    private func sign(_ item: BarItem, _ size: Double) -> some View {
        BarSign(item: item, size: size)
            .background { if picked == item { RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 2) } }
            .opacity(held == item ? 0.2 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { places[item] = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name)
            .accessibilityIdentifier("bar-" + item.rawValue)
            .accessibilityAddTraits(.isButton)
    }

    /// For the button that was tapped, or for all of them.
    private var sizes: some View {
        let size = Binding { picked.flatMap { bar.size(of: $0) } ?? bar[.middle].first?.size ?? bar[.left].first?.size ?? 1 } set: { bar.resize(picked, to: $0) }
        return VStack(spacing: 6) {
            Text(picked.map { "Size of “\($0.name)”" } ?? "Size of all buttons").font(.footnote.weight(.semibold))
            HStack(spacing: 14) {
                Image(systemName: "textformat.size.smaller")
                Slider(value: size, in: TopBar.sizes, step: 0.05) { Text("Size") }.frame(maxWidth: 320).accessibilityIdentifier("bar-size")
                Image(systemName: "textformat.size.larger")
            }
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24)
    }

    private var tray: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Not in use").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Reset") {
                    picked = nil
                    withAnimation(.snappy) { bar = board ? .board : .usual }
                }
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 8) {
                ForEach(bar.unused.filter { board ? !TopBar.notOnBoards.contains($0) : $0 != .all }) { item in
                    VStack(spacing: 0) {
                        sign(item, 1.1)
                        Text(item.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        }
        .padding(20)
        .background(Color.card, ignoresSafeAreaEdges: .bottom)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { zones["tray"] = $0 }
    }

    /// One for the whole screen: a button that changes its place would lose a gesture of its own.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { drag in
                finger = drag.location
                if held == nil {
                    guard hypot(drag.translation.width, drag.translation.height) > 6 else { return }
                    held = item(at: drag.startLocation)
                }
                if let held { bring(held, to: drag.location) }
            }
            .onEnded { drag in
                if held == nil, hypot(drag.translation.width, drag.translation.height) <= 6 {
                    let hit = item(at: drag.location)
                    withAnimation(.snappy(duration: 0.2)) { picked = hit == picked || hit.map { bar.size(of: $0) == nil } == true ? nil : hit }
                }
                withAnimation(.snappy(duration: 0.2)) { held = nil }
                if let one = picked, bar.size(of: one) == nil { picked = nil }
            }
    }

    private func item(at point: CGPoint) -> BarItem? { places.first { $0.value.insetBy(dx: -2, dy: -2).contains(point) }?.key }

    /// The button goes there at once, and the others make room.
    private func bring(_ item: BarItem, to point: CGPoint) {
        var new = bar
        if let tray = zones["tray"], point.y > tray.minY {
            new.move(item, to: nil)
        } else if let row = zones["bar"], let low = zones["low"], point.y < low.maxY + 50 {
            // At the top, or below it.
            let some = point.y < (row.maxY + low.minY) / 2 + 4 ? TopBar.Zone.row : TopBar.Zone.low
            let near = some.min { away($0, point.x) < away($1, point.x) } ?? .left
            new.move(item, to: near, at: index(of: item, in: near, point.x))
        }
        guard new != bar else { return }
        withAnimation(.snappy(duration: 0.25)) { bar = new }
    }

    private func away(_ zone: TopBar.Zone, _ x: Double) -> Double {
        guard let box = zones[zone.rawValue] else { return .infinity }
        return max(box.minX - x, x - box.maxX, 0)
    }

    private func index(of item: BarItem, in zone: TopBar.Zone, _ x: Double) -> Int {
        bar[zone].filter { $0.item != item && (places[$0.item]?.midX ?? 0) < x }.count
    }
}
