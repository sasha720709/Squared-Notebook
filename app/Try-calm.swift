import SwiftUI
import UIKit

/// Where the pages of this check are.
@Observable private final class CalmWay {
    var path: [Int] = []
    /// A window lies above the second page.
    var above = false
}

private struct CalmPages: View {
    @Bindable var way: CalmWay

    var body: some View {
        NavigationStack(path: $way.path) {
            Sheeted { Text(verbatim: "The first page") }
                .navigationTitle(Text(verbatim: "First"))
                .navigationDestination(for: Int.self) { _ in
                    Sheeted { ForEach(0..<30, id: \.self) { Text(verbatim: "Row \($0)") } }
                        .navigationTitle(Text(verbatim: "Second"))
                        .sheet(isPresented: $way.above) { Text(verbatim: "Above").frame(width: 300, height: 300) }
                }
        }
    }
}

extension Try {
    /// "calm": a page isn't swiped away while a window above it is still closing. First with the gesture that waits for that,
    /// then with that gesture switched off, to see what iOS does by itself. And afterwards one can swipe back again.
    func calm() async {
        desk.close()
        desk.strip.removeFromSuperview()
        let way = CalmWay(), ear = Ear()
        let host = UIHostingController(rootView: AnyView(CalmPages(way: way).environment(store)))
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(0.8)

        func stacks(_ one: UIViewController) -> [UINavigationController] { ((one as? UINavigationController).map { [$0] } ?? []) + one.children.flatMap(stacks) }
        guard let stack = stacks(host).first else { return check(false, "no stack of pages") }
        func waiting() -> [UIGestureRecognizer] { stack.view.gestureRecognizers?.filter { String(describing: type(of: $0)).contains("Calm") } ?? [] }
        func swipe() async {
            let wide = view.bounds.width, y = view.bounds.midY
            await play([Glide(from: CGPoint(x: 0.3 * wide, y: y), to: CGPoint(x: 0.85 * wide, y: y), long: 0.22)], ear)
        }
        func deep() async {
            way.path = [1]
            await wait(1.1)
            check(stack.viewControllers.count == 2, "the second page didn't come")
        }

        check(waiting().count == 1, "\(waiting().count) gestures that wait, and not one")
        say("the edge: \(stack.interactivePopGestureRecognizer.map { "\(type(of: $0)), on \($0.isEnabled)" } ?? "none")")
        if #available(iOS 26, *) { say("the page: \(stack.interactiveContentPopGestureRecognizer.map { "\(type(of: $0)), on \($0.isEnabled)" } ?? "none")") }
        await deep()
        check(waiting().count == 1, "\(waiting().count) gestures that wait on the second page, and not one")
        await swipe()
        await wait(1)
        let works = stack.viewControllers.count == 1
        say("a swipe goes back here: \(works), the path holds \(way.path.count)")
        guard works else { return }

        for off in [false, true] {
            waiting().forEach { $0.isEnabled = !off }
            let name = off ? "without it" : "with it"
            for late in [0.02, 0.1, 0.2, 0.3] {
                way.path = []
                await wait(0.6)
                await deep()
                way.above = true
                await wait(1)
                guard let above = stack.presentedViewController else { return check(false, "no window above") }
                // As with a finger that swipes it down: SwiftUI hears of it only once it has gone.
                above.dismiss(animated: true)
                await wait(late)
                let there = stack.presentedViewController != nil
                await swipe()
                let soon = stack.viewControllers.count, moving = stack.transitionCoordinator != nil
                await wait(1.2)
                let then = stack.viewControllers.count
                say("\(name), \(late) s after the window began to close: still there \(there), pages \(soon) then \(then), moving \(moving) then \(stack.transitionCoordinator != nil), the path \(way.path.count), SwiftUI's window \(way.above)")
                if !off, there { check(then == 2, "\(name), \(late): a page was swiped away under a closing window") }
                way.above = false
                await wait(0.5)
                if stack.viewControllers.count == 1 {
                    way.path = []
                    await wait(0.5)
                    await deep()
                }
                await swipe()
                await wait(1)
                check(stack.viewControllers.count == 1, "\(name), \(late): afterwards no swipe goes back any more, moving \(stack.transitionCoordinator != nil)")
            }
        }
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }
}
