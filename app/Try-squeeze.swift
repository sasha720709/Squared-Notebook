import SwiftUI
import UIKit

extension Try {
    /// A window that is pulled smaller and larger at its corner, a little at every step: does everything come to rest at every
    /// size, or do two sizes chase each other? With one notebook, with two tabs, and with many.
    func squeeze() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), kept = UserDefaults.standard, tabs = Tabs()
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        for key in [Tabs.key, Tabs.lowKey, Tabs.sizeKey, Tabs.homeKey, "tabs.open", TopBar.solidKey, TopBar.glassKey] { kept.removeObject(forKey: key) }
        tabs.begin()
        let books = (0..<6).map { index in
            let book = make(2, down: index % 2 == 1)
            store.update(book) { $0.name = ["Topological sort", "Shortest path", "Lecture 7, eigenvalues and eigenvectors", "אלגברה לינארית", "Optics", "Mechanics"][index] }
            return book
        }
        let way = Walk(), host = UIHostingController(rootView: Books(way: way).environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        // Up to the top of the window, where its own buttons are, as on an iPad.
        let corner = CommandLine.arguments.contains("corner")
        if corner { host.additionalSafeAreaInsets.top = -(view.window?.safeAreaInsets.top ?? 0) }
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        func used() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9 }
        /// How much of the next moments the app is busy.
        func busy(_ long: Double) async -> Double {
            let from = used(), begun = CACurrentMediaTime()
            await wait(long)
            return (used() - from) / (CACurrentMediaTime() - begun)
        }
        func start() -> String {
            func strips(_ view: UIView) -> [StripView] { ((view as? StripView).map { [$0] } ?? []) + view.subviews.flatMap(strips) }
            return strips(host.view).last?.desk.map { "bar \(short($0.bar))" } ?? "no notebook"
        }
        func pull(_ name: String) async {
            var most = 0.0, slow = 0.0, bad: [String] = []
            let whole = view.bounds.size, begun = CACurrentMediaTime()
            say("— \(name)")
            // Smaller at the corner, then larger again.
            let steps = Array(stride(from: 1.0, to: 0.36, by: -0.006)) + Array(stride(from: 0.36, through: 1, by: 0.012))
            for (index, part) in steps.enumerated() {
                let size = CGSize(width: (whole.width * part).rounded(), height: (whole.height * (0.35 + 0.65 * part)).rounded()), from = CACurrentMediaTime()
                if index % 20 == 0 { say("  \(name): \(Int(size.width))x\(Int(size.height))") }
                host.traitOverrides.horizontalSizeClass = size.width < 600 ? .compact : .regular
                host.view.frame.size = size
                host.view.layoutIfNeeded()
                slow = max(slow, CACurrentMediaTime() - from)
                await wait(0.05)
                var share = await busy(0.06)
                if share > 0.5 {
                    // It may still move. What goes on after a second never ends.
                    await wait(1)
                    share = await busy(0.4)
                    if share > 0.3 { bad.append("\(Int(size.width))x\(Int(size.height)) \(Int(share * 100)) %, \(start())") }
                }
                most = max(most, share)
            }
            say("\(name): \(steps.count) sizes in \(short(CACurrentMediaTime() - begun)) s, the slowest took \(Int(slow * 1000)) ms, at rest \(Int(most * 100)) % busy at most")
            check(bad.isEmpty, "\(name): never comes to rest at \(bad.prefix(6).joined(separator: " | "))")
        }
        func go(_ index: Int) { withTransaction(Transaction(animation: nil)) { way.path = [.notebook(books[index])] } }
        go(0)
        await wait(1.5)
        await pull("one notebook")
        go(1)
        await wait(1.5)
        await pull("two tabs")
        for index in 2..<books.count { go(index); await wait(0.5) }
        await wait(1)
        await pull("six tabs")
        kept.set(false, forKey: TopBar.solidKey)
        await wait(1)
        await pull("without a bar")
        kept.removeObject(forKey: TopBar.solidKey)
        kept.set(true, forKey: Tabs.lowKey)
        await wait(1)
        await pull("below the buttons")
        kept.removeObject(forKey: Tabs.lowKey)
        say("squeeze: \(wrong) things wrong")
    }
}
