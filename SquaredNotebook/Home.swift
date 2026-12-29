import SwiftUI

/// How the home screen is laid out right now. It is held here and only copied to the settings of the app:
/// what is read from those directly changes without moving.
@MainActor @Observable
final class Home {
    static let shared = Home()

    /// The menu stands beside the notebooks. In a narrow window it lies over them, and starts closed.
    var open: Bool { didSet { keep(open, "menu") } }
    var over = false
    var width: Double
    /// Everything in the menu is folded away until it is opened, and stays as it was left.
    var pinsOpen: Bool { didSet { keep(pinsOpen, "menu.pinned") } }
    var foldersOpen: Bool { didSet { keep(foldersOpen, "menu.folders") } }
    var unfolded: Set<UUID> { didSet { keep(unfolded.map(\.uuidString).sorted().joined(separator: " "), "menu.unfolded") } }

    /// The page was moved up, so its header is small.
    var low = false
    /// The search was opened out of its button.
    var seeking = false
    /// What was done a moment ago and can be taken back.
    var word: Word?

    struct Word: Identifiable {
        let id = UUID()
        let text: String
        var undo: (() -> Void)?
    }

    private init() {
        let kept = UserDefaults.standard
        open = kept.object(forKey: "menu") as? Bool ?? true
        width = kept.object(forKey: "menu.width") as? Double ?? 280
        pinsOpen = kept.bool(forKey: "menu.pinned")
        foldersOpen = kept.bool(forKey: "menu.folders")
        unfolded = Set((kept.string(forKey: "menu.unfolded") ?? "").split(separator: " ").compactMap { UUID(uuidString: String($0)) })
    }

    private func keep(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }
    func keepWidth() { keep(width, "menu.width") }

    func isOpen(_ narrow: Bool) -> Bool { narrow ? over : open }

    func toggle(_ narrow: Bool) {
        withAnimation(.glide) { if narrow { over.toggle() } else { open.toggle() } }
    }

    func say(_ text: String, undo: (() -> Void)? = nil) { withAnimation(.glide) { word = Word(text: text, undo: undo) } }
}

extension EnvironmentValues {
    /// The menu is so narrow that only the names have room.
    @Entry var slim = false
}

/// The menu and what is beside it. Only this is made anew while the menu is pulled wider.
struct Split<Side: View, Main: View>: View {
    let home: Home
    let narrow: Bool
    let side: Side
    let main: Main
    /// How wide the menu was when the pull began.
    @State private var before: Double?
    @State private var near = false
    private static var widths: ClosedRange<Double> { 124...460 }

    var body: some View {
        let open = home.isOpen(narrow), wide = home.width
        ZStack(alignment: .leading) {
            main.padding(.leading, open && !narrow ? wide : 0)
            if narrow {
                Color.black.opacity(open ? 0.35 : 0).ignoresSafeArea().onTapGesture { home.toggle(true) }.allowsHitTesting(open)
            }
            side
                .environment(\.slim, wide < 205)
                .frame(width: wide)
                .background(Color.menu, ignoresSafeAreaEdges: [.vertical, .leading])
                .overlay(alignment: .trailing) { edge }
                .offset(x: open ? 0 : -wide - 40)
                .accessibilityHidden(!open)
        }
    }

    /// Pulled, it makes the menu wider or narrower. Far to the left, it closes it.
    private var edge: some View {
        let held = before != nil
        return Capsule().fill(.primary.opacity(held ? 0.6 : near ? 0.45 : 0.2)).frame(width: 5, height: held ? 56 : near ? 48 : 36)
            .animation(.spring(duration: 0.3), value: held).animation(.spring(duration: 0.3), value: near)
            .frame(width: 28, height: 120).contentShape(Rectangle())
            .onContinuousHover { near = $0.isNear }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let start = before ?? home.width
                    if before == nil { before = start }
                    withAnimation(.interactiveSpring(response: 0.18, dampingFraction: 0.95)) {
                        home.width = min(max(start + Double(drag.translation.width), Self.widths.lowerBound), Self.widths.upperBound)
                    }
                }
                .onEnded { drag in
                    let start = before ?? home.width
                    before = nil
                    if start + Double(drag.translation.width) < 80 {
                        home.toggle(narrow)
                        home.width = start
                    }
                    home.keepWidth()
                })
            .offset(x: 14)
            .accessibilityLabel("Width of the menu")
    }
}

extension HoverPhase {
    var isNear: Bool { if case .active = self { true } else { false } }
}

/// Comes closer while the Pencil or a pointer is above it, and leans to where that is, like the icons of the iPad.
struct Near: ViewModifier {
    var lift = 1.05
    @State private var spot: UnitPoint?
    @State private var size = CGSize.zero

    func body(content: Content) -> some View {
        let lean = lift > 1 ? min(5, max(size.width, size.height) * 0.05) : 0
        content
            .scaleEffect(spot == nil ? 1 : lift)
            .offset(x: spot.map { ($0.x - 0.5) * 2 * lean } ?? 0, y: spot.map { ($0.y - 0.5) * 2 * lean } ?? 0)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: spot)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard lift > 1 else { return }
                if case .active(let point) = phase, size.width > 0, size.height > 0 {
                    spot = UnitPoint(x: min(max(point.x / size.width, 0), 1), y: min(max(point.y / size.height, 0), 1))
                } else { spot = nil }
            }
    }
}

/// The covers that were drawn already, so that they are there at once.
@MainActor
enum Covers {
    private static let kept: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()

    private static func key(_ notebook: Notebook) -> NSString { "\(notebook.id) \(notebook.open) \(notebook.changed.timeIntervalSince1970)" as NSString }

    static func ready(_ notebook: Notebook) -> UIImage? { kept.object(forKey: key(notebook)) }

    static func draw(_ notebook: Notebook) async -> UIImage? {
        if let ready = ready(notebook) { return ready }
        let page = notebook.pages[min(notebook.open, notebook.pages.count - 1)]
        // Three dots for a point are enough for the size of a cover.
        guard let new = await Studio.picture(notebook, page, scale: 0.42) else { return nil }
        let shown = await new.byPreparingForDisplay() ?? new
        kept.setObject(shown, forKey: key(notebook))
        return shown
    }
}
