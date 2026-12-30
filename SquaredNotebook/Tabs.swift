import SwiftUI

/// The notebooks that are open in a window, in the order they were opened. They stay until they are closed, also when the
/// app is. Of several windows, the one in which something was opened last is remembered.
@MainActor @Observable
final class Tabs {
    /// Whether there are tabs at all, whether they are below the buttons and not above them, and how large they are.
    static let key = "tabs", lowKey = "tabs.low", sizeKey = "tabs.size"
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
        guard Self.first == nil else { return }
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
    /// In the bar the row needs no ground of its own.
    let solid: Bool
    /// Opens another one.
    let go: (UUID) -> Void
    @Environment(Store.self) private var store
    @State private var place: ScrollPosition
    /// Where the row was left. It says that it is at its beginning before it has gone there.
    @State private var left: Double?
    private static let most = 230.0, least = 150.0, gap = 4.0, edge = 4.0

    init(id: UUID, tabs: Tabs, desk: Desk, size: Double, solid: Bool, go: @escaping (UUID) -> Void) {
        (self.id, self.tabs, self.desk, self.size, self.solid, self.go) = (id, tabs, desk, size, solid, go)
        _place = State(initialValue: ScrollPosition(x: tabs.offset))
        _left = State(initialValue: tabs.offset)
    }

    var body: some View {
        let open = tabs.open.compactMap { store[$0] }
        GeometryReader { proxy in
            let room = proxy.size.width, count = Double(max(open.count, 1))
            let wide = min(max((room - 2 * Self.edge + Self.gap) / count - Self.gap, Self.least * size), Self.most * size)
            let whole = count * (wide + Self.gap) - Self.gap + 2 * Self.edge
            ScrollView(.horizontal) {
                LazyHStack(spacing: Self.gap) { ForEach(open) { tab($0, wide, more: open.count > 1) } }
                    .padding(.horizontal, Self.edge).frame(height: proxy.size.height)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .scrollPosition($place)
            .onScrollGeometryChange(for: Double.self) { $0.contentOffset.x } action: { _, x in if left == nil { tabs.offset = x } }
            .frame(width: min(whole, room))
            .scrollClipDisabled()
            .modifier(Ground(solid: solid))
            .task(id: [id.uuidString, "\(open.count)", "\(Int(room))"]) { await show(open.firstIndex { $0.id == id } ?? 0, wide, room, whole) }
        }
        // One may be deleted on another device.
        .onChange(of: open.map(\.id)) { withAnimation(.snappy) { tabs.look(store) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabs")
    }

    /// Brings the open one into sight, if it isn't.
    private func show(_ index: Int, _ wide: Double, _ room: Double, _ whole: Double) async {
        guard room > 0 else { return }
        let start = Double(index) * (wide + Self.gap), end = start + wide + 2 * Self.edge, from = left ?? tabs.offset
        // A row that is still being laid out goes nowhere.
        try? await Task.sleep(for: .seconds(0.05))
        guard !Task.isCancelled else { return }
        left = nil
        let to = min(max(min(from, start), end - room, 0), max(whole - room, 0))
        tabs.offset = to
        if to != from { withAnimation(.snappy(duration: 0.3)) { place.scrollTo(x: to) } }
    }

    private func tab(_ book: Notebook, _ wide: Double, more: Bool) -> some View {
        let on = book.id == id
        return HStack(spacing: 0) {
            Button {
                // A hand that rests here while the pen writes opens nothing.
                if !on, !desk.writing { go(book.id) }
            } label: {
                Text(book.name).font(.system(size: 14 * size, weight: on ? .semibold : .regular)).lineLimit(1)
                    .foregroundStyle(on ? Color.sign : Color.sign.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.leading, 14 * size)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("tab")
            Button { close(book.id) } label: {
                Image(systemName: "xmark").font(.system(size: 10 * size, weight: .bold))
                    .foregroundStyle(Color.sign.opacity(on ? 0.6 : 0.35))
                    .frame(width: 36 * size).frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close “\(book.name)”")
        }
        .frame(width: wide, height: 32 * size)
        .modifier(Raised(on: on))
        .contentShape(.contextMenuPreview, Capsule())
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

    /// The open one is a drop of glass, the others are only words.
    private struct Raised: ViewModifier {
        let on: Bool
        func body(content: Content) -> some View {
            if on { content.background(Color.lit.opacity(0.13), in: Capsule()).modifier(Glass(shape: Capsule(), lively: true)) } else { content }
        }
    }

    private struct Ground: ViewModifier {
        let solid: Bool
        func body(content: Content) -> some View {
            // In the bar only the sides end the row: cut off above and below, the shadow of the glass would be a box.
            if solid { content.mask { Rectangle().padding(.horizontal, -12).padding(.vertical, -40) } } else { content.clipShape(Capsule()).modifier(Pill()) }
        }
    }
}

/// Whether there are tabs, where they are and how large.
struct TabSettings: View {
    @AppStorage(Tabs.key) private var on = true
    @AppStorage(Tabs.lowKey) private var low = false
    @AppStorage(Tabs.sizeKey) private var size = 1.0

    var body: some View {
        Section {
            Toggle("Tabs", isOn: $on.animation()).accessibilityIdentifier("tabs-on")
            if on {
                Picker("Position", selection: $low) {
                    Text("Above the buttons").tag(false)
                    Text("Below the buttons").tag(true)
                }
                .accessibilityIdentifier("tabs-low")
                Picker("Size", selection: $size) {
                    Text("Small").tag(Tabs.sizes[0])
                    Text("Medium").tag(Tabs.sizes[1])
                    Text("Large").tag(Tabs.sizes[2])
                }
                .accessibilityIdentifier("tabs-size")
            }
        } header: { Text("Open notebooks") } footer: { Text("As soon as more than one notebook is open, each has a tab. Swipe them sideways to see all, and hold one to close the others.") }
    }
}
