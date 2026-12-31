import SwiftUI
import UIKit

/// The files over an open notebook. A finger pulls them in from the side of the menu, and the folders over them when it
/// goes on. The notebook stays where it is, a little darker, and a tap on it puts everything away.
@MainActor @Observable
final class Drawer {
    /// The header and the menu of these files. Those of the home screen, which lies under the notebook, stay as they are.
    let home = Home(beside: true)
    /// They are in the window, also while they are still going away.
    private(set) var there = false
    private(set) var open = false
    /// What is shown.
    var folder: UUID?
    /// How far a finger has pulled them: 0 is away, 1 the files, 2 the folders too.
    private var pull: Double?
    /// How wide the files are, and how wide the folders over them.
    @ObservationIgnored fileprivate var wide = 400.0
    @ObservationIgnored fileprivate var menu = 300.0
    /// Only as many files are there while they come in as can be seen at once: more would hold up the finger.
    private(set) var whole = false
    /// Where the finger took hold of them.
    @ObservationIgnored private var start = 0.0

    /// Where they come to rest, and where they are.
    var goal: Double { !open ? 0 : home.over ? 2 : 1 }
    var at: Double { pull ?? goal }

    /// Nearly half of the window, as wide as two or three files beside each other.
    static func wide(_ window: Double) -> Double { min(max(window * 0.48, 340), 560, window - 60) }

    func take(at folder: UUID?, in window: Double) {
        start = goal
        ready(at: folder, in: window)
        pull = start
    }

    /// A finger has landed at the edge. The files are made before it moves, so that they come with its first step.
    func expect(at folder: UUID?, in window: Double) {
        guard !there else { return }
        ready(at: folder, in: window)
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            if !open, pull == nil { there = false }
        }
    }

    private func ready(at folder: UUID?, in window: Double) {
        guard !there else { return }
        wide = Self.wide(window)
        self.folder = folder
        home.top.low = false
        home.fold(as: .shared)
        (whole, there) = (false, true)
    }

    /// One pull goes one step, however far.
    func move(by way: Double) { if there { pull = place(way) } }

    private func place(_ way: Double) -> Double {
        let points = spot(start) + way, at = points <= wide ? points / wide : 1 + (points - wide) / menu
        return min(max(at, start - 1, 0), start + 1, 2)
    }

    private func spot(_ at: Double) -> Double { at <= 1 ? at * wide : wide + (at - 1) * menu }

    /// The finger has left. A quick one says itself where they go, a slow one leaves it to how far they are.
    func leave(_ way: Double, _ speed: Double) {
        guard there else { return }
        let at = place(way), gone = at - start
        var step = abs(speed) > 350 ? speed.sign == .minus ? -1.0 : 1 : gone > 0.4 ? 1 : gone < -0.4 ? -1 : 0
        // Turned back on the way: it stays as it was.
        if step * gone < 0 { step = 0 }
        settle(min(max(start + step, 0), 2), speed)
    }

    func close() { if open { settle(0) } }

    /// Its notebook is gone.
    func drop() {
        (there, open, pull) = (false, false, nil)
        home.over = false
    }

    private func settle(_ new: Double, _ speed: Double = 0) {
        // It goes on as fast as the finger was.
        let left = spot(new) - spot(at), push = abs(left) > 1 ? min(max(speed / left, 0), 24) : 0
        withAnimation(.interpolatingSpring(stiffness: 260, damping: 32, initialVelocity: push), completionCriteria: .removed) {
            pull = nil
            open = new >= 1
            home.over = new >= 2
        } completion: {
            if self.open { self.whole = true } else if self.pull == nil { self.there = false }
        }
    }
}

/// What lies over the notebook.
struct DrawerView: View {
    let drawer: Drawer
    /// Goes to a notebook.
    let go: ([Route]) -> Void
    @Environment(Store.self) private var store

    private var path: Binding<[Route]> {
        Binding { Route.to(drawer.folder, in: store) } set: { new in
            if case .notebook = new.last { return leave(new) }
            drawer.folder = new.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last
        }
    }

    var body: some View {
        GeometryReader { box in
            let wide = Drawer.wide(box.size.width)
            let _ = Spy.path = path
            if drawer.there {
                ZStack(alignment: .topLeading) {
                    Shade(drawer: drawer, from: 0, most: 0.3) { drawer.close() }
                    FolderView(id: store.folder(drawer.folder)?.id, path: path, drawer: drawer)
                        .frame(width: wide)
                        .background {
                            ZStack {
                                Color.desk.shadow(color: .black.opacity(0.22), radius: 14)
                                Wall()
                            }
                            .ignoresSafeArea()
                        }
                        .modifier(Sliding(drawer: drawer, from: 0, wide: wide))
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) { drawer.close() }
                }
                .onChange(of: wide, initial: true) { drawer.wide = wide }
            }
        }
        // The keyboard lies over it and pushes nothing up.
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    /// The other notebook takes its place below, and then the files go away: opening it takes a moment, in which nothing
    /// would move.
    private func leave(_ way: [Route]) {
        go(way)
        Task {
            try? await Task.sleep(for: .seconds(0.06))
            drawer.close()
        }
    }
}

/// The files, and the menu with the folders that comes over them.
struct DrawerSplit<Side: View, Main: View>: View {
    let drawer: Drawer
    /// So wide that every name in the menu can be read.
    let least: Double
    let side: Side
    let main: Main

    var body: some View {
        GeometryReader { box in
            // A strip of the files stays to be seen, and leads back to them.
            let whole = Double(box.size.width), wide = min(max(drawer.home.width, least), whole - 44)
            ZStack(alignment: .topLeading) {
                main
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.lead, 0)
                    .environment(\.room, whole)
                Shade(drawer: drawer, from: 1, most: 0.3) { drawer.home.toggle(true) }
                side
                    .frame(width: wide)
                    .frame(maxHeight: .infinity)
                    .background(Color.menu, ignoresSafeAreaEdges: [.vertical, .leading])
                    .contentShape(Rectangle())
                    .modifier(Sliding(drawer: drawer, from: 1, wide: wide))
                    .accessibilityElement(children: .contain)
                    .accessibilitySortPriority(1)
                    .accessibilityHidden(!drawer.home.over)
            }
            .onChange(of: wide, initial: true) { drawer.menu = wide }
        }
    }
}

// Only these two are made anew at every step of a finger.

/// Comes in from the side of the menu while the drawer goes from one number to the next.
private struct Sliding: ViewModifier {
    let drawer: Drawer
    let from: Double
    let wide: Double

    func body(content: Content) -> some View {
        // Away, its shadow isn't to be seen either. It is turned round by itself in Hebrew and Arabic.
        content.offset(x: (min(max(drawer.at - from, 0), 1) - 1) * (wide + (drawer.at > from ? 0 : 40)))
    }
}

private struct Shade: View {
    let drawer: Drawer
    let from: Double
    let most: Double
    let tap: () -> Void

    var body: some View {
        let part = min(max(drawer.at - from, 0), 1)
        Color.black.opacity(part * most)
            .overlay { Wall(tap: tap) }
            .ignoresSafeArea()
            .allowsHitTesting(part > 0)
            .accessibilityHidden(true)
    }
}

/// Keeps fingers and the Pencil from the page below. The page is a view of UIKit, and only another one is sure to be hit
/// before it.
private struct Wall: UIViewRepresentable {
    var tap: () -> Void = {}

    func makeCoordinator() -> Ear { Ear() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Ear.tapped)))
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.tap = tap }

    @MainActor final class Ear: NSObject {
        var tap: () -> Void = {}
        @objc func tapped() { tap() }
    }
}

/// Hears the finger that pulls. It sits on the whole window, so that it hears it over the page and over the files, and
/// takes only what is meant for it: what begins at the very edge, and on pages that are below each other also a finger that
/// goes sideways over the page, where nothing else would come of it.
struct DrawerPull: UIViewRepresentable {
    let drawer: Drawer
    /// Whether a notebook is open.
    let on: Bool
    /// Its folder.
    let folder: () -> UUID?
    @Environment(\.layoutDirection) private var reads

    /// So far from the edge of the window a finger may land. The rest of a page that turns sideways belongs to its pages.
    static let edge = 24.0

    func makeCoordinator() -> Judge { Judge(drawer) }

    func makeUIView(context: Context) -> UIView {
        let view = Root()
        view.isUserInteractionEnabled = false
        view.judge = context.coordinator
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let judge = context.coordinator
        Spy.drawer = drawer
        (judge.on, judge.sign, judge.folder) = (on, reads == .rightToLeft ? -1 : 1, folder)
    }

    static func dismantleUIView(_ view: UIView, coordinator: Judge) {
        for one in [coordinator.pan, coordinator.line] { one.view?.removeGestureRecognizer(one) }
    }

    /// Puts the gesture onto what all of the window lies in. Sheets lie beside that.
    private final class Root: UIView {
        weak var judge: Judge?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            say("    the pull moves to a window: \(window != nil)")
            guard let judge else { return }
            let all: UIView? = window?.rootViewController?.view ?? window
            // Taken off and put on again, a gesture would lose the finger that is on its way.
            for one in [judge.pan, judge.line] where one.view !== all {
                one.view?.removeGestureRecognizer(one)
                all?.addGestureRecognizer(one)
            }
        }
    }

    /// At the edge of the window a page doesn't take the finger away from it. A page that still moves would, and so would its
    /// scroll bar: both take hold with the touch itself, before anyone can know where the finger goes.
    final class Pull: UIPanGestureRecognizer {
        var firm = false

        override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
            !(firm && other is UIPanGestureRecognizer) && super.canBePrevented(by: other)
        }

        /// Ends what has taken hold of the page nevertheless.
        func alone(_ touch: UITouch?) {
            for other in touch?.gestureRecognizers ?? [] where other !== self && other is UIPanGestureRecognizer && [.began, .changed].contains(other.state) {
                other.isEnabled = false
                other.isEnabled = true
            }
        }
    }

    @MainActor final class Judge: NSObject, UIGestureRecognizerDelegate {
        let pan = Pull()
        /// For the edge where fingers write: there every other gesture has to wait for PencilKit, which begins its line with
        /// the first touch. This one only goes along.
        let line = Follower()
        /// Where that finger landed, and where it was in the last moments.
        private var from = CGPoint.zero
        private var last: [Touched] = []
        /// Whether it pulls. Nil until that is clear.
        private var pulls: Bool?
        private let drawer: Drawer
        var on = false
        /// Which way opens it: 1 is to the right.
        var sign = 1.0
        var folder: () -> UUID? = { nil }
        private weak var touch: UITouch?
        private var landed = 0.0
        /// It landed at the very edge.
        private var edge = false
        /// Something was being written when it landed. By the time a gesture hears of a touch, its own line counts already.
        private var busy = false

        init(_ drawer: Drawer) {
            self.drawer = drawer
            super.init()
            pan.maximumNumberOfTouches = 1
            // Over the files a Pencil is as good as a finger. On the page it writes.
            pan.allowedTouchTypes = [UITouch.TouchType.direct, .pencil].map { NSNumber(value: $0.rawValue) }
            pan.delegate = self
            pan.addTarget(self, action: #selector(pulled))
            line.begins = { [weak self] in self?.follows($0) == true }
            line.goes = { [weak self] in self?.goes($0) }
            line.ends = { [weak self] in self?.ends($0) }
        }

        /// The notebook in this window.
        private var desk: Desk? { Desk.opened.last { $0.strip.window != nil && $0.strip.window === pan.view?.window } }

        @objc private func pulled() {
            if pan.state != .changed { say("    pull \(pan.state.rawValue) at \(Int(pan.translation(in: nil).x)), speed \(Int(pan.velocity(in: nil).x)), there \(drawer.there)") }
            switch pan.state {
            case .began:
                Upward.busy = true
                drawer.take(at: folder(), in: Double(pan.view?.bounds.width ?? 800))
                // The first points were needed to know what it is. Nothing jumps over them.
                pan.setTranslation(.zero, in: nil)
            case .changed: drawer.move(by: sign * pan.translation(in: nil).x)
            case .ended, .cancelled, .failed:
                let ended = pan.state == .ended
                drawer.leave(ended ? sign * pan.translation(in: nil).x : 0, ended ? sign * pan.velocity(in: nil).x : 0)
                Task {
                    try? await Task.sleep(for: .seconds(0.1))
                    Upward.busy = false
                }
            default: break
            }
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            say("    lands: writing \(desk?.writing == true), desk \(desk != nil), at \(touch.location(in: pan.view).x) on \(touch.view.map { "\(type(of: $0))" } ?? "nothing"), fingers \(desk?.strip.fingers == true), pair \(desk?.strip.pair == true)")
            guard on, !First.shared.open, let all = pan.view else { return false }
            (self.touch, landed, edge, busy) = (touch, touch.timestamp, false, desk?.writing == true)
            pan.firm = false
            var strip: StripView?, view = touch.view
            while let one = view, one !== all {
                // In words that are being written, a finger moves the cursor.
                if one is UITextInput, !(one is Canvas) { return false }
                if let one = one as? StripView { strip = one }
                // What moves sideways by itself goes on doing so.
                if drawer.open, let rail = one as? UIScrollView, rail.isScrollEnabled, rail.contentSize.width > rail.bounds.width + 1 { return false }
                view = one.superview
            }
            if drawer.open { return true }
            // Nor for a hand that lies down there to write.
            guard touch.type == .direct, touch.majorRadius < 40, let desk, !busy else { return false }
            edge = atEdge(touch)
            if edge {
                // On the page itself fingers may write.
                if strip != nil, desk.strip.fingers { return false }
                pan.firm = true
                if strip != nil { expect() }
                return true
            }
            // Pages that lie side by side are turned this way, and so is a page that is wider than the window moved.
            guard let strip, strip === desk.strip, strip.down, !strip.fingers, let page = strip.page(at: touch.location(in: strip)) else { return false }
            return page.canvas.contentSize.width <= page.canvas.bounds.width + 1 && !page.holds(from: strip, touch.location(in: strip))
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            let speed = pan.velocity(in: nil), way = speed.x * sign
            say("    begins? speed \(Int(speed.x)) \(Int(speed.y)), edge \(edge), goal \(drawer.goal), after \((touch?.timestamp ?? landed) - landed)")
            guard abs(speed.x) > 1.4 * abs(speed.y), way > 0 ? drawer.goal < 2 : drawer.open else { return false }
            // Before it begins: as long as the page has the finger, it would only wait.
            if edge { pan.alone(touch) }
            // One that has rested for a while holds something: a file to drag it, or a word to select it.
            // Counted by the touch itself: the app may have been busy meanwhile.
            return edge || (touch?.timestamp ?? landed) - landed < 0.4
        }

        /// Whatever moves or writes there waits until it is clear that this isn't meant, which it is as soon as the finger
        /// moves. That is asked only for touches that this one hears at all.
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }

        private func atEdge(_ touch: UITouch) -> Bool {
            guard let all = pan.view else { return false }
            let x = touch.location(in: all).x
            return (sign > 0 ? x : all.bounds.width - x) < DrawerPull.edge
        }

        /// Not within the touch itself, which goes on to others.
        private func expect() {
            func told(_ when: String) { say("    \(when): pull \(pan.state.rawValue), \(pan.numberOfTouches) fingers, page \((desk?.strip.page?.canvas).map { "\($0.panGestureRecognizer.state.rawValue) \($0.isDecelerating) \($0.isTracking)" } ?? "none")") }
            told("lands")
            DispatchQueue.main.async { [self] in
                told("before the files")
                drawer.expect(at: folder(), in: Double(pan.view?.bounds.width ?? 800))
                DispatchQueue.main.async { told("after them") }
            }
        }

        // MARK: Where fingers write

        private func follows(_ touch: UITouch) -> Bool {
            say("    follows? in the strip \(desk.map { touch.view?.isDescendant(of: $0.strip) == true } ?? false), edge \(atEdge(touch)), writing \(desk?.writing == true)")
            guard on, !First.shared.open, !drawer.open, touch.type == .direct, let desk, desk.strip.fingers, touch === self.touch, !busy, touch.majorRadius < 40, touch.view?.isDescendant(of: desk.strip) == true, atEdge(touch) else { return false }
            (from, last, pulls) = (touch.location(in: nil), [], nil)
            return true
        }

        private func goes(_ new: [Touched]) {
            guard let now = new.last, pulls != false else { return }
            last = (last + new).filter { now.time - $0.time < 0.08 }
            let x = now.at.x - from.x, y = now.at.y - from.y
            if pulls == true { return drawer.move(by: sign * x) }
            guard hypot(x, y) > 10 else { return }
            say("    goes \(Int(x)) \(Int(y)), pair \(desk?.strip.pair == true)")
            // Two fingers move the page, and a line that goes up or down is one.
            guard let desk, !desk.strip.pair, sign * x > 1.4 * abs(y) else { return pulls = false }
            pulls = true
            // The line that began under it was never meant.
            desk.strip.paired()
            desk.trace.end()
            drawer.take(at: folder(), in: Double(pan.view?.bounds.width ?? 800))
            from = now.at
        }

        private func ends(_ whole: Bool) {
            say("    ends \(whole), pulls \(pulls == true), \(last.count) points")
            guard pulls == true, let now = last.last, let old = last.first else { return }
            pulls = nil
            let time = now.time - old.time
            drawer.leave(whole ? sign * (now.at.x - from.x) : 0, whole && time > 0.01 ? sign * (now.at.x - old.at.x) / time : 0)
        }
    }
}
