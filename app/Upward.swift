import SwiftUI

/// The way from a folder to the one above. That one is made ready in a quiet moment and waits unseen, so a finger only has
/// to move what is there.
@MainActor @Observable final class Ascent {
    /// How far a finger has pulled the files. The folder above comes in right beside them. Only what moves looks at this.
    var pull = 0.0
    /// From the first moment of a swipe until everything has come to rest.
    private(set) var swiping = false
    /// The finger has left, and the folder above is on its way to the middle.
    private(set) var goes = false
    /// The folder that is open and the one above, once that is ready.
    var held: Set<UUID?> = []
    /// Those whose files are scrolled away under the header.
    @ObservationIgnored var low: Set<UUID?> = []
    @ObservationIgnored private var turn = 0

    /// What makes the folder above the open one. That is much work, so it waits until nothing moves any more.
    @ObservationIgnored private var last: (() -> Void)?

    /// Everything is where it belongs, at once.
    func rest() {
        turn += 1
        guard swiping else { return }
        let last = last
        self.last = nil
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) {
            (pull, swiping, goes) = (0, false, false)
            last?()
        }
    }

    /// A finger begins to pull a folder away from the one above.
    func begin(from folder: UUID?, to above: UUID?) {
        rest()
        // Quicker than it could be made ready.
        if !held.isSuperset(of: [folder, above]) { held = [folder, above] }
        swiping = true
    }

    /// Back to where it was.
    func stay() {
        turn += 1
        let now = turn
        withAnimation(.glide) { pull = 0 } completion: { if now == self.turn { self.rest() } }
    }

    /// All the way.
    func go(_ way: Double, speed: Double, _ last: @escaping () -> Void) {
        turn += 1
        let now = turn
        self.last = last
        withAnimation(.thrown(speed, over: way - pull)) { (goes, pull) = (true, way) }
        // Then it is there but for a point. The spring itself takes far longer to call itself done.
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            if now == turn { rest() }
        }
    }
}

/// What already says where a swipe leads while the files are still on their way.
struct Ahead<Content: View>: View {
    let ascent: Ascent
    @ViewBuilder let content: (Bool) -> Content
    var body: some View { content(ascent.goes) }
}

/// Where one folder is while another one comes or goes.
struct Level: ViewModifier {
    let ascent: Ascent
    /// It lies below the one that is pulled away.
    let below: Bool
    @Environment(\.room) private var room

    func body(content: Content) -> some View {
        content
            // This is turned round in Hebrew and Arabic, unlike the way of a finger.
            .offset(x: (below ? ascent.swiping ? ascent.pull - (room ?? 1000) : 0 : ascent.pull) * Upward.way)
            .opacity(below && !ascent.swiping ? 0 : 1)
            .environment(\.unseen, below)
            .allowsHitTesting(!below || ascent.goes)
    }
}

/// Makes a few more at a time, so that nobody notices.
struct Gradually<Content: View>: View {
    let ascent: Ascent
    /// This is the folder that is open. What fills the screen is needed now, and the rest can come after it: hundreds at
    /// once would take a second or two. Of the folder above, all of them are needed as soon as a finger pulls.
    let here: Bool
    let count: Int
    @ViewBuilder let content: (Int) -> Content
    @State private var most = 0
    private static var screen: Int { 40 }
    private var least: Int { here ? Self.screen : most < count && ascent.swiping ? .max / 2 : 0 }

    var body: some View {
        let least = least
        content(max(most, least))
            .task(id: [least, count]) {
                while max(most, least) < count, !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(0.05))
                    if !Upward.busy { most = max(most, least) + 3 }
                }
            }
            .onChange(of: least, initial: true) { most = max(most, least) }
    }
}

/// A finger that swipes over the files goes back to the folder above. The files come along with the finger, and a
/// sign beside them says where it leads. On the main page, where nothing is above, it pulls the menu in.
struct Upward: ViewModifier {
    /// Which way the finger goes: 1 is away from the menu, as everywhere on an iPad, and -1 is towards it. In Hebrew
    /// and Arabic, where the menu is on the right, both turn round by themselves.
    static let way = 1.0
    /// From here on it goes there when the finger leaves. A quick swipe may be shorter.
    static let far = 110.0
    /// A finger is swiping, or has done so a moment ago: what is under it is not meant.
    @MainActor static var busy = false

    let home: Home
    let narrow: Bool
    let ascent: Ascent
    let folder: UUID?
    let above: Folder?
    /// This is the main page.
    let first: Bool
    /// Nil where nothing is above, or where a swipe would only be in the way.
    let go: (() -> Void)?
    @Environment(\.layoutDirection) private var reads
    @Environment(\.room) private var room
    private var calm: Bool { false }
    /// Asked here and not by the page, which would be made anew whenever the menu opens.
    private var opens: Bool { first && !home.isOpen(narrow) }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: Self.way > 0 ? .leading : .trailing) { UpwardSign(ascent: ascent, name: above?.name ?? String(localized: "Main")) }
            // The menu always comes from its own side.
            .gesture(Swipe(sign: (first ? 1 : Self.way) * (reads == .rightToLeft ? -1 : 1), on: go != nil || opens, lands: { if ascent.goes { ascent.rest() } }, begins: {
                if first { if opens { home.grab(narrow) } } else if go != nil { ascent.begin(from: folder, to: above?.id) }
            }, moves: { if first { home.pull(to: $0) } else if ascent.swiping { ascent.pull = max(0, $0) } }, leaves: leave))
            .onDisappear { if first { home.release(false, speed: 0) } }
            .accessibilityAction(.escape) { go?() }
    }

    private func leave(_ meant: Bool, _ speed: Double) {
        if first { return home.release(meant, speed: speed) }
        guard ascent.swiping else { return }
        guard meant, let go else { return ascent.stay() }
        guard !calm else {
            ascent.rest()
            return withAnimation(.smooth(duration: 0.35)) { go() }
        }
        withAnimation(.glide) { home.top.low = ascent.low.contains(above?.id) }
        ascent.go(room ?? 1000, speed: speed, go)
    }
}

extension Animation {
    /// Goes on as fast as the finger was, but not so fast that it flies past its place.
    static func thrown(_ speed: Double, over way: Double) -> Animation {
        .interpolatingSpring(stiffness: 320, damping: 36, initialVelocity: min(max(speed, 0) / max(way, 1), 17))
    }
}

/// Says where the swipe leads. Only this is made anew at every step.
private struct UpwardSign: View {
    let ascent: Ascent
    let name: String

    var body: some View {
        if ascent.pull > 0, !ascent.goes { sign.transition(.opacity) }
    }

    private var sign: some View {
        let there = ascent.pull > Upward.far
        return Label(name, systemImage: "chevron.backward")
            .font(.headline).lineLimit(1).foregroundStyle(there ? Color.onAccent : Color.sign)
            .padding(.horizontal, 18).frame(height: 44)
            .background(there ? Color.vivid : .card, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            .scaleEffect(there ? 1.08 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: there)
            .opacity(min(1, ascent.pull / 60))
            .frame(maxWidth: 280, alignment: Upward.way > 0 ? .leading : .trailing)
            .padding(.horizontal, 20)
            .modifier(Beside())
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A finger that swipes towards the side of the open menu, over the menu or over the files, takes it away.
struct Outward: ViewModifier {
    let home: Home
    let narrow: Bool
    var on = true
    @Environment(\.layoutDirection) private var reads
    private var open: Bool { on && home.isOpen(narrow) }

    func body(content: Content) -> some View {
        content
            .gesture(Swipe(sign: reads == .rightToLeft ? 1 : -1, on: open, begins: { if open { home.grab(narrow) } }, moves: { home.pull(to: $0) }, leaves: { home.release($0, speed: $1) }))
            .onDisappear { if on { home.release(false, speed: 0) } }
    }
}

/// One finger or the Pencil, sideways. Everything else is left to those who were there before: the scrolling, a tile
/// that is held to be dragged, a name that is being written.
private struct Swipe: UIGestureRecognizerRepresentable {
    /// Where to: 1 is to the right.
    let sign: Double
    let on: Bool
    /// A finger comes down, whatever it will do.
    var lands: () -> Void = {}
    var begins: () -> Void = {}
    let moves: (Double) -> Void
    /// Whether it was far enough, or fast enough, and not turned back in the end. And how fast it was then.
    let leaves: (Bool, Double) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Judge { Judge() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = CommandLine.arguments.contains("often") ? ToldPan() : UIPanGestureRecognizer()
        if CommandLine.arguments.contains("often") { told("made, towards \(sign), on \(on)") }
        pan.maximumNumberOfTouches = 1
        // Not a pointer: that drags a tile at once, without holding it first.
        pan.allowedTouchTypes = [UITouch.TouchType.direct, .pencil].map { NSNumber(value: $0.rawValue) }
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        if CommandLine.arguments.contains("often") { told("brought up to date, towards \(sign), on \(on), state \(pan.state.rawValue), touches \(pan.numberOfTouches)") }
        (context.coordinator.sign, context.coordinator.on, context.coordinator.lands) = (sign, on, lands)
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began:
            Upward.busy = true
            // The first points were needed to know that it is a swipe. The files don't jump over them.
            pan.setTranslation(.zero, in: nil)
            begins()
        case .changed: moves(sign * pan.translation(in: nil).x)
        case .ended, .cancelled, .failed:
            let judge = context.coordinator, way = sign * pan.translation(in: nil).x, speed = sign * pan.velocity(in: nil).x
            // While the app is busy, a quick one may be nearly over before it is known to be one: its first points count,
            // and its speed, taken from few places, comes out too low.
            let whole = sign * (pan.location(in: nil).x - judge.place), quick = speed > 300 || judge.time < 0.2 && whole > 300 * judge.time
            if CommandLine.arguments.contains("often") { say("    left: state \(pan.state.rawValue), way \(way), whole \(whole), speed \(speed), after \(judge.time)") }
            leaves(pan.state == .ended && speed > -200 && (max(way, whole - 20) > Upward.far || whole > 20 && quick), speed)
            Task {
                try? await Task.sleep(for: .seconds(0.1))
                Upward.busy = false
            }
        default: break
        }
    }

    final class Judge: NSObject, UIGestureRecognizerDelegate {
        var sign = 1.0
        var on = false
        var lands: () -> Void = {}
        /// Where and when the finger came down.
        private(set) var place = 0.0
        private var landed = 0.0
        private weak var touch: UITouch?
        /// How long it has been there, by its own clock: the app may have been busy meanwhile.
        var time: Double { touch.map { $0.timestamp - landed } ?? .infinity }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // A swipe may have been lost together with its folder, when another one was opened in the menu meanwhile.
            if gesture.state == .possible { Upward.busy = false }
            lands()
            guard on else { return false }
            // In a name that is being written, a finger moves the cursor.
            var view = touch.view
            while let one = view {
                if one is UITextInput { return false }
                view = one.superview
            }
            (self.touch, place, landed) = (touch, touch.location(in: nil).x, touch.timestamp)
            return true
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard on, let pan = gesture as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: nil)
            if CommandLine.arguments.contains("often") { say("    begin? after \(time), speed \(speed), way \(pan.translation(in: nil)), on \(on)") }
            // One that has rested for a while holds a tile, for its menu or to drag it. But if it is far from there when
            // the app hears of it, then the app was busy, and the finger never rested.
            return speed.x * sign > 1.4 * abs(speed.y) && (time < 0.35 || abs(pan.translation(in: nil).x) > 60)
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            if CommandLine.arguments.contains("often") { told("together with \(type(of: other)) on \(other.view.map { "\(type(of: $0))" } ?? "no view"), \(other.state.rawValue)?") }
            return CommandLine.arguments.contains("both")
        }
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            if CommandLine.arguments.contains("often") { told("only after \(type(of: other)) on \(other.view.map { "\(type(of: $0))" } ?? "no view"), \(other.state.rawValue)?") }
            return false
        }

        /// The scrolling waits until it is clear that this is no swipe, which it is as soon as the finger moves.
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}
