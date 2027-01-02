import SwiftUI
import UIKit

/// The home screen beside its menu, in whatever folder it is told.
private struct Swiped: View {
    @Bindable var spot: Spot
    var body: some View {
        FolderView(id: spot.path.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last, path: $spot.path)
    }
    @Observable final class Spot { var path: [Route] = [] }
}

extension Try {
    /// "upward": swipes over the files, and everything that is no such swipe. "upward right": from right to left.
    func upward() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), spot = Swiped.Spot(), home = Home.shared
        let right = CommandLine.arguments.contains("right"), turn = right ? -1.0 : 1
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        home.open = true
        let one = store.addFolder("Semester 1", in: nil), two = store.addFolder("Optics", in: one.id), three = store.addFolder("Exercises", in: two.id)
        for index in 0..<24 {
            let book = make(2, down: false)
            store.update(book) { ($0.name, $0.folder) = ("Sheet \(index + 1)", index < 20 ? three.id : two.id) }
        }
        let host = UIHostingController(rootView: AnyView(NavigationStack { Swiped(spot: spot) }.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Tabs()).environment(Talk()).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
        host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(1.5)
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        func here() -> String { spot.path.last.map { if case .folder(let id) = $0 { store.folder(id)?.name ?? "?" } else { "a notebook" } } ?? "Main" }
        func lifts(_ view: UIView) -> [UILongPressGestureRecognizer] {
            (view.gestureRecognizers ?? []).filter { "\(type(of: $0))".contains("DragLift") }.compactMap { $0 as? UILongPressGestureRecognizer } + view.subviews.flatMap(lifts)
        }
        var seen: Set<String> = []
        let wide = view.bounds.width, ear = Ear()
        ear.close = true
        /// Places count from the side of the menu.
        func go(_ name: String, from: CGPoint, by: CGPoint, long: Double = 0.25, rest: Double = 0.03, lift: Double = 0.02, in folder: UUID? = three.id, want: String, picture: Bool = false) async {
            spot.path = Route.to(folder, in: store)
            await wait(0.7)
            let began = here()
            func at(_ point: CGPoint) -> CGPoint { CGPoint(x: right ? wide - point.x : point.x, y: point.y) }
            // A Mac lifts a tile at once, an iPad only when it is held.
            for lift in lifts(host.view) {
                if seen.insert("\(lift.minimumPressDuration)").inserted { say("    a tile is lifted after \(lift.minimumPressDuration) s") }
                if CommandLine.arguments.contains("held") { lift.minimumPressDuration = 0.5 }
            }
            ear.told = []
            ear.listen(to: host.view)
            var shown = false
            await play([Glide(from: at(from), to: at(CGPoint(x: from.x + by.x, y: from.y + by.y)), start: rest, long: long, lift: lift)], ear, steady: true) { now in
                if picture, !shown, now > rest + long * 0.98 { shown = true; shot(name) }
            }
            // It rests for half a second before it goes there, and on a busy Mac that takes a little longer.
            await wait(want == began ? 1.1 : 0.6)
            var late = 0
            while here() != want, late < 24 {
                late += 1
                await wait(0.05)
            }
            let now = here()
            say("\(name): in \(now)\(late > 0 && now == want ? ", \(late * 50) ms later" : "")")
            check(now == want, "\(name): in \(now) and not in \(want)")
            if now != want || name.contains("held") || name.contains("further") { for line in ear.told { say("    " + line) } }
        }
        // Only short and quick ones, many times: whether each is understood, and how fast it was to the app.
        if CommandLine.arguments.contains("quick") {
            var missed = 0
            ear.close = true
            for round in 0..<24 {
                let opens = round % 2 == 0
                if home.open == opens { home.toggle(false) }
                await wait(0.7)
                await go("\(opens ? "in" : "out") \(round / 2 + 1), quick", from: CGPoint(x: opens ? 200 : 700, y: 480), by: CGPoint(x: opens ? 80 : -80, y: 3), long: 0.08, lift: 0, in: nil, want: "Main")
                if home.open != opens { missed += 1 }
                say("    \(home.open == opens ? "understood" : "MISSED"): " + ear.told.filter { $0.contains(" way ") || $0.contains(" after ") }.joined(separator: "; "))
            }
            return say("quick: \(missed) of 24 missed")
        }
        let start = CGPoint(x: 420, y: 480)
        await go("a swipe", from: start, by: CGPoint(x: 260, y: 10), want: "Optics", picture: true)
        await go("one folder further up", from: start, by: CGPoint(x: 260, y: -10), in: two.id, want: "Semester 1")
        await go("from the topmost folder", from: start, by: CGPoint(x: 260, y: 0), in: one.id, want: "Main")
        await go("on the main page", from: start, by: CGPoint(x: 260, y: 0), in: nil, want: "Main")
        await go("a quick short one", from: start, by: CGPoint(x: 80, y: 4), long: 0.08, lift: 0, want: "Optics")
        await go("a slow short one", from: start, by: CGPoint(x: 70, y: 0), long: 0.6, lift: 0.3, want: "Exercises", picture: true)
        shot("after the slow short one")
        await go("the other way", from: CGPoint(x: 700, y: 480), by: CGPoint(x: -260, y: 0), want: "Exercises")
        check(!home.open, "the other way in a folder: the menu is still open")
        if !home.open { home.toggle(false) }
        await go("scrolling", from: start, by: CGPoint(x: 10, y: -260), want: "Exercises")
        await go("scrolling at a slant", from: start, by: CGPoint(x: 150, y: -220), want: "Exercises")
        await go("held first", from: start, by: CGPoint(x: 260, y: 0), rest: 0.7, want: "Exercises")
        await go("over the menu", from: CGPoint(x: 60, y: 600), by: CGPoint(x: 180, y: 0), want: "Exercises")
        home.toggle(false)
        await wait(1)
        await go("with the menu closed", from: CGPoint(x: 200, y: 480), by: CGPoint(x: 260, y: 0), want: "Optics", picture: true)
        home.toggle(false)
        // On the main page it pulls the menu in, and nothing else opens it.
        await wait(0.8)
        func menu(_ name: String, from: CGPoint = CGPoint(x: 200, y: 480), by: CGPoint, long: Double = 0.25, rest: Double = 0.03, lift: Double = 0.02, in folder: UUID? = nil, closed: Bool = true, want: Bool, picture: Bool = false) async {
            if home.open == closed { home.toggle(false) }
            await wait(0.7)
            await go(name, from: from, by: by, long: long, rest: rest, lift: lift, in: folder, want: folder == nil || !want && by.x < 100 ? (folder == nil ? "Main" : "Exercises") : "Optics", picture: picture)
            say("    the menu is \(home.open ? "open" : "closed"), pulled \(home.pull.map { short($0) } ?? "not at all")")
            check(home.open == want && home.pull == nil, "\(name): the menu is \(home.open ? "open" : "closed"), pulled \(home.pull ?? -1)")
        }
        await menu("menu, a swipe", by: CGPoint(x: 260, y: 10), want: true, picture: true)
        shot("menu, afterwards")
        await menu("menu, half way", by: CGPoint(x: 150, y: 0), long: 0.5, want: true, picture: true)
        await menu("menu, a quick short one", by: CGPoint(x: 80, y: 4), long: 0.08, lift: 0, want: true)
        await menu("menu, a slow short one", by: CGPoint(x: 70, y: 0), long: 0.6, lift: 0.3, want: false, picture: true)
        await menu("menu, the other way", from: CGPoint(x: 600, y: 480), by: CGPoint(x: -260, y: 0), want: false)
        await menu("menu, scrolling", by: CGPoint(x: 10, y: -260), want: false)
        await menu("menu, held first", by: CGPoint(x: 260, y: 0), rest: 0.7, want: false)
        await menu("menu, open already", from: start, by: CGPoint(x: 260, y: 0), closed: false, want: true)
        let far = CGPoint(x: 700, y: 480), row = CGPoint(x: 240, y: 172)
        await menu("closing, over the files", from: far, by: CGPoint(x: -260, y: 5), closed: false, want: false, picture: true)
        await menu("closing, over the menu", from: CGPoint(x: 240, y: 620), by: CGPoint(x: -200, y: 5), closed: false, want: false, picture: true)
        let folded = home.foldersOpen
        await menu("closing, from a row of the menu", from: CGPoint(x: row.x, y: 264), by: CGPoint(x: -200, y: 0), closed: false, want: false)
        check(home.foldersOpen == folded, "the row under the swipe was tapped")
        await menu("closing, a quick short one", from: far, by: CGPoint(x: -80, y: 3), long: 0.08, lift: 0, closed: false, want: false)
        await menu("closing, a slow short one", from: far, by: CGPoint(x: -70, y: 0), long: 0.6, lift: 0.3, closed: false, want: true, picture: true)
        await menu("closing, scrolling", from: far, by: CGPoint(x: -10, y: -260), closed: false, want: true)
        await menu("closing, held first", from: far, by: CGPoint(x: -260, y: 0), rest: 0.7, closed: false, want: true)
        await menu("closing, over the menu to the right", from: CGPoint(x: 40, y: 620), by: CGPoint(x: 200, y: 0), closed: false, want: true)
        await menu("menu closed, in a folder", by: CGPoint(x: 260, y: 0), in: three.id, want: false)
        if !home.open { home.toggle(false) }
        // Three in a row, as somebody does who wants to get to the main page.
        spot.path = Route.to(three.id, in: store)
        await wait(1)
        for _ in 0..<3 {
            let x = right ? wide - start.x : start.x
            await play([Glide(from: CGPoint(x: x, y: start.y), to: CGPoint(x: x + turn * 240, y: start.y), start: 0.02, long: 0.15)], steady: true)
            await wait(0.15)
        }
        await wait(0.6)
        say("three in a row: in \(here())")
        check(here() == "Main", "three in a row: in \(here())")
        say("upward: \(wrong) things wrong")
    }
}
