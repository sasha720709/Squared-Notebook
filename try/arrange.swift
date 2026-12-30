import SwiftUI
import UIKit

/// Where the signs and the places of the bar's editor are. `ways.py` has it write them down.
@MainActor enum Spots {
    static var signs: [BarItem: CGRect] = [:]
    static var zones: [String: CGRect] = [:]
}

extension Try {
    /// Arranging the buttons with a real finger: what is thrown or let go outside of the bar has to be put away.
    func arrange() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        for key in ["bar", "bar.board", "bar.canvas", "dock", "bar.solid", "bar.glass"] { UserDefaults.standard.removeObject(forKey: key) }
        // What people have from earlier builds.
        func saved(_ middle: [TopBar.Piece], _ right: [TopBar.Piece], known: Bool = true) -> TopBar {
            var one = TopBar.usual
            (one[.middle], one[.right]) = (middle, right)
            var data = one.data
            if !known { data = Data(String(data: data, encoding: .utf8)!.replacingOccurrences(of: "\"numbers\":true", with: "\"paper\":true").utf8); one[.footRight] = [] }
            return TopBar(data, .book)
        }
        let few = TopBar.Piece.row(.pen, .marker, .eraser, .lasso), papered = TopBar.Piece.row(.photo, .template, .page, .share, .ai), plain = TopBar.Piece.row(.photo, .page, .share, .ai)
        check(TopBar.usual.place(of: .template) == nil, "paper is still in the bar one starts with")
        check(TopBar.usual.unused.contains(.template), "paper isn't among the unused ones")
        for (name, bar) in [("all tools and paper", saved(TopBar.tools, papered)), ("few tools and paper", saved(few, papered)), ("few tools", saved(few, plain)), ("few tools and paper, before the number", saved(few, papered, known: false))] { check(bar.looks(like: .usual), "\(name): not the new bar") }
        var mine = TopBar.usual
        mine[.right] = papered
        mine.move(.laser, to: nil)
        check(TopBar(mine.data, .book).place(of: .template)?.zone == .right, "a bar that was arranged has lost its paper")
        check(TopBar(mine.data, .book).place(of: .laser) == nil, "a bar that was arranged has changed")

        let host = UIHostingController(rootView: BarEditor().environment(store).environment(cloud).environment(icloud).environment(reading))
        host.traitOverrides.activeAppearance = .active
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(2)
        let zero = host.view.convert(CGPoint(x: host.view.safeAreaInsets.left, y: host.view.safeAreaInsets.top), to: nil)
        say("window \(view.window?.bounds.size ?? .zero), begins at \(zero), bar \(Spots.zones["bar"] ?? .zero), tray \(Spots.zones["tray"] ?? .zero)")
        func shot() -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }
        }
        func sheet(_ name: String, _ some: [UIImage]) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 0.6
            let wide = some.reduce(0) { $0 + $1.size.width + 12 }, tall = some.map(\.size.height).max() ?? 0
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: wide, height: tall), format: format).image { context in
                UIColor.gray.setFill()
                context.fill(CGRect(x: 0, y: 0, width: wide, height: tall))
                var x = 0.0
                for one in some { one.draw(at: CGPoint(x: x, y: 0)); x += one.size.width + 12 }
            }))
        }
        func at(_ item: BarItem) -> CGPoint { let box = Spots.signs[item] ?? .zero; return CGPoint(x: box.midX + zero.x, y: box.midY + zero.y) }
        func at(_ zone: TopBar.Zone) -> CGPoint { let box = Spots.zones[zone.rawValue] ?? .zero; return CGPoint(x: box.midX + zero.x, y: box.midY + zero.y) }
        var kind = TopBar.Kind.book
        func bar() -> TopBar { TopBar(UserDefaults.standard.data(forKey: kind.key) ?? Data(), kind) }
        func place(_ item: BarItem) -> String { bar().place(of: item).map { "\($0.zone.rawValue) \($0.index)" } ?? "away" }
        /// What came of it, and whether all others are where they were.
        func judge(_ name: String, _ item: BarItem, _ want: String, before: TopBar) {
            let now = place(item), others = BarItem.allCases.filter { $0 != item && before.place(of: $0)?.zone != bar().place(of: $0)?.zone }
            check(now.hasPrefix(want), "\(name): \(item.rawValue) is \(now) and not \(want)")
            check(others.isEmpty, "\(name): \(others.map(\.rawValue)) went too")
            say("\(name): \(item.rawValue) \(now)")
        }
        func go(_ name: String, _ item: BarItem, by: CGPoint = .zero, to: CGPoint? = nil, long: Double, rest: Double, want: String, film: Bool = false, cancelled: Bool = false) async {
            let from = at(item), before = bar(), to = to ?? CGPoint(x: from.x + by.x, y: from.y + by.y)
            var some: [UIImage] = film ? [shot()] : [], times: [Int] = []
            await play([Glide(from: from, to: to, start: 0.03, long: long, lift: rest, cancelled: cancelled)]) { now in
                if film, now > 0.03 + long * 0.7, some.count < 2 { some.append(shot()) }
            }
            if film {
                let begun = CACurrentMediaTime()
                for ms in [15, 90, 170, 260, 420, 800] {
                    try? await Task.sleep(for: .milliseconds(max(1, ms - Int((CACurrentMediaTime() - begun) * 1000))))
                    times.append(Int((CACurrentMediaTime() - begun) * 1000))
                    some.append(shot())
                }
                sheet("\(name): before, held, then after \(times.map(String.init).joined(separator: ", ")) ms", some)
            }
            await wait(0.9)
            judge(name, item, want, before: before)
        }
        if true {
            // Does a finger of this program reach the gestures of SwiftUI at all?
            let ear = Ear(), from = at(.liner)
            var part = Finger.under(from, view.window!)
            while let one = part {
                say("under \(type(of: one)) \(one.frame) touches \(one.isUserInteractionEnabled) listens \((one.gestureRecognizers ?? []).map { "\(type(of: $0))\($0.isEnabled ? "" : " off")" })")
                part = one.superview
            }
            func names(_ kind: AnyClass?, _ word: String, _ whole: Bool = false) -> [String] {
                var many: UInt32 = 0
                guard let kind, let list = class_copyMethodList(kind, &many) else { return ["none"] }
                defer { free(list) }
                return (0..<Int(many)).map { NSStringFromSelector(method_getName(list[$0])) + " " + String(cString: method_getTypeEncoding(list[$0])!) }.filter { whole || $0.lowercased().contains(word) }.sorted()
            }
            say("UITouch: " + names(UITouch.self, "respond").joined(separator: " | "))
            say("UITouch: " + names(UITouch.self, "gesture").joined(separator: " | "))
            say("UITouch: " + names(UITouch.self, "container").joined(separator: " | "))
            say("UIView: " + names(UIView.self, "hittest").joined(separator: " | "))
            say("UIWindow: " + names(UIWindow.self, "hittest").joined(separator: " | "))
            say("UIResponder: " + names(UIResponder.self, "gesture").joined(separator: " | "))
            for name in ["_UIHitTestContext", "UIHitTestContext", "_UIHitTestResult"] {
                let kind: AnyClass? = NSClassFromString(name)
                say("\(name): " + names(kind, "", true).joined(separator: " | ") + " CLASS " + names(kind.flatMap { object_getClass($0) }, "", true).joined(separator: " | "))
            }
            var chain: AnyClass? = object_getClass(host.view)
            while let one = chain, one != UIView.self {
                say("\(NSStringFromClass(one).prefix(60)): " + names(one, "", true).filter { let low = $0.lowercased(); return low.contains("hittest") || low.contains("gesture") || low.contains("touch") }.joined(separator: " | "))
                chain = class_getSuperclass(one)
            }
            ear.listen(to: view.window!)
            await play([Glide(from: from, to: CGPoint(x: from.x + 30, y: from.y + 300), start: 0.1, long: 0.8, lift: 0.4)], ear)
            for line in ear.told { say("  " + line) }
            say("app \(UIApplication.shared.applicationState.rawValue), scene \(view.window?.windowScene?.activationState.rawValue ?? -9), key \(view.window?.isKeyWindow == true)")
            say("a finger: liner \(place(.liner))")
            await wait(1)
        }
        await go("thrown down", .liner, by: CGPoint(x: 10, y: 70), long: 0.07, rest: 0, want: "away", film: true)
        await go("thrown down, short", .pen, by: CGPoint(x: -4, y: 34), long: 0.05, rest: 0, want: "away")
        await go("thrown aslant", .laser, by: CGPoint(x: 60, y: 60), long: 0.08, rest: 0, want: "away")
        await go("let go over the page", .note, by: CGPoint(x: 0, y: 250), long: 0.5, rest: 0.3, want: "away", film: true)
        await go("let go just below", .marker, by: CGPoint(x: -20, y: 62), long: 0.4, rest: 0.3, want: "away")
        await go("moved along, a little below", .eraser, by: CGPoint(x: 130, y: 34), long: 0.5, rest: 0.3, want: "middle")
        await go("moved along in a hurry", .shape, by: CGPoint(x: -160, y: 8), long: 0.12, rest: 0, want: "middle")
        await go("below the bar", .ruler, to: at(.belowMiddle), long: 0.5, rest: 0.3, want: "below.middle")
        await go("to the bottom of the page", .text, to: at(.foot), long: 0.6, rest: 0.3, want: "foot 0", film: true)
        await go("thrown from there", .text, by: CGPoint(x: 0, y: -60), long: 0.06, rest: 0, want: "away")
        await go("the way home stays", .home, by: CGPoint(x: 0, y: 200), long: 0.3, rest: 0.2, want: "left 0", film: true)
        await go("thrown up", .pen, by: CGPoint(x: 5, y: -80), long: 0.07, rest: 0, want: "", film: true)
        check(bar().place(of: .pen).map { TopBar.Zone.row.contains($0.zone) } == true, "thrown up, the pen isn't in the bar: \(place(.pen))")
        await go("carried up", .liner, to: at(.pencil), long: 0.5, rest: 0.3, want: "middle")
        await go("the finger is taken away", .brush, by: CGPoint(x: 0, y: 150), long: 0.3, rest: 0.1, want: "away", film: true, cancelled: true)
        await go("and the next one", .page, by: CGPoint(x: 0, y: 70), long: 0.07, rest: 0, want: "away")
        // Two at once, one right after the other.
        var before = bar()
        await play([Glide(from: at(.eraser), to: CGPoint(x: at(.eraser).x, y: at(.eraser).y + 70), start: 0.02, long: 0.06, lift: 0), ])
        await play([Glide(from: at(.share), to: CGPoint(x: at(.share).x, y: at(.share).y + 70), start: 0.02, long: 0.06, lift: 0)])
        await wait(1)
        check(bar().place(of: .eraser) == nil && bar().place(of: .share) == nil, "one after the other: \(place(.eraser)), \(place(.share))")
        say("one after the other: \(place(.eraser)), \(place(.share))")
        // A tap still only marks it.
        before = bar()
        await play([Glide(from: at(.lasso), to: at(.lasso), start: 0.02, long: 0, lift: 0.05)])
        await wait(0.5)
        check(bar() == before, "a tap has moved something")
        var others = [shot()]
        // The bar of whiteboards has other buttons.
        func all<Kind: UIView>(_ kind: Kind.Type, in view: UIView) -> [Kind] { view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? [] + all(kind, in: $0) } }
        let switches = all(UISegmentedControl.self, in: host.view)
        say("\(switches.count) switches with \(switches.map(\.numberOfSegments))")
        if let one = switches.first(where: { $0.numberOfSegments == 3 }) {
            one.selectedSegmentIndex = 1
            one.sendActions(for: .valueChanged)
            kind = .board
            await wait(1)
            others.append(shot())
            await go("on a whiteboard", .all, by: CGPoint(x: 0, y: 260), long: 0.4, rest: 0.2, want: "away")
            others.append(shot())
            check(bar().place(of: .pages) == nil && bar().place(of: .read) == nil, "a button that means nothing there is in it")
        }
        sheet("a tap, whiteboards, and one put away there", others)
        say("arrange: \(wrong) things wrong")
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }
}
