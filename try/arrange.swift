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
        for (name, bar) in [("few tools and paper, before the number", saved(few, papered, known: false))] { check(bar.looks(like: .usual), "\(name): not the new bar") }
        // Whatever was kept since then was arranged by somebody, also if it looks like an earlier one.
        for (name, middle, right) in [("all tools and paper", TopBar.tools, papered), ("few tools and paper", few, papered), ("few tools", few, plain)] { check(saved(middle, right)[.middle] == middle && saved(middle, right)[.right] == right, "\(name): changed") }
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
        func at(_ item: BarItem) -> CGPoint { let box = Spots.signs[item] ?? .zero; return CGPoint(x: box.midX, y: box.midY) }
        func at(_ zone: TopBar.Zone) -> CGPoint { let box = Spots.zones[zone.rawValue] ?? .zero; return CGPoint(x: box.midX, y: box.midY) }
        var kind = TopBar.Kind.book, under = "", busy = 0
        func bar() -> TopBar { TopBar(UserDefaults.standard.data(forKey: kind.key) ?? Data(), kind) }
        func place(_ item: BarItem) -> String { bar().place(of: item).map { "\($0.zone.rawValue) \($0.index)" } ?? "away" }
        /// What came of it, and whether all others are where they were.
        func judge(_ name: String, _ item: BarItem, _ want: String, before: TopBar) {
            let now = place(item), others = BarItem.allCases.filter { $0 != item && before.place(of: $0)?.zone != bar().place(of: $0)?.zone }
            check(now.hasPrefix(want), "\(name): \(item.rawValue) is \(now) and not \(want), the finger was on \(under), the app was busy for \(busy) ms")
            check(others.isEmpty, "\(name): \(others.map(\.rawValue)) went too")
            say("\(name): \(item.rawValue) \(now), busy for \(busy) ms")
        }
        /// One finger on the screen: where it goes and how fast, and how long it rests before it leaves.
        func drag(_ from: CGPoint, _ to: CGPoint, long: Double, rest: Double, lost: Bool = false, half: () -> Void = {}) async {
            guard let window = view.window else { return check(false, "no window") }
            func there(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + zero.x, y: point.y + zero.y) }
            let finger = Finger(there(from), window, 0)
            under = finger.touch.view.map { "\(type(of: $0))" } ?? "nothing"
            Finger.send([finger])
            try? await Task.sleep(for: .milliseconds(8))
            let begun = CACurrentMediaTime()
            var halfway = false, before = begun
            busy = 0
            func move(_ time: Double) {
                let part = min(max((time - begun) / max(long, 0.001), 0), 1)
                finger.be(.moved, there(CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)), when: time)
                Finger.send([finger])
            }
            while true {
                let time = CACurrentMediaTime(), end = begun + long
                busy = max(busy, Int((time - before) * 1000) - 8)
                // While the program is busy, a real finger goes on, and the screen notices it.
                for step in stride(from: before + 0.008, to: min(time, end) - 0.004, by: 0.008) { move(step) }
                before = time
                move(min(time, end))
                if time > begun + long * 0.7, !halfway { halfway = true; half() }
                if time >= end { break }
                try? await Task.sleep(for: .milliseconds(8))
            }
            if rest > 0 { try? await Task.sleep(for: .seconds(rest)) }
            // It leaves when it should, however long the program was busy.
            finger.be(lost ? .cancelled : .ended, when: rest > 0 ? nil : begun + long + 0.002)
            Finger.send([finger])
        }
        func go(_ name: String, _ item: BarItem, by: CGPoint = .zero, to: CGPoint? = nil, long: Double, rest: Double, want: String, film: Bool = false, cancelled: Bool = false) async {
            let from = at(item), before = bar(), to = to ?? CGPoint(x: from.x + by.x, y: from.y + by.y)
            var some: [UIImage] = film ? [shot()] : [], times: [Int] = []
            await drag(from, to, long: long, rest: rest, lost: cancelled) { if film { some.append(shot()) } }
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
        // First the bar one starts with, and its editor.
        shots.append(("the editor", shot()))
        check(bar().looks(like: TopBar.usual), "the editor doesn't begin with the usual bar")
        await go("thrown down", .liner, by: CGPoint(x: 10, y: 70), long: 0.07, rest: 0, want: "away", film: true)
        await go("thrown down, short", .pen, by: CGPoint(x: -4, y: 34), long: 0.05, rest: 0, want: "away")
        await go("thrown aslant", .laser, by: CGPoint(x: 60, y: 60), long: 0.08, rest: 0, want: "away")
        await go("let go over the page", .note, by: CGPoint(x: 0, y: 250), long: 0.5, rest: 0.3, want: "away", film: true)
        await go("let go just below", .fountain, by: CGPoint(x: -20, y: 62), long: 0.4, rest: 0.3, want: "away")
        await go("let go over the place below", .marker, to: at(.belowMiddle), long: 0.4, rest: 0.3, want: "below.middle")
        await go("carried back from there", .marker, to: at(.eraser), long: 0.4, rest: 0.3, want: "middle")
        await go("moved along, a little below", .eraser, by: CGPoint(x: 130, y: 34), long: 0.5, rest: 0.3, want: "middle")
        await go("moved along in a hurry", .shape, by: CGPoint(x: -160, y: 8), long: 0.12, rest: 0, want: "middle")
        await go("below the bar", .ruler, to: at(.belowMiddle), long: 0.5, rest: 0.3, want: "below.middle")
        await go("to the bottom of the page", .text, to: at(.foot), long: 0.6, rest: 0.3, want: "foot 0", film: true)
        await go("thrown from there", .text, by: CGPoint(x: 0, y: -60), long: 0.06, rest: 0, want: "away")
        await go("the way home stays", .home, by: CGPoint(x: 0, y: 200), long: 0.3, rest: 0.2, want: "left 0", film: true)
        await go("thrown up", .pen, by: CGPoint(x: 5, y: -80), long: 0.07, rest: 0, want: "middle 0", film: true)
        await go("thrown up, what isn't there at first", .closer, by: CGPoint(x: 5, y: -80), long: 0.07, rest: 0, want: "")
        check(bar().place(of: .closer).map { TopBar.Zone.row.contains($0.zone) } == true, "thrown up, zooming in isn't in the bar: \(place(.closer))")
        // Let go right over the places at the bottom of the page, but still fast.
        await go("away once more", .pen, by: CGPoint(x: 0, y: 200), long: 0.4, rest: 0.3, want: "away")
        await go("thrown up, passes the bottom", .pen, to: at(.foot), long: 0.12, rest: 0, want: "middle 0")
        await go("away again", .pen, by: CGPoint(x: 0, y: 200), long: 0.4, rest: 0.3, want: "away")
        await go("put down at the bottom", .pen, to: at(.foot), long: 0.6, rest: 0.3, want: "foot 0")
        await go("and back into the bar", .pen, to: at(.pencil), long: 0.6, rest: 0.3, want: "middle")
        // One that comes back is as large as the others.
        var smaller = TopBar.usual
        smaller.resize(nil, to: 0.8)
        smaller.move(.laser, to: nil)
        smaller.move(.eraser, to: nil)
        smaller.restore(.eraser, from: TopBar.usual)
        smaller.restore(.laser, from: TopBar.usual)
        check(smaller.size(of: .eraser) == 0.8 && smaller.size(of: .laser) == 0.8, "what comes back has another size: \(smaller.size(of: .eraser) ?? 0)")
        check(smaller[.middle].map(\.item) == TopBar.usual[.middle].map(\.item), "what comes back has another place: \(smaller[.middle].map(\.item.rawValue))")
        await go("carried up", .liner, to: at(.pencil), long: 0.5, rest: 0.3, want: "middle")
        await go("the finger is taken away", .brush, by: CGPoint(x: 0, y: 150), long: 0.3, rest: 0.1, want: "away", film: true, cancelled: true)
        await go("and the next one", .page, by: CGPoint(x: 0, y: 70), long: 0.07, rest: 0, want: "away")
        // Two at once, one right after the other.
        var before = bar()
        await drag(at(.eraser), CGPoint(x: at(.eraser).x, y: at(.eraser).y + 70), long: 0.06, rest: 0)
        await drag(at(.share), CGPoint(x: at(.share).x, y: at(.share).y + 70), long: 0.06, rest: 0)
        await wait(1)
        check(bar().place(of: .eraser) == nil && bar().place(of: .share) == nil, "one after the other: \(place(.eraser)), \(place(.share))")
        say("one after the other: \(place(.eraser)), \(place(.share))")
        // A tap still only marks it.
        before = bar()
        await drag(at(.lasso), at(.lasso), long: 0, rest: 0.05)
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
        if let window = view.window {
            func who(_ view: UIView) -> String {
                let at = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil), found = Finger.under(at, window)
                return found.map { "\(type(of: $0))" } ?? "nothing"
            }
            let some = switches.map(who) + all(UISlider.self, in: host.view).map(who)
            say("a finger on a switch or the slider is heard by \(some)")
            check(!some.contains("Pad"), "the switches don't hear their fingers")
            check(under == "Pad", "a button isn't heard by the pad but by \(under)")
        }
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
        // What is told about it after the update.
        for change in News.updates.joined() { check(UIImage(systemName: change.sign) != nil, "no sign \(change.sign)") }
        let news = UIHostingController(rootView: News(known: News.updates.count - 1))
        news.traitOverrides.activeAppearance = .active
        addChild(news)
        news.view.frame = CGRect(x: 0, y: 0, width: 600, height: 640)
        view.addSubview(news.view)
        news.didMove(toParent: self)
        await wait(1.5)
        shots.append(("what is new", UIGraphicsImageRenderer(size: news.view.bounds.size).image { _ in news.view.drawHierarchy(in: news.view.bounds, afterScreenUpdates: true) }))
        news.willMove(toParent: nil)
        news.view.removeFromSuperview()
        news.removeFromParent()
        say("arrange: \(wrong) things wrong")
    }
}
