import SwiftUI
import UIKit

@Observable final class Walk { var path: [Route] = [] }

private struct Books: View {
    @Bindable var way: Walk
    @Environment(Store.self) private var store
    var body: some View {
        NavigationStack(path: Binding { way.path.filter { if case .notebook = $0 { true } else { false } } } set: { way.path = $0 }) {
            Color.desk.navigationDestination(for: Route.self) { route in
                if case .notebook(let id) = route { NotebookView(id: id, path: $way.path).id(id) }
            }
        }
    }
}

extension Try {
    /// The row of the open notebooks: with a bar and without one, above and below the buttons, in narrow windows, and
    /// where it is after another notebook was opened.
    func rowOfTabs() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), kept = UserDefaults.standard, tabs = Tabs()
        kept.set(true, forKey: "welcomed")
        for key in [Tabs.key, Tabs.lowKey, Tabs.sizeKey, Tabs.homeKey, "tabs.open", TopBar.solidKey, TopBar.glassKey] { kept.removeObject(forKey: key) }
        tabs.begin()
        let names = ["Topological sort", "Shortest path", "Syllabus", "Lecture 7, eigenvalues and eigenvectors", "אלגברה לינארית", "Quick note 3", "Optics", "Mechanics", "Statistics"]
        let books = names.map { name in
            let book = make(2, down: false)
            store.update(book) { $0.name = name }
            return book
        }
        let way = Walk()
        var host: UIViewController!
        func put(_ size: CGSize, dark: Bool = false) {
            if host != nil { away() }
            view.overrideUserInterfaceStyle = dark ? .dark : .light
            host = UIHostingController(rootView: Books(way: way).environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading).tint(ColorTheme.now == .classic ? nil : Color.vivid))
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 600 ? .compact : .regular
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
        }
        func away() {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        func shot(_ name: String, _ high: Double = 230) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let size = CGSize(width: host.view.bounds.width, height: high)
            shots.append((name, UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        func go(_ index: Int) { withTransaction(Transaction(animation: nil)) { way.path = [.notebook(books[index])] } }
        func bar() -> Double {
            func strips(_ view: UIView) -> [StripView] { ((view as? StripView).map { [$0] } ?? []) + view.subviews.flatMap(strips) }
            return strips(host.view).last?.desk?.bar ?? -1
        }

        put(CGSize(width: 1000, height: 700))
        go(0)
        await wait(1.2)
        let alone = bar()
        check(tabs.open.count == 1, "\(tabs.open.count) open and not 1")
        shot("one notebook, no tabs", 130)
        go(1)
        await wait(1.2)
        check(tabs.open == [books[0], books[1]], "not the two that were opened")
        check(abs(bar() - alone - 40) < 0.5, "two tabs take \(bar() - alone) and not 40")
        shot("two notebooks", 160)
        for index in 2..<books.count { go(index); await wait(0.4) }
        await wait(1)
        shot("nine, the last one open", 160)
        let far = tabs.offset
        check(far > 100, "the row is at \(far) and not at its end")
        go(7)
        await wait(0.12)
        shot("the one before it, at once", 160)
        await wait(1)
        check(abs(tabs.offset - far) < 1, "the row went from \(far) to \(tabs.offset) without need")
        shot("the one before it, later", 160)
        go(0)
        await wait(1.2)
        check(tabs.offset < 1, "the first one is open and the row is at \(tabs.offset)")
        shot("back to the first", 160)
        let other = Tabs()
        other.begin()
        other.look(store)
        check(other.open.isEmpty, "a second window has the tabs of the first")
        // Closing goes to the next one, and from the last one back.
        check(tabs.close(books[3]) == books[4], "not the next one")
        check(tabs.close(books[8]) == books[7], "not the one before the last")
        store.delete(.notebook(books[6]))
        await wait(0.6)
        check(tabs.open == [0, 1, 2, 4, 5, 7].map { books[$0] }, "a deleted one still has a tab, or another is missing")
        store.update(books[1]) { $0.name = "Dijkstra" }
        await wait(0.6)
        shot("three closed, one renamed", 160)
        go(4)
        await wait(1)
        shot("one in the middle", 160)
        kept.set(false, forKey: Tabs.homeKey)
        await wait(0.6)
        shot("home among the buttons", 160)
        kept.set(true, forKey: Tabs.homeKey)
        kept.set(true, forKey: Tabs.lowKey)
        await wait(0.6)
        shot("below the buttons", 160)
        kept.set(1.2, forKey: Tabs.sizeKey)
        kept.set(false, forKey: Tabs.lowKey)
        await wait(0.6)
        shot("large", 160)
        kept.set(1.0, forKey: Tabs.sizeKey)
        kept.set(1.0, forKey: TopBar.glassKey)
        await wait(0.6)
        shot("as clear as glass", 160)
        kept.removeObject(forKey: TopBar.glassKey)
        kept.set(false, forKey: TopBar.solidKey)
        await wait(0.8)
        shot("without a bar", 170)
        kept.set(true, forKey: Tabs.lowKey)
        await wait(0.6)
        shot("without a bar, below", 170)
        kept.set(true, forKey: TopBar.solidKey)
        kept.set(false, forKey: Tabs.lowKey)
        kept.set(false, forKey: Tabs.key)
        await wait(0.8)
        check(abs(bar() - alone) < 0.5, "switched off, the tabs still take \(bar() - alone)")
        kept.set(true, forKey: Tabs.key)
        for (theme, dark) in [(ColorTheme.classic, true), (.mint, false), (.purple, true), (.cyberpunk, true)] {
            Themes.shared.now = theme
            put(CGSize(width: 1000, height: 700), dark: dark)
            await wait(1.2)
            shot(theme.rawValue + (dark ? ", dark" : ""), 160)
        }
        Themes.shared.now = .classic
        put(CGSize(width: 420, height: 700))
        await wait(1.2)
        shot("a narrow window", 210)
        tabs.closeOthers(books[0])
        await wait(0.8)
        check(abs(tabs.tall(1)) < 0.1, "one is left and the row is still there")
        away()
        let form = UIHostingController(rootView: Form { TabSettings() })
        host = form
        addChild(form)
        form.view.frame = CGRect(x: 0, y: 0, width: 580, height: 390)
        view.addSubview(form.view)
        form.didMove(toParent: self)
        await wait(0.8)
        shot("in Appearance", 390)
        high = true
        say("tabs: \(wrong) things wrong")
    }
}
