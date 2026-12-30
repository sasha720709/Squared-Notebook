import SwiftUI
import UIKit

/// What `ways.py` makes the header of a notebook tell: every time it measures itself, and every time it is drawn.
@MainActor enum Beat {
    static var starts: [Double] = [], rooms: [Double] = [], tops: [Double] = [], drawn = 0, last: [String] = []
    /// How far down the played buttons of a window end, and how wide they are.
    static var tall = 0.0
    static let wide = 70.0
    /// The header was drawn again and again without a break. From then on it measures nothing, so that this ends.
    static var stuck = false
    static func again() { (starts, rooms, tops, drawn, last, stuck) = ([], [], [], 0, [], false) }

    static func note(_ start: Double, _ room: Double, _ stacked: Bool, _ fit: Double, _ tabs: Double) {
        drawn += 1
        last = last.suffix(11) + ["\(short(start)) of \(short(room))\(stacked ? " two rows" : "") x \(String(format: "%.3f", fit)), row at \(tops.last.map(short) ?? "?")"]
        if drawn == 150 {
            stuck = true
            say("  drawn 150 times without a break:")
            for one in last { say("    " + one) }
        }
        if drawn == 450 {
            say("  and it still goes on, whatever is measured")
            exit(3)
        }
    }
}

/// The buttons of an iPad's window, played: what begins above their end goes beside them, as iPadOS does it.
struct Played: ViewModifier {
    let tall: Double
    @State private var top = 1000.0
    func body(content: Content) -> some View {
        content.padding(.leading, top < tall ? Beat.wide : 0)
            .onGeometryChange(for: Double.self) { $0.frame(in: .named("notebook")).minY } action: { if !Beat.stuck { top = $0 }; Beat.tops.append($0) }
    }
}

extension Try {
    /// A window that is pulled smaller in one go: does the header come to rest, or do two sizes in it chase each other?
    /// `squeeze`: with played buttons of the window, which end at different heights. `squeeze corner`: with those of this Mac.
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
        var at = 0
        func go(_ index: Int) {
            at = index
            withTransaction(Transaction(animation: nil)) { way.path = [.notebook(books[index])] }
        }
        func pull(_ width: Double) {
            host.traitOverrides.horizontalSizeClass = width < 600 ? .compact : .regular
            host.view.frame.size = CGSize(width: width, height: 700)
            host.view.layoutIfNeeded()
        }
        var took: [String] = []
        /// Pulls to this width, gives it time, and says whether it came to rest, and where the row begins then.
        func rest(_ width: Double) async -> (bad: String?, start: Double) {
            Beat.again()
            let begun = CACurrentMediaTime()
            pull(width)
            took.append("\(Beat.drawn) in \(Int((CACurrentMediaTime() - begun) * 1000))")
            await wait(0.4)
            if Beat.stuck {
                let start = Beat.starts.last ?? -1
                // Begins anew where there is room, because what was measured last was not kept.
                Beat.again()
                pull(1180)
                let back = at
                way.path = []
                await wait(0.3)
                go(back)
                await wait(0.6)
                return ("\(Int(width))", start)
            }
            var start = Beat.starts.last ?? -1
            Beat.again()
            await wait(0.3)
            if !Beat.starts.isEmpty || Beat.drawn > 0 {
                // It may still be on its way. What goes on after this never ends.
                await wait(1)
                Beat.again()
                await wait(1)
            }
            start = Beat.starts.last ?? start
            return (Beat.starts.count > 1 || Beat.drawn > 3 ? "\(Int(width)) slowly, \(Beat.drawn) times" : nil, start)
        }
        func look(_ name: String, _ widths: [Double]) async {
            var bad: [String] = [], starts: Set<Int> = []
            let begun = CACurrentMediaTime()
            say("— \(name)")
            took = []
            for width in widths {
                let now = await rest(width)
                if now.start >= 0 { starts.insert(Int(now.start)) }
                if let one = now.bad { bad.append(one) }
            }
            say("\(name): \(widths.count) widths in \(short(CACurrentMediaTime() - begun)) s, the row begins at \(starts.sorted().map(String.init).joined(separator: ", "))")
            say("  drawn, in ms: \(took.joined(separator: ", "))")
            check(bad.isEmpty, "\(name): never comes to rest at \(bad.joined(separator: ", "))")
        }
        let some: [Double] = [1000, 838, 826, 814, 806, 798, 790, 700, 423, 352, 340, 328]
        go(0)
        await wait(1.2)
        Beat.tall = 44
        await look("one notebook, to 44", [838, 798, 340])
        go(1)
        await wait(1.2)
        for tall in corner ? [0.0] : [0, 42.6, 43.4, 44, 46, 50, 56] {
            Beat.tall = tall
            await look("two tabs, to \(short(tall))", some)
        }
        kept.set(false, forKey: Tabs.homeKey)
        Beat.tall = 44
        await look("home in the bar, to 44", [874, 856, 846, 838, 830, 822, 365, 340])
        kept.removeObject(forKey: Tabs.homeKey)
        kept.set(false, forKey: TopBar.solidKey)
        await look("without a bar, to 44", some)
        kept.removeObject(forKey: TopBar.solidKey)
        say("squeeze: \(wrong) things wrong")
    }
}
