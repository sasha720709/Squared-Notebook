import SwiftUI
import UIKit

/// What `ways.py` makes the header of a notebook tell: every time it measures itself, and every time it is drawn.
@MainActor enum Beat {
    static var starts: [Double] = [], rooms: [Double] = [], drawn = 0
    /// How far down the played buttons of a window end, and how wide they are.
    static var tall = 0.0
    static let wide = 70.0
    static func again() { (starts, rooms, drawn) = ([], [], 0) }
}

/// The buttons of an iPad's window, played: what begins above their end goes beside them, as iPadOS does it.
struct Played: ViewModifier {
    @State private var top = 1000.0
    func body(content: Content) -> some View {
        content.padding(.leading, top < Beat.tall ? Beat.wide : 0)
            .onGeometryChange(for: Double.self) { $0.frame(in: .named("notebook")).minY } action: { top = $0 }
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
        func pull(_ width: Double) {
            host.traitOverrides.horizontalSizeClass = width < 600 ? .compact : .regular
            host.view.frame.size = CGSize(width: width, height: 700)
            host.view.layoutIfNeeded()
        }
        /// Pulls to this width, gives it time, and counts what still moves after that.
        func rest(_ width: Double) async -> (moving: Int, drawn: Int, start: Double) {
            Beat.again()
            pull(width)
            await wait(0.5)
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
            return (Beat.starts.count, Beat.drawn, start)
        }
        func look(_ name: String, _ widths: [Double]) async {
            var bad: [String] = [], starts: Set<Int> = []
            let begun = CACurrentMediaTime()
            for width in widths {
                let now = await rest(width)
                starts.insert(Int(now.start))
                if now.moving > 1 || now.drawn > 3 { bad.append("\(Int(width)) (\(now.moving) places, \(now.drawn) times drawn)") }
            }
            say("\(name): \(widths.count) widths in \(short(CACurrentMediaTime() - begun)) s, the row begins at \(starts.sorted().map(String.init).joined(separator: ", "))")
            check(bad.isEmpty, "\(name): never comes to rest at \(bad.joined(separator: " | "))")
        }
        func go(_ index: Int) { withTransaction(Transaction(animation: nil)) { way.path = [.notebook(books[index])] } }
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
