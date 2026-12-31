import SwiftUI

/// Where people who come from another app expect the tools. Only the arrangement is familiar: signs, colours and the look
/// are the app's own, and nothing says which app it could be.
enum Familiar: String, CaseIterable, Identifiable {
    case one = "one_bar", rows = "two_rows", floating
    var id: String { rawValue }

    /// What somebody had arranged before they took one of these. It is never lost.
    static let ownKey = "bar.own", own = "own"
    /// What belongs to an arrangement. A canvas keeps its own bar.
    @MainActor static let keys = [TopBar.key, TopBar.boardKey, TopBar.solidKey, Dock.key, Tabs.key]

    var name: String { String(localized: label) }
    private var label: LocalizedStringResource {
        switch self {
        case .one: "One bar"
        case .rows: "Two rows"
        case .floating: "Floating"
        }
    }

    /// By their names: one that this version doesn't have is left out.
    private static func row(_ names: String) -> [TopBar.Piece] { names.split(separator: " ").compactMap { BarItem(rawValue: String($0)) }.map { TopBar.Piece(item: $0) } }

    var book: TopBar {
        switch self {
        case .one: .usual
        // Above, what one does; below it, what one writes with, and how.
        case .rows: TopBar(groups: [
            "left": Self.row("home pages read"), "middle": Self.row("lasso eraser text note sticker photo laser speech"), "right": Self.row("page share ai"),
            "below": Self.row("undo redo"), "below.middle": Self.row("pen fountain pencil marker tape shape ruler widths colours"), "foot.right": Self.row("number"),
        ])
        // A short row in the middle, and nothing across the top.
        case .floating: TopBar(groups: [
            "left": Self.row("home pages"), "middle": Self.row("pen pencil marker fountain eraser text lasso shape photo speech"), "right": Self.row("undo redo page share ai"),
            "foot.right": Self.row("number"),
        ])
        }
    }

    /// A whiteboard has no pages, but a way to see all of it.
    var board: TopBar {
        guard self != .one else { return .board }
        var bar = book
        for item in TopBar.notOnBoards { bar.move(item, to: nil) }
        bar.move(.all, to: .left, at: bar[.left].count)
        return bar
    }

    /// What is kept for it. Nothing stands for what is so from the start.
    @MainActor var values: [String: Any] {
        guard self != .one else { return [:] }
        return [TopBar.key: book.data, TopBar.boardKey: board.data].merging(self == .floating ? [TopBar.solidKey: false, Tabs.key: false] : [:]) { $1 }
    }

    /// The one that is in use, or nil if somebody has changed something of it.
    @MainActor static func now(_ kept: (String) -> Any? = { UserDefaults.standard.object(forKey: $0) }) -> Familiar? {
        func yes(_ key: String, _ value: Any?) -> Bool { value as? Bool ?? true }
        let book = TopBar(kept(TopBar.key) as? Data ?? Data(), .book), board = TopBar(kept(TopBar.boardKey) as? Data ?? Data(), .board)
        guard kept(Dock.key) as? String ?? Dock.top.rawValue == Dock.top.rawValue else { return nil }
        return allCases.first { one in
            let values = one.values
            return [TopBar.solidKey, Tabs.key].allSatisfy { yes($0, kept($0)) == yes($0, values[$0]) } && book.looks(like: one.book) && board.looks(like: one.board)
        }
    }
}

/// Small pictures of the arrangements, in Appearance. What somebody has arranged stands beside them.
struct FamiliarSettings: View {
    @AppStorage(TopBar.key) private var book = Data()
    @AppStorage(TopBar.boardKey) private var board = Data()
    @AppStorage(TopBar.solidKey) private var solid = true
    @AppStorage(Dock.key) private var dock = Dock.top.rawValue
    @AppStorage(Tabs.key) private var tabs = true

    var body: some View {
        // Looked at first, so that all of this follows when one of them changes.
        let kept: [String: Any] = [TopBar.key: book, TopBar.boardKey: board, TopBar.solidKey: solid, Dock.key: dock, Tabs.key: tabs]
        let now = Familiar.now { kept[$0] }, own = UserDefaults.standard.dictionary(forKey: Familiar.ownKey)
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 14)], spacing: 16) {
                ForEach(Familiar.allCases) { one in
                    card(one.rawValue, one.name, on: now == one, Glimpse(bar: one.book, solid: one != .floating, tabs: one != .floating))
                }
                if now == nil || own != nil {
                    let mine = now == nil ? kept : own ?? [:]
                    card(Familiar.own, String(localized: "Yours"), on: now == nil, Glimpse(bar: TopBar(mine[TopBar.key] as? Data ?? Data()), solid: mine[TopBar.solidKey] as? Bool ?? true, tabs: mine[Tabs.key] as? Bool ?? true,
                                                                                          dock: (mine[Dock.key] as? String).flatMap(Dock.init) ?? .top))
                }
            }
            .padding(.vertical, 8)
        } header: { Text("What are you used to?") }
    }

    private func card(_ id: String, _ name: String, on: Bool, _ picture: Glimpse) -> some View {
        Button {
            guard !on else { return }
            withAnimation(.smooth(duration: 0.3)) { _ = Tailor.change(["layout": id], open: nil) }
        } label: {
            let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
            VStack(spacing: 7) {
                picture.frame(height: 96).clipShape(shape)
                    .overlay { shape.strokeBorder(.primary.opacity(0.13), lineWidth: 0.5) }
                    .padding(4)
                    .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.vivid, lineWidth: on ? 2.5 : 0) }
                Text(name).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Springy())
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("layout-" + id)
    }
}

/// The upper part of a notebook, small, with the first few buttons of each place.
private struct Glimpse: View {
    let bar: TopBar
    let solid: Bool
    let tabs: Bool
    var dock = Dock.top

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width, left = some(.left, 2), right = some(.right, 2), tools = some(.middle, 5), low = some(.below, 2), under = second
            let first = left + (dock == .top ? tools : []) + right, size = min(0.5, (wide - 26) / max(long(first), long(low + under) + 8, 1))
            ZStack(alignment: .top) {
                Color.desk
                UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3).fill(.white)
                    .overlay(alignment: .top) { Squiggle().stroke(Color(Ink.color(Ink.all[1])), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)).frame(height: 14).padding(.horizontal, wide * 0.12).padding(.top, solid ? 20 : 42) }
                    .padding(.horizontal, wide * 0.1).padding(.top, solid ? 34 + (under.isEmpty ? 0 : 22) : 8)
                VStack(spacing: 4) {
                    VStack(spacing: 0) {
                        if solid, tabs {
                            HStack(spacing: 2) {
                                UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3).fill(Color.card)
                                ForEach(0..<2) { _ in UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3).fill(.primary.opacity(0.09)) }
                            }
                            .frame(height: 7).padding(.horizontal, 6).padding(.top, 3).background(.primary.opacity(0.06))
                        }
                        HStack(spacing: 0) {
                            row(left, size, glass: !solid)
                            Spacer(minLength: 0)
                            if dock == .top { row(tools, size, glass: !solid) }
                            Spacer(minLength: 0)
                            row(right, size, glass: !solid)
                        }
                        .padding(.horizontal, 5).frame(height: 22)
                        .background(solid ? Color.card : .clear)
                    }
                    ZStack {
                        row(low, size, glass: true).frame(maxWidth: .infinity, alignment: .leading)
                        row(under, size, glass: true).frame(maxWidth: .infinity, alignment: low.isEmpty || under.isEmpty ? .center : .trailing)
                    }
                    .padding(.horizontal, 5)
                }
                if dock != .top {
                    let way = dock.upright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
                    // Colours stand below each other there, and all of it has to fit between the bar and the edge.
                    let few = Array(tools.prefix(dock.upright ? 3 : 5)), high = few.reduce(0) { $0 + ($1.item.spreads ? $1.item.long : 40) }
                    way { ForEach(few) { BarSign(item: $0.item, size: dock.upright ? min(size, 58 / max(high, 1)) : size) } }
                        .environment(\.dock, dock)
                        .background(Color.card, in: Capsule()).padding(5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: dock == .left ? .leading : dock == .right ? .trailing : .bottom)
                        .padding(.top, dock.upright && solid ? 26 : 0)
                }
            }
        }
        // As in a notebook: left is left in every language.
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func some(_ zone: TopBar.Zone, _ count: Int) -> [TopBar.Piece] { Array(bar[zone].prefix(count)) }
    /// Colours and widths are what one knows this row by.
    private var second: [TopBar.Piece] {
        let all = bar[.belowMiddle]
        return all.filter { !$0.item.spreads }.prefix(2) + all.filter(\.item.spreads)
    }
    private func long(_ all: [TopBar.Piece]) -> Double { all.reduce(0) { $0 + $1.item.long } }

    @ViewBuilder private func row(_ all: [TopBar.Piece], _ size: Double, glass: Bool) -> some View {
        if !all.isEmpty {
            HStack(spacing: 0) { ForEach(all) { BarSign(item: $0.item, size: size) } }
                .padding(.horizontal, glass ? 2 : 0)
                .background { if glass { Capsule().fill(Color.card).shadow(color: .black.opacity(0.18), radius: 2, y: 1) } }
        }
    }
}

// MARK: Colours and widths in sight

/// The colours or the widths of the pen in the hand, or of the last one, one tap away. The colours are the first ones of
/// those that hang from the tool, which also has all others.
struct Spread: View {
    let desk: Desk
    let item: BarItem
    let size: Double

    var body: some View {
        let tool = desk.tool.writes ? desk.tool : desk.writer
        if item == .colours { Colours(desk: desk, tool: tool, size: size) } else { Widths(desk: desk, tool: tool, size: size).id(tool) }
    }

    /// The first ones, and always the one in use.
    static func few(_ all: [String], with now: String) -> [String] {
        let first = Array(all.prefix(BarItem.colours.parts))
        return first.contains(now) ? first : first.dropLast(first.count == BarItem.colours.parts ? 1 : 0) + [now]
    }

    private struct Colours: View {
        let desk: Desk
        let tool: Tool
        let size: Double

        var body: some View {
            let light = tool == .marker, now = desk.ink(of: tool), all = few(light ? desk.lights : desk.inks, with: now)
            Parts(item: .colours, size: size) {
                ForEach(all, id: \.self) { hex in
                    Button { withAnimation(.snappy(duration: 0.2)) { desk.paint(hex, tool) } } label: {
                        Drop(color: Color(Ink.color(hex, dark: desk.dark && !light)), on: hex == now, size: size)
                    }
                    .accessibilityLabel(light ? "Highlighter \((all.firstIndex(of: hex) ?? 0) + 1)" : "Colour \((all.firstIndex(of: hex) ?? 0) + 1)")
                    .accessibilityAddTraits(hex == now ? .isSelected : [])
                }
            }
        }
    }

    private struct Widths: View {
        let desk: Desk
        let tool: Tool
        let size: Double
        @AppStorage private var width: Double

        init(desk: Desk, tool: Tool, size: Double) {
            (self.desk, self.tool, self.size) = (desk, tool, size)
            _width = AppStorage(wrappedValue: Pen.usual(tool), Pen.key(tool))
        }

        var body: some View {
            let all = Pen.steps(tool)
            Parts(item: .widths, size: size) {
                ForEach(all.indices, id: \.self) { index in
                    let on = abs(all[index] - width) < 0.05
                    Button {
                        width = all[index]
                        if desk.tool != tool { desk.pick(tool) }
                        desk.strip.useTool()
                    } label: { Dash(index: index, on: on, size: size) }
                    .accessibilityLabel("Width \(index + 1)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    /// The same where the bar is only shown.
    struct Sample: View {
        let item: BarItem
        let size: Double
        var body: some View {
            Parts(item: item, size: size) {
                if item == .colours { ForEach(Array(Ink.all.enumerated()), id: \.offset) { Drop(color: Color(Ink.color($1)), on: $0 == 0, size: size) } } else { ForEach(0..<3) { Dash(index: $0, on: $0 == 1, size: size) } }
            }
        }
    }

    private struct Parts<Inside: View>: View {
        let item: BarItem
        let size: Double
        @ViewBuilder let inside: Inside
        @Environment(\.dock) private var dock

        var body: some View {
            let way = dock.upright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            way { inside }.buttonStyle(Springy(depth: 0.82, lift: 1))
                .frame(width: (dock.upright ? 44 : item.long) * size, height: (dock.upright ? item.long : 44) * size)
        }
    }

    private struct Drop: View {
        let color: Color
        let on: Bool
        let size: Double
        @Environment(\.dock) private var dock
        var body: some View {
            Circle().fill(color).strokeBorder(.primary.opacity(0.2), lineWidth: 1).frame(width: 20 * size, height: 20 * size)
                .overlay { Circle().strokeBorder(.primary.opacity(on ? 0.7 : 0), lineWidth: 2 * size).frame(width: 28 * size, height: 28 * size) }
                .frame(width: (dock.upright ? 44 : BarItem.part) * size, height: (dock.upright ? BarItem.part : 44) * size)
                .contentShape(Rectangle())
        }
    }

    private struct Dash: View {
        let index: Int
        let on: Bool
        let size: Double
        @Environment(\.dock) private var dock
        var body: some View {
            Capsule().fill(Color.sign.opacity(0.85)).frame(width: 17 * size, height: [1.5, 3, 6][index] * size)
                .frame(width: 30 * size, height: 30 * size)
                .modifier(Lit(on: on))
                .frame(width: (dock.upright ? 44 : BarItem.part) * size, height: (dock.upright ? BarItem.part : 44) * size)
                .contentShape(Rectangle())
        }
    }
}
