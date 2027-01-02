import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The pages on top of each other: the folders and the open notebook.
///
/// When the app stands still just while a page slides in, iOS can believe for ever that it is still on its way. From then
/// on every way back waits for that, the system's own arrow too, and the notebook could only be left by closing the app
/// (others tell of it in https://github.com/software-mansion/react-native-screens/issues/4503). So it is looked after
/// whether a way has led anywhere. If not, the pages are put up anew, as they should be.
struct Pile<Root: View>: View {
    @Binding var path: [Route]
    @ViewBuilder let root: Root
    @Environment(Store.self) private var store
    @State private var round = 0
    @State private var lookout = Lookout()

    var body: some View {
        NavigationStack(path: $path) { root.background { StackFinder(lookout: lookout, back: back).accessibilityHidden(true) } }
            .id(round)
            .onChange(of: path) { old, new in lookout.follow({ arrived(from: old, to: new) }, else: renew) }
    }

    /// Whether what one sees is what the path says.
    private func arrived(from old: [Route], to new: [Route]) -> Bool {
        let open = Desk.opened
        for case .notebook(let id) in old where !new.contains(.notebook(id)) {
            if open.contains(where: { $0.notebook == id && seen($0) }) { return false }
        }
        guard case .notebook(let id)? = new.last, store[id] != nil else { return true }
        return store.writing.contains(id) || open.contains { $0.notebook == id }
    }

    /// Whether it is on the screen in this window. Until the pages were found, every window counts.
    private func seen(_ desk: Desk) -> Bool {
        guard let there = desk.strip.window else { return false }
        return lookout.stack?.view.window.map { $0 === there } ?? true
    }

    /// The arrow back was tapped. This is for when nothing comes of it.
    private func back() -> () -> Void {
        let here = path
        return {
            if path == here, !path.isEmpty { path.removeLast() }
            renew()
        }
    }

    private func renew() {
        let old = Desk.opened.filter(seen)
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) { round += 1 }
        Task {
            // One that didn't hear that it has gone.
            try? await Task.sleep(for: .seconds(1))
            for desk in old where desk.strip.window == nil && Desk.opened.contains(where: { $0 === desk }) { desk.close() }
        }
    }
}

/// Looks whether the pages come to where they were sent.
@MainActor private final class Lookout {
    weak var stack: UINavigationController?
    private var look: Task<Void, Never>?
    /// The slide that never ends.
    private weak var ghost: AnyObject?

    /// - Parameters:
    ///   - there: whether they have come there.
    ///   - waits: how long to look, if the last slide never ended.
    ///   - renew: what to do if they never come there.
    func follow(_ there: @escaping () -> Bool, haunted waits: Int = 0, else renew: @escaping () -> Void) {
        look?.cancel()
        if haunted, waits == 0, !covered { return give(up: "at once", renew) }
        let most = haunted ? max(waits, 1) : 12
        look = Task {
            var slide: AnyObject?, gone = -1
            // Many short waits: while the app stands still, only one of them goes by.
            while gone < most {
                try? await Task.sleep(for: .seconds(0.15))
                if Task.isCancelled { return }
                let now = stack?.transitionCoordinator
                if now == nil, there() { return }
                // As long as a finger leads the page, it is on its way.
                gone = now?.isInteractive == true || now !== slide || covered ? 0 : gone + 1
                slide = now
            }
            guard there() else { return give(up: "nothing came", renew) }
            // The page is there and can be used. It is put up anew once somebody wants to leave it.
            log("noticed")
            ghost = slide
        }
    }

    private func give(up when: String, _ renew: () -> Void) {
        log(when)
        ghost = nil
        renew()
    }

    /// The arrow back was tapped. The path hears of that only once the page has gone.
    func tapped(_ back: @escaping () -> Void) {
        guard let top = stack?.topViewController else { return }
        follow({ [weak self, weak top] in self?.stack?.topViewController !== top }, haunted: 3, else: back)
    }

    private var haunted: Bool { ghost != nil && ghost === stack?.transitionCoordinator }

    /// Something lies above the pages, or the app isn't on the screen. Then they may come later, and what lies there, a scan
    /// for example, would go together with them.
    private var covered: Bool { UIApplication.shared.applicationState == .background || stack?.presentedViewController.map { !$0.isBeingDismissed } == true }

    /// What iOS says about it, for the report.
    private func log(_ when: String) {
        guard let stack else { return Steps.log("pages are stuck, \(when)") }
        let slide = stack.transitionCoordinator, pages = stack.viewControllers
        let ends = [UITransitionContextViewControllerKey.from, .to].map { key in slide?.viewController(forKey: key).flatMap { pages.firstIndex(of: $0) }.map { "\($0 + 1)" } ?? "-" }
        var moving: [String] = [], views: [UIView] = [stack.view]
        while let view = views.popLast(), moving.count < 6 {
            moving += view.layer.animationKeys() ?? []
            if !(view is UIScrollView) { views += view.subviews }
        }
        Steps.log("pages are stuck, \(when): \(pages.count) there, " + (slide.map { "slide from \(ends[0]) to \(ends[1]), \($0.isAnimated ? "" : "not ")animated, \($0.isCancelled ? "cancelled, " : "")\(Int($0.transitionDuration * 1000)) ms" } ?? "no slide") + ", moving: \(moving.isEmpty ? "nothing" : moving.joined(separator: " "))\(stack.presentedViewController == nil ? "" : ", a window above")\(stack.view.window == nil ? ", not in a window" : "")")
    }
}

/// Finds what iOS keeps the pages in, and hears when its arrow back is tapped.
private struct StackFinder: UIViewControllerRepresentable {
    let lookout: Lookout
    /// What to do if nothing comes of it.
    let back: () -> () -> Void

    func makeUIViewController(context: Context) -> Finder { Finder() }
    func updateUIViewController(_ finder: Finder, context: Context) {
        finder.tell = { [lookout, back] stack, tapped in
            lookout.stack = stack
            if tapped { lookout.tapped(back()) }
        }
    }

    final class Finder: UIViewController {
        var tell: (UINavigationController, _ tapped: Bool) -> Void = { _, _ in }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            find()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            find()
        }

        private func find() {
            guard let stack = navigationController else { return }
            tell(stack, false)
            guard stack.view.gestureRecognizers?.contains(where: { $0 is BackEar }) != true else { return }
            let ear = BackEar(target: nil, action: nil)
            (ear.cancelsTouchesInView, ear.delaysTouchesEnded) = (false, false)
            ear.stack = stack
            ear.heard = { [weak self, weak stack] in if let self, let stack { tell(stack, true) } }
            stack.view.addGestureRecognizer(ear)
        }
    }
}

/// Hears a tap on the system's arrow back, and takes nothing from it.
private final class BackEar: UIGestureRecognizer {
    weak var stack: UINavigationController?
    var heard: () -> Void = {}
    private var start: (place: CGPoint, time: TimeInterval)?

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard start == nil, touches.count == 1, let touch = touches.first, let stack, stack.viewControllers.count > 1, !stack.isNavigationBarHidden else { return state = .failed }
        let bar = stack.navigationBar, place = touch.location(in: bar)
        let far = bar.effectiveUserInterfaceLayoutDirection == .rightToLeft ? bar.bounds.width - place.x : place.x
        // Upright, the name of the notebook begins 64 points from the edge, and a tap on it must never count as one on the
        // arrow. Sideways the arrow lies further inside. On a wide iPhone other buttons come right after it: nobody listens there.
        let most = stack.traitCollection.horizontalSizeClass != .compact ? 0 : bar.bounds.width < 500 ? 58 : 86.0
        guard bar.bounds.contains(place), far < most else { return state = .failed }
        start = (place, touch.timestamp)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let start, let touch = touches.first, let bar = stack?.navigationBar {
            let end = touch.location(in: bar)
            // A longer one opens the list of the pages before.
            if touch.timestamp - start.time < 0.45, hypot(end.x - start.place.x, end.y - start.place.y) < 12 { heard() }
        }
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    override func reset() {
        super.reset()
        start = nil
    }
}
