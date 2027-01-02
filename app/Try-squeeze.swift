import SwiftUI
import UIKit

/// What `ways.py` makes the header of a notebook tell: every time it measures itself, and every time it is drawn.
@MainActor enum Beat {
    static var tops: [Double] = [], drawn = 0, last: [String] = [], told = 0
    /// How far down the played buttons of a window end, and how wide they are.
    static var tall = 0.0, wide = 70.0
    /// The header was drawn again and again without a break. From then on it measures nothing, so that this ends.
    static var stuck = false
    static func again() { (tops, drawn, last, stuck) = ([], 0, [], false) }

    static func note(_ start: Double, _ room: Double, _ stacked: Bool, _ fit: Double) {
        // Other checks in the same run draw as often as they like.
        guard CommandLine.arguments.contains("squeeze") else { return }
        drawn += 1
        last = last.suffix(5) + ["\(start) of \(room)\(stacked ? " two rows" : "") x \(fit), row at \(tops.last.map { "\($0)" } ?? "?")"]
        if drawn == 60 {
            stuck = true
            told += 1
            if told <= 2 { for one in last { say("    " + one) } }
        }
        if drawn == 300 {
            say("  and it still goes on, whatever is measured")
            exit(3)
        }
    }
}

/// The buttons of an iPad's window, played: what begins above their end goes beside them, as iPadOS does it.
struct Played: ViewModifier {
    let tall: Double
    let wide: Double
    @State private var top = 1000.0
    func body(content: Content) -> some View {
        content.padding(.leading, top < tall ? wide : 0)
            .onGeometryChange(for: Double.self) { $0.frame(in: .named("notebook")).minY } action: { if !Beat.stuck { top = $0 }; Beat.tops.append($0) }
    }
}

extension Try {
    /// A window that is pulled to every width: does the header come to rest, or do two sizes in it chase each other?
    /// `squeeze`: with played buttons of the window, which end at different heights. `squeeze corner`: as this Mac does it.
    func squeeze() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), kept = UserDefaults.standard, tabs = Tabs()
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        for key in [Tabs.key, Tabs.lowKey, Tabs.sizeKey, Tabs.homeKey, "tabs.open", TopBar.key, TopBar.solidKey, TopBar.glassKey] { kept.removeObject(forKey: key) }
        tabs.begin()
        let books = (0..<2).map { index in
            let book = make(1, down: false)
            store.update(book) { $0.name = ["Topological sort", "Shortest path"][index] }
            return book
        }
        let way = Walk(), host = UIHostingController(rootView: Books(way: way).environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        // Up to the top of the window, where its own buttons are.
        let corner = CommandLine.arguments.contains("corner")
        if corner { host.additionalSafeAreaInsets.top = -(view.window?.safeAreaInsets.top ?? 0) }
        addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 1180, height: 820)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        var at = 0, loops = 0
        func go(_ index: Int) {
            at = index
            withTransaction(Transaction(animation: nil)) { way.path = [.notebook(books[index])] }
        }
        func pull(_ width: Double) {
            host.traitOverrides.horizontalSizeClass = width < 600 ? .compact : .regular
            host.view.frame.size = CGSize(width: width, height: 700)
            host.view.layoutIfNeeded()
        }
        /// Begins anew where there is room, because what was measured last was not kept.
        func anew() async {
            Beat.again()
            pull(1180)
            let back = at
            way.path = []
            await wait(0.2)
            go(back)
            await wait(0.4)
            Beat.again()
        }
        func look(_ name: String, _ widths: [Double], each: () -> Void = {}) async {
            var bad: [Double] = [], most = 0, blind = 0
            let begun = CACurrentMediaTime()
            Beat.told = 0
            for width in widths {
                Beat.again()
                pull(width)
                await wait(0.01)
                if Beat.stuck { bad.append(width); await anew() } else { most = max(most, Beat.drawn) }
                // Every other whole width draws it anew. If it wasn't, the notebook isn't there.
                if Beat.drawn == 0, width != widths.first, width == width.rounded() { blind += 1 }
            }
            loops += bad.count
            say("\(name): \(widths.count) widths in \(short(CACurrentMediaTime() - begun)) s, drawn at most \(most) times")
            check(blind < widths.count / 4, "\(name): not drawn at \(blind) widths, the notebook isn't open")
            check(bad.isEmpty, "\(name): never comes to rest at \(bad.map { $0 == $0.rounded() ? "\(Int($0))" : "\($0)" }.joined(separator: ", "))")
        }
        func every(_ from: Double, _ to: Double, _ step: Double = 1) -> [Double] { Array(stride(from: from, through: to, by: -step)) }
        /// The windows of all iPads, whole and beside another app.
        let real: [Double] = [1376, 1366, 1210, 1194, 1180, 1133, 1112, 1080, 1032, 1024, 981.5, 834, 820, 810, 782, 768, 744, 694, 678, 639, 590, 561, 551.5, 507, 438, 375, 320]
        // The layouts that people know from other apps, with one and with two notebooks open.
        if CommandLine.arguments.contains("layouts") {
            for layout in [Familiar.rows, .floating] {
                for (key, value) in layout.values { kept.set(value, forKey: key) }
                Beat.tall = 0
                go(0)
                await wait(1.2)
                await look("\(layout), one notebook", every(900, 740, 2) + real)
                go(1)
                await wait(1.2)
                Beat.tall = 44
                await look("\(layout), two notebooks, beside the window's buttons", every(930, 780, 2) + every(520, 320, 4) + real)
                for key in Familiar.keys { kept.removeObject(forKey: key) }
            }
            return say("squeeze: \(wrong) things wrong, \(loops) widths without rest")
        }
        go(0)
        await wait(1.2)
        await look("one notebook", every(900, 760) + real)
        if !corner {
            Beat.tall = 44
            await look("one notebook, beside the window's buttons", every(980, 800) + real)
        }
        go(1)
        await wait(1.2)
        Beat.tall = 0
        await look("two tabs", every(880, 720) + real)
        if !corner {
            for tall in [42.6, 43.4, 44, 46, 50, 56] {
                Beat.tall = tall
                await look("two tabs, window's buttons to \(tall)", every(930, 780) + every(400, 320))
            }
            (Beat.tall, Beat.wide) = (44, 82.0 + 1 / 3)
            await look("two tabs, a third of a point", every(930, 780, 0.5) + every(400, 320))
            Beat.wide = 70
        }
        // Whatever somebody has put into the bar, and however large: it has to come to rest on every iPad.
        for size in [0.7, 0.85, 1.1, 1.3, 1.6] {
            for count in [4, 9, 13, 18] {
                var bar = TopBar.usual
                let more = BarItem.allCases.filter { bar.place(of: $0) == nil }
                bar[.middle] = Array((bar[.middle] + more.map { TopBar.Piece(item: $0) }).prefix(count))
                bar.resize(nil, to: size)
                kept.set(bar.data, forKey: TopBar.key)
                Beat.tall = 0
                await look("a bar of \(count) x \(size)", real + (corner ? [] : [903, 877.5, 733, 651]))
            }
        }
        kept.removeObject(forKey: TopBar.key)
        kept.set(false, forKey: TopBar.solidKey)
        Beat.tall = 44
        await look("without a bar", every(1100, 320, 3) + real)
        kept.removeObject(forKey: TopBar.solidKey)
        say("squeeze: \(wrong) things wrong, \(loops) widths without rest")
    }
}
