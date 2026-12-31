import SwiftUI
import UIKit

/// What the check sees of the files over a notebook (ways.py).
@MainActor enum Spy {
    static var open: [Route] = []
    static var drawer: Drawer?
    static var path: Binding<[Route]>?
}

/// Notes how long every picture takes.
private final class Beats: NSObject {
    var gaps: [Double] = []
    private var last = 0.0
    private var link: CADisplayLink?
    func start() { link = CADisplayLink(target: self, selector: #selector(step)); link?.add(to: .main, forMode: .common) }
    func stop() { link?.invalidate() }
    @objc private func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if last > 0 { gaps.append((now - last) * 1000) }
        last = now
    }
}

extension Try {
    /// "drawer": the files over an open notebook, pulled with a finger. "drawer right -AppleLanguages (he)": from the right.
    func drawer() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        let right = CommandLine.arguments.contains("right"), turn = right ? -1.0 : 1
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let term = store.addFolder("Semester 1", in: nil), deep = store.addFolder("Optics", in: term.id)
        var books: [String: UUID] = [:]
        for (name, folder, down) in [("Sideways", term.id, false), ("Downwards", term.id, true), ("Waves", deep.id, false), ("Mechanics", nil, false), ("Statistics", nil, false)] as [(String, UUID?, Bool)] {
            let book = make(4, down: down)
            store.update(book) { ($0.name, $0.folder) = (name, folder) }
            store.touch(book)
            books[name] = book
        }
        let board = store.add("Board", in: term.id, board: true).id
        for index in 0..<14 { let book = make(1, down: false); store.update(book) { ($0.name, $0.folder) = ("Sheet \(index + 1)", term.id) } }
        let ear = Ear(), wide = view.bounds.width
        var host: UIViewController?
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }
        func put(_ book: UUID) async {
            if let host {
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            Spy.open = [.notebook(book)]
            let new = UIHostingController(rootView: AnyView(LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            new.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
            new.traitOverrides.activeAppearance = .active
            new.traitOverrides.horizontalSizeClass = .regular
            addChild(new)
            new.view.frame = view.bounds
            view.addSubview(new.view)
            new.didMove(toParent: self)
            host = new
            await wait(1.6)
            check(Desk.opened.last?.notebook == book, "the notebook isn't open")
        }
        var strip: StripView? { Desk.opened.last?.strip }
        /// Places count from the side of the menu.
        func swipe(_ from: CGPoint, _ by: CGPoint, long: Double = 0.25, lift: Double = 0.02, during: (() -> Void)? = nil) async {
            func at(_ point: CGPoint) -> CGPoint { CGPoint(x: right ? wide - point.x : point.x, y: point.y) }
            // On a Mac a file is lifted as soon as the pointer moves, on an iPad only after a rest.
            func still(_ one: UIView) {
                for gesture in one.gestureRecognizers ?? [] where "\(type(of: gesture))".contains("DragLift") { gesture.isEnabled = false }
                one.subviews.forEach(still)
            }
            still(view)
            ear.told = []
            ear.listen(to: view)
            var done = false
            await play([Glide(from: at(from), to: at(CGPoint(x: from.x + by.x, y: from.y + by.y)), start: 0.03, long: long, lift: lift)], ear) { now in
                if !done, now > 0.03 + long * 0.55 { done = true; during?() }
            }
            await wait(0.8)
        }
        func see(_ name: String, _ want: Double) {
            let goal = Spy.drawer?.goal ?? -1, at = Spy.drawer?.at ?? -1
            say("\(name): \(["away", "the files", "the folders"][max(0, Int(goal))]), page \(strip?.at ?? -1)")
            check(goal == want && at == want, "\(name): at \(at), goal \(goal), and not \(want)")
            if goal != want { for line in ear.told { say("    " + line) } }
            check((Spy.drawer?.there == true) == (goal > 0), "\(name): there \(Spy.drawer?.there == true) at \(goal)")
        }
        let middle = CGPoint(x: 420, y: 520), in260 = CGPoint(x: 260, y: 8)
        say("window \(view.bounds.size)")

        say("— pages side by side")
        await put(books["Sideways"]!)
        await swipe(middle, in260)
        see("over the page", 0)
        await swipe(CGPoint(x: 60, y: 520), in260)
        see("near the edge, but not at it", 0)
        for time in ["first", "second", "third"] {
            let beats = Beats()
            beats.start()
            await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 8), long: 0.5)
            beats.stop()
            see("from the edge, \(time) time", 1)
            check(strip?.at == 0, "the page was turned")
            say("    longest pictures: \(beats.gaps.sorted(by: >).prefix(6).map { short($0) }.joined(separator: ", ")) ms of \(beats.gaps.count)")
            await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -260, y: 0))
        }
        await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 8), long: 0.5)
        shot("the files")
        await swipe(CGPoint(x: 120, y: 620), CGPoint(x: 4, y: -200))
        see("scrolled", 1)
        await swipe(CGPoint(x: 60, y: 520), in260)
        see("swiped on", 2)
        shot("the folders")
        await swipe(CGPoint(x: 60, y: 520), in260)
        see("and on", 2)
        await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -260, y: 0))
        see("back", 1)
        await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -60, y: 0), long: 0.6, lift: 0.3)
        see("back, slow and short", 1)
        await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -130, y: 0), long: 0.08, lift: 0)
        see("back, quick and short", 0)
        await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 60, y: 0), long: 0.6, lift: 0.3)
        see("from the edge, slow and short", 0)
        await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 0))
        await swipe(CGPoint(x: wide - 120, y: 520), CGPoint(x: 0, y: 0), long: 0.05)
        see("a tap on the page beside it", 0)
        // The pages still turn.
        await swipe(CGPoint(x: right ? 300 : 700, y: 520), CGPoint(x: right ? 300 : -300, y: 0))
        say("turned: page \(strip?.at ?? -1) (nothing slides in a scroll view on this Mac)")

        say("— another notebook")
        await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 0))
        see("open", 1)
        Spy.path?.wrappedValue = [.folder(term.id), .folder(deep.id)]
        await wait(0.8)
        shot("a folder further down")
        check(Spy.drawer?.folder == deep.id && Desk.opened.last?.notebook == books["Sideways"], "the folder, or the notebook below it")
        Spy.path?.wrappedValue.append(.notebook(books["Waves"]!))
        await wait(0.12)
        shot("going to another notebook")
        await wait(1.4)
        see("after another notebook was opened", 0)
        check(Desk.opened.last?.notebook == books["Waves"], "another notebook was not opened")
        shot("the other notebook")

        say("— pages below each other")
        await put(books["Downwards"]!)
        await swipe(middle, in260)
        see("over the page", 1)
        await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -260, y: 0))
        see("back", 0)
        await swipe(middle, CGPoint(x: 10, y: -260))
        see("scrolling", 0)
        await swipe(middle, CGPoint(x: 130, y: -200))
        see("scrolling at a slant", 0)
        await swipe(CGPoint(x: 700, y: 520), CGPoint(x: -260, y: 0))
        see("the other way", 0)
        Finger.kind = .pencil
        await swipe(CGPoint(x: 8, y: 520), in260)
        see("a Pencil from the edge", 0)
        await swipe(middle, in260)
        see("a Pencil over the page", 0)
        Finger.kind = .direct
        await wait(1)
        strip?.desk?.touching(true)
        await swipe(CGPoint(x: 8, y: 520), in260)
        see("a hand at the edge while the Pencil writes", 0)
        strip?.desk?.touching(false)
        await wait(0.8)
        strip?.page?.canvas.setZoomScale((strip?.page?.canvas.zoomScale ?? 1) * 2, animated: false)
        await wait(0.8)
        await swipe(middle, in260)
        see("over a page that is wider than the window", 0)
        await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 0))
        see("from the edge of such a page", 1)

        say("— a whiteboard")
        await put(board)
        await swipe(middle, in260)
        see("over the board", 0)
        await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 0))
        see("from the edge", 1)

        say("— fingers write")
        UserDefaults.standard.set(false, forKey: "pencil")
        for name in ["Sideways", "Downwards"] {
            await put(books[name]!)
            strip?.desk?.pick(.pen)
            strip?.useTool()
            await wait(0.6)
            check(strip?.fingers == true, "fingers don't write")
            let before = strip?.page?.drawing.strokes.count ?? -1
            await swipe(CGPoint(x: 8, y: 520), CGPoint(x: 330, y: 0))
            see("\(name), from the edge", 1)
            await wait(0.8)
            check(strip?.page?.drawing.strokes.count == before, "\(name): \(strip?.page?.drawing.strokes.count ?? -1) strokes after \(before): the pull has written")
            check(strip?.desk?.writing == false, "\(name): it still counts as writing")
            await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -260, y: 0))
            see("\(name), away", 0)
            await swipe(middle, in260, long: 0.7)
            see("\(name), a line on the page", 0)
            await wait(0.8)
            say("    \(strip?.page?.drawing.strokes.count ?? -1) strokes after \(before)")
            check((strip?.page?.drawing.strokes.count ?? 0) > before, "\(name): the line on the page is missing")
        }
        UserDefaults.standard.set(true, forKey: "pencil")

        say("— the tools on the left, no bar")
        UserDefaults.standard.set(false, forKey: TopBar.solidKey)
        UserDefaults.standard.set("left", forKey: Dock.key)
        await put(books["Sideways"]!)
        await wait(0.8)
        shot("tools on the left")
        say("    writing \(strip?.desk?.writing == true), open \(Desk.opened.count), in the window \(strip?.window != nil)")
        await swipe(CGPoint(x: 8, y: 420), CGPoint(x: 330, y: 0), long: 0.4)
        see("over the tools", 1)
        shot("the files over the tools")
        await swipe(CGPoint(x: 330, y: 520), CGPoint(x: -260, y: 0))
        await swipe(CGPoint(x: 8, y: 420), CGPoint(x: 330, y: 0), long: 0.9) { shot("half pulled") }
        UserDefaults.standard.set(true, forKey: TopBar.solidKey)
        UserDefaults.standard.removeObject(forKey: Dock.key)
        say("drawer: \(wrong) things wrong")
        high = true
    }
}
