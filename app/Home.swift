import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// How the home screen is laid out right now. It is held here and only copied to the settings of the app:
/// what is read from those directly changes without moving.
@MainActor @Observable
final class Home {
    static let shared = Home()

    /// The menu stands beside the notebooks. In a narrow window it lies over them, and starts closed.
    var open: Bool { didSet { keepLater() } }
    var over = false
    /// A finger pulls it in or out. It is opened or closed as soon as that begins, and the finger says how much of the way
    /// there everything has gone.
    @ObservationIgnored private var rein: Rein?
    /// How wide the menu is, so how far it can be pulled.
    @ObservationIgnored var reach = 280.0
    /// How everything goes to its new place when the menu opens or closes.
    @ObservationIgnored private(set) var glide = Animation.glide
    var width: Double
    /// Everything in the menu is folded away until it is opened, and stays as it was left.
    var pinsOpen: Bool { didSet { keep(pinsOpen, "menu.pinned"); pass(\.pinsOpen) } }
    var foldersOpen: Bool { didSet { if !beside { keep(foldersOpen, "menu.folders") } } }
    var unfolded: Set<UUID> { didSet { keep(unfolded.map(\.uuidString).sorted().joined(separator: " "), "menu.unfolded"); pass(\.unfolded) } }

    /// The header of the page beside the menu.
    let top = Top()
    /// What was done a moment ago and can be taken back.
    var word: Word?
    /// How high the bar is that says it.
    var tall = 48.0

    struct Word: Identifiable {
        let id = UUID()
        let text: String
        /// What was done one by one.
        var more: [String] = []
        var undo: (() -> Void)?
        /// It is still being done, and this ends it.
        var stop: (() -> Void)?
    }

    /// It is that of the files over an open notebook. Whoever goes on to its menu wants the folders, so they are there at once.
    private let beside: Bool

    init(beside: Bool = false) {
        self.beside = beside
        let kept = UserDefaults.standard
        open = kept.object(forKey: "menu") as? Bool ?? true
        width = kept.object(forKey: "menu.width") as? Double ?? 280
        pinsOpen = kept.bool(forKey: "menu.pinned")
        foldersOpen = beside || kept.bool(forKey: "menu.folders")
        unfolded = Set((kept.string(forKey: "menu.unfolded") ?? "").split(separator: " ").compactMap { UUID(uuidString: String($0)) })
    }

    private func keep(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }
    @ObservationIgnored private var keeping: Task<Void, Never>?
    /// Every page that looks at a setting is made anew when any of them is written. Not while the menu moves.
    private func keepLater() {
        keeping?.cancel()
        keeping = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { keep(open, "menu") }
        }
    }
    /// What is folded away is so in every menu.
    private func pass<Value>(_ part: ReferenceWritableKeyPath<Home, Value>) { if self !== Self.shared { Self.shared[keyPath: part] = self[keyPath: part] } }
    /// Takes over what was folded in the other menu meanwhile.
    func fold(as other: Home) { (pinsOpen, unfolded, width) = (other.pinsOpen, other.unfolded, other.width) }
    func keepWidth() { keep(width, "menu.width") }

    func isOpen(_ narrow: Bool) -> Bool { narrow ? over : open }

    func toggle(_ narrow: Bool) {
        release(false, speed: 0)
        glide = .glide
        withAnimation(glide) { turn(narrow) }
    }

    private func turn(_ narrow: Bool) { if narrow { over.toggle() } else { open.toggle() } }

    /// How far a finger has pulled it. Nil while none does.
    var pull: Double? { rein.map { $0.part * reach } }

    /// A finger begins to pull it.
    func grab(_ narrow: Bool) {
        release(false, speed: 0)
        let new = Rein(narrow)
        (rein, glide) = (new, Animation(new))
        withAnimation(glide) { turn(narrow) }
    }

    /// The finger is so far from where it began.
    func pull(to way: Double) { rein?.part = min(max(way / max(reach, 1), 0), 1) }

    /// The finger has left: all the way, as fast as it was, or back.
    func release(_ meant: Bool, speed: Double) {
        guard let rein else { return }
        self.rein = nil
        rein.leave(for: meant ? 1 : 0, speed: speed / max(reach, 1))
        if !meant {
            // It is closed or opened again at once, with an animation of its own. Without one, SwiftUI would keep the old
            // animation, and everything would lie as far on the wrong side of its place.
            glide = Animation(Return(rein: rein))
            withAnimation(glide) { turn(rein.narrow) }
        }
        Task {
            try? await Task.sleep(for: .seconds(0.1))
            // What moves from now on has nothing to do with this finger.
            if self.rein == nil { glide = .glide }
        }
    }

    func say(_ text: LocalizedStringResource, undo: (() -> Void)? = nil) { say(plain: String(localized: text), undo: undo) }
    func say(plain text: String, more: [String] = [], undo: (() -> Void)? = nil) { withAnimation(.glide) { word = Word(text: text, more: more, undo: undo) } }

    /// Something goes on until it is done or stopped. Not one function with the other: Swift would take a closure
    /// behind `say` for the last of two, and what was done would seem to go on for ever.
    func working(_ text: LocalizedStringResource, stop: @escaping () -> Void) { withAnimation(.glide) { word = Word(text: String(localized: text), stop: stop) } }
}

/// How the header of a page is right now. On an iPhone every page has its own.
@MainActor @Observable
final class Top {
    /// The page was moved up, so its header is small.
    var low = false
    /// The search was opened out of its button.
    var seeking = false
}

extension EnvironmentValues {
    /// How much of the left the menu takes, and how much room there is beside it. Both are where a movement
    /// ends, not where it is right now: so everything knows its new place at once, and goes there by itself.
    @Entry var lead = 0.0
    @Entry var room: Double?
    /// The menu beside it, which says how everything goes to its new place.
    @Entry var home: Home?
    /// Nobody sees it: it needn't glide anywhere.
    @Entry var unseen = false
}

/// Moves everything as far as a finger has pulled. SwiftUI asks it in every picture, as it does with any other animation:
/// nothing is made anew at the steps of the finger. When that leaves, all of it goes on by itself.
final class Rein: CustomAnimation, @unchecked Sendable {
    let narrow: Bool
    /// Which part of the way it has gone.
    var part = 0.0
    private(set) var free = false
    private var goal = 1.0, speed = 0.0, seen = 0.0

    init(_ narrow: Bool) { self.narrow = narrow }

    /// Not so fast that it flies past its goal.
    func leave(for goal: Double, speed: Double) {
        let way = Self.pace * (goal - part)
        (self.goal, self.speed, free) = (goal, goal > part ? min(max(speed, 0), way) : max(min(speed, 0), way), true)
    }

    static let pace = 17.0

    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard free else {
            seen = time
            return value.scaled(by: part)
        }
        let since = max(0, time - seen)
        if since > Self.rest { return nil }
        // On the way back `Return` takes away what this one adds: together they go from the finger to where all began.
        return value.scaled(by: goal == 1 ? way(since) : way(since) + Self.back(since))
    }

    /// How much of the way is gone so long after the finger has left.
    nonisolated func way(_ since: Double) -> Double {
        let far = part - goal
        return goal + (far + (speed + Self.pace * far) * since) * exp(-Self.pace * since)
    }

    /// When everything is where it belongs.
    static let rest = 0.7
    /// How much of the way back has been gone.
    static func back(_ time: Double) -> Double { 1 - (1 + pace * time) * exp(-pace * time) }

    static func == (one: Rein, other: Rein) -> Bool { one === other }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Takes back what a finger has pulled and not meant. It takes over from the animation that the finger led, as that one knows
/// how far everything has come. Where SwiftUI doesn't let it, both are added: then their clocks differ by a picture or two.
struct Return: CustomAnimation {
    let rein: Rein
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard let (whole, start) = context.state[Pulled<V>.self] else { return time > Rein.rest ? nil : value.scaled(by: Rein.back(time)) }
        return time - start > Rein.rest ? nil : whole.scaled(by: rein.way(max(0, time - start)))
    }

    nonisolated func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        guard let led = previous.base as? Rein, led === rein else { return false }
        context.state[Pulled<V>.self] = (value, time)
        return true
    }

    /// The whole way that the finger had begun, and when it left.
    private struct Pulled<V: VectorArithmetic>: AnimationStateKey { static var defaultValue: (V, TimeInterval)? { nil } }
}

/// Makes room for the menu.
struct Beside: ViewModifier {
    @Environment(\.lead) private var lead
    func body(content: Content) -> some View { content.padding(.leading, lead) }
}

/// The same for a line of words, which only moves: nothing around it is laid out again.
struct Along: ViewModifier {
    @Environment(\.lead) private var lead
    func body(content: Content) -> some View { content.offset(x: lead) }
}

/// The menu and what is beside it. Only this is made anew when the menu opens or is pulled wider. What is
/// beside it lies under it over the whole width: only what is in it moves, never the scrolling itself.
struct Split<Side: View, Main: View>: View {
    let home: Home
    let narrow: Bool
    /// So wide that every name in the menu can be read.
    let least: Double
    let side: Side
    let main: Main
    /// In Hebrew and Arabic the menu is on the right. A finger moves as it moves, whatever the language.
    @Environment(\.layoutDirection) private var way
    private var sign: Double { way == .rightToLeft ? -1 : 1 }
    /// How wide the menu was when the pull began.
    @State private var before: Double?
    @State private var near = false

    var body: some View {
        GeometryReader { box in
            let open = home.isOpen(narrow), whole = Double(box.size.width), wide = min(max(home.width, least), whole * 0.7), lead = open && !narrow ? wide : 0
            ZStack(alignment: .topLeading) {
                main
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.lead, lead)
                    .environment(\.room, whole - lead)
                    .environment(\.home, home)
                if narrow {
                    Color.black.opacity(open ? 0.35 : 0).ignoresSafeArea().onTapGesture { home.toggle(true) }.modifier(Outward(home: home, narrow: true)).allowsHitTesting(open)
                }
                side
                    .frame(width: wide)
.background { if CommandLine.arguments.contains("beside") { Behind(name: "menu itself") } }
                    .frame(maxHeight: .infinity)
                    .background(Color.menu, ignoresSafeAreaEdges: [.vertical, .leading])
                    .contentShape(Rectangle())
                    // Under its edge, which has a pull of its own.
                    .modifier(Outward(home: home, narrow: narrow))
                    .overlay(alignment: .trailing) { edge }
                    // The keyboard lies over it and pushes nothing up.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    // Closed, a little further away, for the handle at its edge.
                    .offset(x: open ? 0 : -wide - 40)
                    // One thing with others in it. Or, once it was closed, its first button is as large as all of it to VoiceOver.
                    .accessibilityElement(children: .contain)
                    // It is read before what is beside it.
                    .accessibilitySortPriority(1)
                    .accessibilityHidden(!open)
            }
            .onChange(of: wide, initial: true) { home.reach = wide }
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
                    let start = before ?? max(home.width, least)
                    if before == nil { before = start }
                    withAnimation(.interactiveSpring(response: 0.18, dampingFraction: 0.95)) {
                        home.width = min(max(start + sign * Double(drag.translation.width), least), max(least, 460))
                    }
                }
                .onEnded { drag in
                    let start = before ?? home.width
                    before = nil
                    // Far beyond the smallest width: it is meant to go.
                    if start + sign * Double(drag.translation.width) < least - 110 {
                        home.toggle(narrow)
                        home.width = start
                    }
                    home.keepWidth()
                })
            .offset(x: 14)
            .accessibilityLabel("Width of the menu")
    }
}

/// A round button of the header.
struct Round: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Color.sign).frame(width: 44, height: 44).contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(duration: 0.35, bounce: 0.5), value: configuration.isPressed)
            .modifier(Near(lift: 1.12))
    }
}

/// A button in a bar at the bottom. It takes the whole height of the bar, so that a finger meets it and not only
/// the tip of a Pencil.
struct Reach: ButtonStyle {
    let high: Double
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? Color.red : Color.vivid)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 11).frame(minWidth: 48, minHeight: high)
            .opacity(!enabled ? 0.35 : configuration.isPressed ? 0.5 : 1)
            .contentShape(Rectangle())
    }
}

/// The glass of a bar at the bottom. It keeps still under a finger, and what misses its buttons ends in it: it
/// doesn't reach the files below.
struct Below: ViewModifier {
    /// It has several lines.
    var tall = false
    func body(content: Content) -> some View {
        // So large a corner makes a capsule.
        let shape = RoundedRectangle(cornerRadius: tall ? 24 : 400, style: tall ? .continuous : .circular)
        content
            .background { Color.clear.contentShape(shape).onTapGesture {} }
            .modifier(Glass(shape: shape))
            .padding(.horizontal, 16).padding(.bottom, 20)
    }
}

/// Opens and closes the menu.
struct Lever: View {
    let home: Home
    let narrow: Bool
    /// It stands in the header, while the menu has one of its own.
    var beside = false

    var body: some View {
        Button(home.isOpen(narrow) ? "Close the menu" : "Open the menu", systemImage: "sidebar.left") { home.toggle(narrow) }
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Round())
            // While the menu is closed, what jumps in it can't be seen.
            .modifier(Hopping(clues: [.settings, .customize], hidden: home.isOpen(narrow)))
            // The one in the header goes a little later than the menu comes. Until then it is only in the way of VoiceOver.
            .accessibilityHidden(beside && home.isOpen(narrow))
    }
}

/// The name of the page, the search and the plus. When the page is moved up, the name goes up between the
/// buttons, and the search becomes a button too. It is a view of its own, so that nothing else is made anew then.
struct HeaderBar<Field: View, More: View>: View {
    let home: Home
    let top: Top
    let narrow: Bool
    /// On an iPhone there is no menu, and in a folder a way back in its place.
    var phone = false
    var back: (() -> Void)?
    let title: String
    let symbol: String
    /// Something stands in the search.
    let asked: Bool
    let typing: FocusState<Bool>.Binding
    let field: Field
    let more: More
    /// How wide the row is, and the buttons behind the search. Only asked where it is narrow.
    @State private var whole = 350.0
    @State private var last = 100.0
    /// How much the buttons of a small window take before the row.
    @State private var aside = 0.0
    /// How much the system takes above it. On an iPhone that is far more than on an iPad.
    @State private var above = 0.0

    var body: some View {
        let low = top.low, seeking = top.seeking || typing.wrappedValue || asked, short = low && !seeking, leading = phone ? back != nil : !home.isOpen(narrow) || narrow
        // What is left for the name between the buttons, where it is smaller.
        let first = leading ? 58.0 : 6, free = max(60, whole - first - 44 - 12 - last - 12) / 0.6
        ZStack(alignment: .topLeading) {
            HStack(spacing: 12) {
                if let back {
                    Button("Back", systemImage: "chevron.backward", action: back)
                        .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Round())
                        .modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round)
                } else if leading {
                    Lever(home: home, narrow: narrow, beside: true).background { Behind(name: "header") }.modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                search(short)
                    .frame(maxWidth: short ? 44 : .infinity)
                    .modifier(Glass(shape: Capsule(), lively: true))
                    // All of it moves, as a file does. While it is typed in, it stays still.
                    .modifier(short ? Near.round : Near(lift: typing.wrappedValue ? 1 : 1.025, most: 5))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                HStack(spacing: 12) { more }
                    .onGeometryChange(for: Double.self) { $0.size.width } action: { if narrow { last = $0 } }
            }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { if narrow { whole = $0 } }
            .onGeometryChange(for: Double.self) { box in
                let all = box.bounds(of: .named("header")) ?? box.frame(in: .local)
                return Tongue.backwards ? all.maxX - box.size.width : -all.minX
            } action: { now in
                print("Z W   the row stands at \(now), before at \(aside)")
                if !flagged("still"), abs(now - aside) > 0.5 { aside = now }
            }
            .besideWindowButtons(!phone && !flagged("flat"))
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 24, weight: .medium)).foregroundStyle(Color.sign)
                Text(title).font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(narrow ? 0.5 : 1)
                Spacer(minLength: 0)
            }
            .frame(height: 44)
            .frame(maxWidth: narrow && low ? CGFloat(free) : .infinity, alignment: .leading)
            .scaleEffect(low ? 0.6 : 1, anchor: .leading)
            .offset(x: low ? first + aside : 6, y: low ? 0 : 56)
            .opacity(low && seeking ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
        }
        .coordinateSpace(.named("header"))
        .padding(.horizontal, 20).padding(.vertical, 8)
        .onGeometryChange(for: Double.self) { $0.safeAreaInsets.top } action: { above = $0 }
        .modifier(Beside())
        .background(alignment: .top) {
            // What is moved up fades away under it, but only below the name, so that this can be read on any cover.
            let high = above + (low ? 64 : 104)
            LinearGradient(stops: [.init(color: .desk, location: 0), .init(color: .desk.opacity(0.92), location: (above + 36) / high), .init(color: .desk.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: high)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    /// The search, or only its sign when there is no room for more.
    @ViewBuilder private func search(_ short: Bool) -> some View {
        if short {
            Button("Search", systemImage: "magnifyingglass") {
                withAnimation(.glide) { top.seeking = true }
                // The field has to be there before it can be typed in.
                Task { typing.wrappedValue = true }
            }
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Round())
            .transition(.opacity)
        } else {
            field
                .focused(typing)
                .onChange(of: typing.wrappedValue) { if !typing.wrappedValue { withAnimation(.glide) { top.seeking = false } } }
                .transition(.opacity)
        }
    }
}

/// Lies behind a line that is being typed in. A tap anywhere else ends that, and the keyboard goes. What was tapped does
/// what it always does: a file opens at once.
struct TapAway: UIViewRepresentable {
    let on: Bool
    let away: () -> Void

    func makeUIView(context: Context) -> Spot { Spot() }
    func updateUIView(_ spot: Spot, context: Context) { (spot.away, spot.tap.isEnabled) = (away, on) }
    static func dismantleUIView(_ spot: Spot, coordinator: ()) { spot.tap.view?.removeGestureRecognizer(spot.tap) }

    final class Spot: UIView, UIGestureRecognizerDelegate {
        var away: () -> Void = {}
        let tap = UITapGestureRecognizer()

        init() {
            super.init(frame: .zero)
            tap.addTarget(self, action: #selector(tapped))
            (tap.cancelsTouchesInView, tap.delaysTouchesEnded, tap.delegate) = (false, false, self)
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard tap.view !== window else { return }
            tap.view?.removeGestureRecognizer(tap)
            window?.addGestureRecognizer(tap)
        }

        /// A moment later: some of what can be tapped is only there while somebody types, and has to hear the tap first.
        @objc private func tapped() {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(50))
                self?.away()
            }
        }

        func gestureRecognizer(_ one: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let window, !bounds.insetBy(dx: -6, dy: -6).contains(touch.location(in: self)) else { return false }
            // What iOS lays over the app, such as the menu with Paste, belongs to the typing.
            var page: UIView = self
            while let next = page.superview, next !== window { page = next }
            return touch.view?.isDescendant(of: page) == true
        }

        func gestureRecognizer(_ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// Without the bar of iOS at the top, iOS also takes away the swipe from the edge that goes back. This keeps it.
struct SwipesBack: UIViewControllerRepresentable {
    /// The page has that bar. Then it only has to wait for windows that are closing.
    var bar = false

    func makeUIViewController(context: Context) -> UIViewController { Finder(bar: bar) }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    private final class Finder: UIViewController {
        private let bar: Bool

        init(bar: Bool) {
            self.bar = bar
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            guard let stack = navigationController else { return }
            Calm.put(on: stack)
            if bar { return }
            Gate.shared.stack = stack
            stack.interactivePopGestureRecognizer?.delegate = Gate.shared
        }
    }

    /// No page is swiped away while a window above it is still closing: the app would hear no finger any more until it was
    /// left (https://developer.apple.com/forums/thread/703791). The swipes back wait for this one, and it fails with the
    /// first touch unless there is such a window.
    private final class Calm: UIGestureRecognizer {
        private weak var stack: UINavigationController?

        static func put(on stack: UINavigationController) {
            guard stack.view.gestureRecognizers?.contains(where: { $0 is Calm }) != true else { return }
            let calm = Calm(target: nil, action: nil)
            (calm.stack, calm.cancelsTouchesInView, calm.delaysTouchesEnded) = (stack, false, false)
            stack.view.addGestureRecognizer(calm)
            stack.interactivePopGestureRecognizer?.require(toFail: calm)
            if #available(iOS 26, *) { stack.interactiveContentPopGestureRecognizer?.require(toFail: calm) }
        }

        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if state == .possible { state = stack?.presentedViewController == nil ? .failed : .began }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .ended }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }
    }

    private final class Gate: NSObject, UIGestureRecognizerDelegate {
        static let shared = Gate()
        weak var stack: UINavigationController?
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let stack else { return false }
            // Not on the first page, and not while another page is still coming.
            return stack.viewControllers.count > 1 && stack.transitionCoordinator == nil
        }
    }
}

extension HoverPhase {
    var isNear: Bool { if case .active = self { true } else { false } }
}

/// Comes closer while the Pencil or a pointer is above it, and leans to where that is, like the icons of the iPad.
struct Near: ViewModifier {
    var lift = 1.05
    /// How far it leans at its edge. Without a number that goes by its size.
    var most: Double?
    /// For the round buttons of glass: the glass comes along, not only the sign on it.
    static let round = Near(lift: 1.14, most: 5)
    @State private var spot: UnitPoint?
    @State private var extent = Extent()

    /// Only asked when something is above it. Kept as a state, everything that grows or shrinks would be made anew
    /// at every step.
    private final class Extent { var size = CGSize.zero }

    func body(content: Content) -> some View {
        let size = extent.size, lean = lift > 1 ? most ?? min(5, max(size.width, size.height) * 0.05) : 0
        content
            .scaleEffect(spot == nil ? 1 : lift)
            .offset(x: spot.map { ($0.x - 0.5) * 2 * lean } ?? 0, y: spot.map { ($0.y - 0.5) * 2 * lean } ?? 0)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: spot)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { extent.size = $0 }
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard lift > 1 else { return }
                let size = extent.size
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

    static func slim() { kept.removeAllObjects() }
    static func ready(_ notebook: Notebook) -> UIImage? { kept.object(forKey: key(notebook)) }

    static func draw(_ notebook: Notebook) async -> UIImage? {
        if let ready = ready(notebook) { return ready }
        let page = notebook.front
        // Three dots for a point are enough for the size of a cover.
        guard let new = await Studio.picture(notebook, page, scale: 0.42) else { return nil }
        let shown = await new.byPreparingForDisplay() ?? new
        kept.setObject(shown, forKey: key(notebook))
        return shown
    }
}

/// As it was.
struct OldHeaderBar<Field: View, More: View>: View {
    let home: Home
    let top: Top
    let narrow: Bool
    /// On an iPhone there is no menu, and in a folder a way back in its place.
    var phone = false
    var back: (() -> Void)?
    let title: String
    let symbol: String
    /// Something stands in the search.
    let asked: Bool
    let typing: FocusState<Bool>.Binding
    let field: Field
    let more: More
    /// How wide all of it is, and the buttons behind the search. Only asked on an iPhone.
    @State private var whole = 350.0
    @State private var last = 100.0
    /// How much the system takes above it. On an iPhone that is far more than on an iPad.
    @State private var above = 0.0

    var body: some View {
        let low = top.low, seeking = top.seeking || typing.wrappedValue || asked, short = low && !seeking, leading = phone ? back != nil : !home.isOpen(narrow) || narrow
        // What is left for the name between the buttons, where it is smaller.
        let free = max(60, whole - (leading ? 58 : 6) - 44 - 12 - last - 12) / 0.6
        ZStack(alignment: .topLeading) {
            HStack(spacing: 12) {
                if let back {
                    Button("Back", systemImage: "chevron.backward", action: back)
                        .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Round())
                        .modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round)
                } else if leading {
                    Lever(home: home, narrow: narrow, beside: true).modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round).besideWindowButtons()
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                search(short)
                    .frame(maxWidth: short ? 44 : .infinity)
                    .modifier(Glass(shape: Capsule(), lively: true))
                    // All of it moves, as a file does. While it is typed in, it stays still.
                    .modifier(short ? Near.round : Near(lift: typing.wrappedValue ? 1 : 1.025, most: 5))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                HStack(spacing: 12) { more }
                    .onGeometryChange(for: Double.self) { $0.size.width } action: { if phone { last = $0 } }
            }
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 24, weight: .medium)).foregroundStyle(Color.sign)
                Text(title).font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(phone ? 0.5 : 1)
                Spacer(minLength: 0)
            }
            .frame(height: 44)
            .frame(maxWidth: phone && low ? CGFloat(free) : .infinity, alignment: .leading)
            .scaleEffect(low ? 0.6 : 1, anchor: .leading)
            .offset(x: low && leading ? 58 : 6, y: low ? 0 : 56)
            .opacity(low && seeking ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { if phone { whole = $0 } }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .onGeometryChange(for: Double.self) { $0.safeAreaInsets.top } action: { above = $0 }
        .modifier(Beside())
        .background(alignment: .top) {
            // What is moved up fades away under it, but only below the name, so that this can be read on any cover.
            let high = above + (low ? 64 : 104)
            LinearGradient(stops: [.init(color: .desk, location: 0), .init(color: .desk.opacity(0.92), location: (above + 36) / high), .init(color: .desk.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: high)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    /// The search, or only its sign when there is no room for more.
    @ViewBuilder private func search(_ short: Bool) -> some View {
        if short {
            Button("Search", systemImage: "magnifyingglass") {
                withAnimation(.glide) { top.seeking = true }
                // The field has to be there before it can be typed in.
                Task { typing.wrappedValue = true }
            }
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Round())
            .transition(.opacity)
        } else {
            field
                .focused(typing)
                .onChange(of: typing.wrappedValue) { if !typing.wrappedValue { withAnimation(.glide) { top.seeking = false } } }
                .transition(.opacity)
        }
    }
}
