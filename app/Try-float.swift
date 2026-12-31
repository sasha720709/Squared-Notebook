import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// Buttons without a bar: where a page begins under them, whether its first line can be pulled clear of them, and the
    /// bar that the tabs have then.
    func floats() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), kept = UserDefaults.standard, tabs = Tabs()
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        for key in [Tabs.key, Tabs.lowKey, Tabs.sizeKey, Tabs.homeKey, "tabs.open", TopBar.key, TopBar.glassKey] { kept.removeObject(forKey: key) }
        kept.set(false, forKey: TopBar.solidKey)
        tabs.begin()
        let books = [make(3, down: false), make(3, down: true), make(2, down: false, wide: [0, 1]), make(2, down: true, wide: [0, 1])]
        for (book, name) in zip(books, ["Shortest path", "DFS", "Slides", "Slides, downwards"]) { store.update(book) { $0.name = name } }
        let way = Walk()
        let host = UIHostingController(rootView: Books(way: way).environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        /// A window with a status bar.
        func size(_ wide: Double, _ high: Double) {
            host.view.frame = CGRect(x: 0, y: 0, width: wide, height: high)
            host.additionalSafeAreaInsets.top = 0
            host.view.layoutIfNeeded()
            host.additionalSafeAreaInsets.top = 24 - host.view.safeAreaInsets.top
            host.view.layoutIfNeeded()
        }
        func strips(_ view: UIView) -> [StripView] { ((view as? StripView).map { [$0] } ?? []) + view.subviews.flatMap(strips) }
        var strip: StripView { strips(host.view).last! }
        var page: PageView { strip.page! }
        /// How high the status bar is for the pages.
        var top: Double { strip.safeAreaInsets.top }
        var head: Double { top + strip.desk!.bar }
        var begins: Double { page.whole(in: host.view).minY }
        func go(_ index: Int) async { withTransaction(Transaction(animation: nil)) { way.path = [.notebook(books[index])] }; await wait(1.4) }
        func shot(_ name: String, _ high: Double = 260) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: host.view.bounds.width, height: high), format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        func at(_ name: String, _ place: Double) { check(abs(begins - place) < 1, "\(name): the page begins at \(short(begins)) and not at \(short(place)), the buttons end at \(short(head))") }
        /// As far down as it goes.
        func pull() { page.canvas.setContentOffset(CGPoint(x: page.canvas.contentOffset.x, y: -page.canvas.contentInset.top), animated: false) }
        /// A swing that would end above where a page begins.
        func swing(from: Double) -> Double {
            let canvas = page.canvas, first = canvas.contentOffset
            canvas.contentOffset.y = first.y + from
            page.scrollViewWillBeginDragging(canvas)
            canvas.contentOffset.y = first.y + from / 2
            var target = CGPoint(x: first.x, y: -canvas.contentInset.top)
            withUnsafeMutablePointer(to: &target) { page.scrollViewWillEndDragging(canvas, withVelocity: CGPoint(x: 0, y: -2), targetContentOffset: $0) }
            page.scrollViewDidEndDecelerating(canvas)
            canvas.contentOffset = first
            return target.y - first.y
        }
        size(1000, 700)
        for index in 0..<2 {
            let name = index == 0 ? "sideways" : "downwards", first = index == 0 ? 0 : top + 45
            await go(index)
            say("\(name): the page begins at \(short(begins)), the buttons end at \(short(head)), \(tabs.open.count) open")
            at(name + ", opened", first)
            shot(name + ", opened")
            check(abs(swing(from: 300)) < 1, "\(name): a swing back ends \(short(swing(from: 300))) from where it begins")
            check(swing(from: 0) < -20, "\(name): from where it begins it can't be pulled further")
            pull()
            await wait(0.3)
            at(name + ", pulled down", head)
            shot(name + ", pulled down")
            strip.go(to: 1)
            await wait(1)
            at(name + ", the next page", first)
            strip.go(to: 0)
            await wait(1)
            // Beside each other, the first page is as it was left.
            at(name + ", back again", index == 0 ? head : first)
            page.canvas.contentOffset.y += begins - first
            await wait(0.2)
            at(name + ", pushed back", first)
            // With a bar it begins below it, and without one behind the buttons again.
            kept.set(true, forKey: TopBar.solidKey)
            await wait(0.8)
            at(name + ", with a bar", head)
            shot(name + ", with a bar")
            kept.set(false, forKey: TopBar.solidKey)
            await wait(0.8)
            at(name + ", without it again", first)
            strip.desk!.toggleStill()
            await wait(0.8)
            at(name + ", only read", 0)
            strip.desk!.toggleStill()
            await wait(0.8)
            at(name + ", no longer", first)
            page.canvas.contentOffset.y += 230
            await wait(0.2)
            let left = begins
            size(1000, 640)
            await wait(0.5)
            size(1000, 700)
            await wait(0.5)
            at(name + ", after the window was lower", left)
        }
        // Back in the first, which was left further down, and has a bar of tabs above it now.
        await go(0)
        check(begins < -100, "a notebook doesn't come back as it was left, but at \(short(begins))")
        await go(1)
        check(begins < -100, "the second doesn't come back as it was left, but at \(short(begins))")
        shot("scrolled")
        for index in 2..<4 {
            await go(index)
            let whole = page.whole(in: host.view)
            say("slides: \(short(whole.minY)) to \(short(whole.maxY)) of 700, the buttons end at \(short(head))")
            at("slides", top + 45)
        }
        // Where a whole page has room below the buttons, it stays in the middle of that room.
        size(700, 900)
        await wait(1)
        for index in 2..<4 {
            await go(index)
            let whole = page.whole(in: host.view), room = 900 - head
            if index == 2 { at("a slide in a high window", head + (room - whole.height) / 2) }
            if index == 2 { shot("a slide in a high window", 760) }
        }
        // From the middle of a high window into a low one, open and opened again.
        await go(2)
        size(1000, 700)
        await wait(0.6)
        at("a slide, the window is low again", top + 45)
        size(700, 900)
        await wait(0.6)
        await go(3)
        page.zoom(by: 0.1)
        await wait(1.2)
        say("two slides from far away begin at \(short(begins)), the buttons end at \(short(head))")
        size(1000, 700)
        await wait(0.6)
        say("and in a low window at \(short(begins)), zoom \(strip.desk!.zoom)")
        size(700, 900)
        await go(2)
        await go(0)
        size(1000, 700)
        await go(2)
        at("a slide left in a high window and opened in a low one", top + 45)
        size(420, 700)
        await go(1)
        shot("a narrow window", 260)
        size(1000, 700)
        kept.set(true, forKey: Tabs.lowKey)
        for (theme, dark) in [(ColorTheme.purple, false), (.classic, true)] {
            Themes.shared.now = theme
            host.view.overrideUserInterfaceStyle = dark ? .dark : .light
            if theme == .purple {
                // As Sasha saw it: one notebook, and then three.
                for book in books { tabs.close(book) }
                let new = ["Shortest path", "DFS", "Topological sort"].map { name in
                    let book = make(1, down: false)
                    store.update(book) { $0.name = name }
                    return book
                }
                for book in new {
                    withTransaction(Transaction(animation: nil)) { way.path = [.notebook(book)] }
                    await wait(1.4)
                    if tabs.open.count == 1 { shot("purple, one notebook", 300) }
                }
            } else { await go(2); at("dark", top + 45) }
            shot(theme.rawValue + (dark ? ", dark" : ""))
        }
        // White paper in the dark look, with nothing else at the top: the clock lies on it.
        for book in tabs.open { tabs.close(book) }
        let alone = make(1, down: false)
        store.update(alone) { $0.name = "Alone" }
        withTransaction(Transaction(animation: nil)) { way.path = [.notebook(alone)] }
        await wait(1.4)
        at("dark, one notebook", 0)
        shot("dark, one notebook", 200)
        Themes.shared.now = .classic
        kept.removeObject(forKey: TopBar.solidKey)
        kept.removeObject(forKey: Tabs.lowKey)
        high = true
        say("float: \(wrong) things wrong")
    }
}
