import SwiftUI

/// The notebooks that are open in a window, in the order they were opened. They stay until they are closed, also when the
/// app is. Of several windows, the one in which something was opened last is remembered.
@MainActor @Observable
final class Tabs {
    /// Whether there are tabs at all, whether they are below the buttons and not above them, how large they are, and whether
    /// the way home stands beside them.
    static let key = "tabs", lowKey = "tabs.low", sizeKey = "tabs.size", homeKey = "tabs.home"
    static let sizes = [0.85, 1, 1.2]
    private static let openKey = "tabs.open"

    /// Those that are there. This hardly ever changes, and the notebooks do all the time.
    private(set) var open: [UUID] = []
    /// Also those that are in the trash, or still on their way from iCloud.
    @ObservationIgnored private var all: [UUID] = [] { didSet { UserDefaults.standard.set(all.map(\.uuidString), forKey: Self.openKey) } }
    /// How far the row was moved. Every notebook has a row of its own, which begins where the last one was.
    @ObservationIgnored var offset = 0.0

    /// The window that has what was remembered. Another one beside it begins with nothing open.
    @ObservationIgnored private static weak var first: Tabs?

    /// Its window is there. Nothing of this may be done in `init`, which SwiftUI calls again and again.
    func begin() {
        // One whose window was closed can stay in the memory. Then this is the only window there is.
        guard Self.first == nil || Self.first !== self && Front.alone else { return }
        Self.first = self
        all = (UserDefaults.standard.stringArray(forKey: Self.openKey) ?? []).compactMap(UUID.init)
    }

    /// How high the row is. With one notebook there is none.
    func tall(_ size: Double) -> Double { open.count > 1 ? 40 * size : 0 }

    /// A notebook was opened.
    func came(_ id: UUID, _ store: Store) {
        // Without tabs nobody could close them again.
        if UserDefaults.standard.object(forKey: Self.key) as? Bool == false { all = [id] } else if !all.contains(id) { all.append(id) }
        look(store)
        if open.count > 1 { Tally.did("tabs") }
    }

    /// Leaves out what isn't there now.
    func look(_ store: Store) {
        let there = Set(store.notebooks.map(\.id)), new = all.filter(there.contains)
        if new != open { open = new }
    }

    /// Closes one, and says which one is beside it: the next, or else the one before.
    @discardableResult func close(_ id: UUID) -> UUID? {
        let at = open.firstIndex(of: id)
        all.removeAll { $0 == id }
        open.removeAll { $0 == id }
        return at.flatMap { open.isEmpty ? nil : open[min($0, open.count - 1)] }
    }

    func closeOthers(_ id: UUID) {
        all = [id]
        open = [id]
    }
}

/// The open notebooks beside each other. More than there is room for pass under the finger.
struct TabRow: View {
    let id: UUID
    let tabs: Tabs
    let desk: Desk
    let size: Double
    /// It is below the buttons.
    let low: Bool
    /// Opens another one.
    let go: (UUID) -> Void
    @Environment(Store.self) private var store
    @State private var place: ScrollPosition
    /// Where the row was left. It says that it is at its beginning before it has gone there.
    @State private var left: Double?
    private static let most = 230.0, least = 150.0
    /// How round the corners are, and how far a tab is from the edge of the row.
    static let curve = 10.0, top = 5.0
    /// How much of its own bar is below the row, where the buttons have none.
    static let base = 5.0

    init(id: UUID, tabs: Tabs, desk: Desk, size: Double, low: Bool, go: @escaping (UUID) -> Void) {
        (self.id, self.tabs, self.desk, self.size, self.low, self.go) = (id, tabs, desk, size, low, go)
        _place = State(initialValue: ScrollPosition(x: tabs.offset))
        _left = State(initialValue: tabs.offset)
    }

    var body: some View {
        let open = tabs.open.compactMap { store[$0] }
        GeometryReader { proxy in
            let room = proxy.size.width, count = Double(max(open.count, 1))
            // Whole points: between the pieces of the shade there must be no line.
            let wide = min(max((room - 2 * Self.curve) / count, Self.least * size), Self.most * size).rounded(.down)
            let whole = count * wide + 2 * Self.curve, at = open.firstIndex { $0.id == id }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(open.enumerated()), id: \.element.id) { index, book in
                        // A line between two that are closed.
                        tab(book, wide, more: open.count > 1, line: index > 0 && index != at && index - 1 != at)
                    }
                }
                .padding(.horizontal, Self.curve)
                .frame(minWidth: room, alignment: .leading).frame(height: proxy.size.height)
                .background(alignment: .leading) {
                    if let at { Strip(start: Self.curve + Double(at) * wide, wide: wide, whole: max(whole, room), low: low) } else { TabShade().padding(.horizontal, -800) }
                }
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .scrollPosition($place)
            .onScrollGeometryChange(for: Double.self) { $0.contentOffset.x } action: { _, x in if left == nil { tabs.offset = x } }
            .task(id: [id.uuidString, "\(open.count)", "\(Int(room))"]) { await show(at ?? 0, wide, room, whole) }
        }
        // One may be deleted on another device.
        .onChange(of: open.map(\.id)) { withAnimation(.snappy) { tabs.look(store) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabs")
    }

    /// Brings the open one into sight, if it isn't.
    private func show(_ index: Int, _ wide: Double, _ room: Double, _ whole: Double) async {
        guard room > 0 else { return }
        let start = Double(index) * wide, end = start + wide + 2 * Self.curve, from = left ?? tabs.offset
        // A row that is still being laid out goes nowhere.
        try? await Task.sleep(for: .seconds(0.05))
        guard !Task.isCancelled else { return }
        left = nil
        let to = min(max(min(from, start), end - room, 0), max(whole - room, 0))
        tabs.offset = to
        if to != from { withAnimation(.snappy(duration: 0.3)) { place.scrollTo(x: to) } }
    }

    private func tab(_ book: Notebook, _ wide: Double, more: Bool, line: Bool) -> some View {
        let on = book.id == id
        return HStack(spacing: 0) {
            Button {
                // A hand that rests here while the pen writes opens nothing.
                if !on, !desk.writing { go(book.id) }
            } label: {
                Text(book.name).font(.system(size: 14 * size, weight: on ? .semibold : .regular)).lineLimit(1)
                    .foregroundStyle(on ? Color.sign : Color.sign.opacity(0.65))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.leading, 13 * size)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("tab")
            Button { close(book.id) } label: {
                Image(systemName: "xmark").font(.system(size: 10 * size, weight: .bold))
                    .foregroundStyle(Color.sign.opacity(on ? 0.6 : 0.35))
                    .frame(width: 34 * size).frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close “\(book.name)”")
        }
        .padding(low ? .bottom : .top, Self.top)
        .frame(width: wide).frame(maxHeight: .infinity)
        .overlay(alignment: .leading) { if line { Rectangle().fill(Color.sign.opacity(0.18)).frame(width: 1, height: 16 * size).padding(low ? .bottom : .top, Self.top) } }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Self.curve))
        .contextMenu {
            Button("Close", systemImage: "xmark") { close(book.id) }
            if more {
                Button("Close the others", systemImage: "xmark.square") {
                    withAnimation(.snappy) { tabs.closeOthers(book.id) }
                    if !on { go(book.id) }
                }
            }
        }
    }

    private func close(_ book: UUID) {
        guard !desk.writing else { return }
        var next: UUID?
        withAnimation(.snappy) { next = tabs.close(book) }
        if book == id, let next { go(next) }
    }
}

/// What makes the row darker than the bar, so that the open tab stands out from it.
struct TabShade: View {
    @Environment(\.colorScheme) private var scheme
    static func color(_ scheme: ColorScheme) -> Color { .black.opacity(scheme == .dark ? 0.45 : 0.09) }
    var body: some View { Self.color(scheme) }
}

/// The shade over the whole row, without the open tab: there the bar comes through, so that both are one piece, whatever
/// the bar is made of.
private struct Strip: View {
    /// Where the open tab begins, how wide it is, and how far the row reaches.
    let start: Double
    let wide: Double
    let whole: Double
    let low: Bool
    /// The row can be pulled beyond its ends.
    private static let more = 800.0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let curve = TabRow.curve, piece = wide + 2 * curve
        HStack(spacing: 0) {
            TabShade().frame(width: Self.more + start - curve)
            Cut(low: low).fill(TabShade.color(scheme), style: FillStyle(eoFill: true)).frame(width: piece)
            TabShade().frame(width: max(whole - start + curve - piece, 0) + Self.more)
        }
        .padding(.leading, -Self.more)
    }

    /// A rectangle without a tab, which is round at its top and runs out into the bar at its base.
    private struct Cut: Shape {
        let low: Bool
        func path(in box: CGRect) -> Path {
            let curve = TabRow.curve, top = TabRow.top, left = curve, right = box.width - curve, base = box.height
            var tab = Path()
            tab.move(to: CGPoint(x: 0, y: base))
            tab.addArc(tangent1End: CGPoint(x: left, y: base), tangent2End: CGPoint(x: left, y: top), radius: curve)
            tab.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: right, y: top), radius: curve)
            tab.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: base), radius: curve)
            tab.addArc(tangent1End: CGPoint(x: right, y: base), tangent2End: CGPoint(x: box.width, y: base), radius: curve)
            tab.closeSubpath()
            // Below the buttons it hangs from the bar.
            if low { tab = tab.applying(CGAffineTransform(scaleX: 1, y: -1).concatenating(CGAffineTransform(translationX: 0, y: base))) }
            var all = Path(CGRect(origin: .zero, size: box.size))
            all.addPath(tab)
            return all
        }
    }
}

extension TopBar {
    /// Without a button that stands somewhere else just now. How it was set up stays as it is.
    func without(_ item: BarItem) -> TopBar {
        var bar = self
        for zone in Zone.allCases { bar[zone].removeAll { $0.item == item } }
        return bar
    }
}

/// Whether there are tabs, where they are and how large.
struct TabSettings: View {
    @AppStorage(Tabs.key) private var on = true
    @AppStorage(Tabs.lowKey) private var low = false
    @AppStorage(Tabs.sizeKey) private var size = 1.0
    @AppStorage(Tabs.homeKey) private var home = true
    @AppStorage(TopBar.solidKey) private var solid = true

    var body: some View {
        Section {
            Toggle("Tabs", isOn: $on.animation()).accessibilityIdentifier("tabs-on")
            if on {
                // Without a bar for the buttons, the tabs have their own at the top.
                if solid {
                    Picker("Position", selection: $low) {
                        Text("Above the buttons").tag(false)
                        Text("Below the buttons").tag(true)
                    }
                    .accessibilityIdentifier("tabs-low")
                }
                Picker("Size", selection: $size) {
                    Text("Small").tag(Tabs.sizes[0])
                    Text("Medium").tag(Tabs.sizes[1])
                    Text("Large").tag(Tabs.sizes[2])
                }
                .accessibilityIdentifier("tabs-size")
                Toggle("Home button beside the tabs", isOn: $home).accessibilityIdentifier("tabs-home")
            }
        } header: { Text("Open notebooks") } footer: { Text("Hold a tab to close the others.") }
    }
}
