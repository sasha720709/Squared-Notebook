import ObjectiveC
import UIKit

/// On an iPad each step for undo ends with the turn of the run loop in which it began. A Mac ends them after each event of its
/// own (`NSApplication`), and in this program none ever comes: all that is done would be one step that never ends, and the button
/// for undo would stay gray. So this program ends them itself, with what the Mac would call, at the same moment as an iPad.
@MainActor
enum StepsEnd {
    private static let close = NSSelectorFromString("_endTopLevelGroupings")
    private static var watch: CFRunLoopObserver?

    /// All that are open now. False, if this Mac can't do it.
    @discardableResult
    static func now() -> Bool {
        guard let way = class_getClassMethod(UndoManager.self, close) else { return false }
        typealias End = @convention(c) (AnyClass, Selector) -> Void
        unsafeBitCast(method_getImplementation(way), to: End.self)(UndoManager.self, close)
        return true
    }

    /// From now on, at the end of each turn.
    static func begin() {
        guard watch == nil else { return }
        guard now() else { return say("steps for undo can't be ended on this Mac") }
        let one = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, true, 350_000) { _, _ in
            MainActor.assumeIsolated { _ = now() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), one, .commonModes)
        watch = one
    }
}

extension Try {
    /// An event of the system ends, and with it each step for undo that is still open.
    @discardableResult
    func eventEnds() -> Bool { StepsEnd.now() }
}

extension Try {
    /// "spares": a page is left in the same moment in which something on it changed. Its step for undo hasn't ended by then, so
    /// its view may not be wiped for another page yet: iOS 18 is said to stop an app that wipes an open step. At the end it does
    /// that with a step of its own, to see what this system says to it.
    func spares() async {
        for down in [false, true] {
            let name = down ? "below each other" : "side by side", book = make(9, down: down)
            open(book)
            await wait(1.2)
            guard let pages = store[book]?.pages else { return check(false, "no notebook") }
            for (number, goal) in [6, 1, 7, 0, 5].enumerated() {
                guard let left = strip.page else { return check(false, "\(name) \(number): no page") }
                let before = desk.at, old = left.id
                var new = Thing(.box, from: CGPoint(x: 80, y: 120), to: CGPoint(x: 240, y: 200), color: "C42B30")
                new.words = "Step \(number)"
                desk.lay(left.things + [new], on: old)
                let open = left.canvas.undo.groupingLevel
                desk.go(to: goal)
                strip.layoutIfNeeded()
                let again = pages.first { $0 != old && strip.view($0) === left }
                check(open == 0 || again == nil, "\(name) \(number): the view of page \(before) shows page \(again.flatMap { pages.firstIndex(of: $0) } ?? -1) already, with \(open) open steps")
                await wait(0.9)
                check(desk.at == goal && strip.page?.id == pages[goal], "\(name) \(number): page \(goal) is meant, \(desk.at) is there")
                check(strip.page?.canvas.undo.groupingLevel == 0, "\(name) \(number): \(strip.page?.canvas.undo.groupingLevel ?? -1) steps are still open")
                check(!desk.canUndo, "\(name) \(number): undo is offered on a page where nothing was done")
                check(store[book]?.things(old).contains { $0.words == new.words } == true, "\(name) \(number): what was laid down is lost")
            }
            desk.close()
        }
        let one = UndoManager()
        one.registerUndo(withTarget: self) { _ in }
        let open = one.groupingLevel
        one.removeAllActions()
        let wiped = one.groupingLevel
        StepsEnd.now()
        say("an open step: \(open), wiped: \(wiped), after the turn: \(one.groupingLevel)")
        say("spares: \(wrong) things wrong")
    }
}
