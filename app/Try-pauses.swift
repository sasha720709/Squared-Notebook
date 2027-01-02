import PencilKit
import SwiftUI
import UIKit

/// A page of the library that can be sent somewhere else.
private struct PausesHome: View {
    @Bindable var spot: Spot
    var body: some View { FolderView(id: spot.path.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last, path: $spot.path) }
    @Observable final class Spot { var path: [Route] = [] }
}

extension Try {
    /// What somebody does in a notebook whose pages are full, one thing after another: how long does the app stand still for each?
    func pauses() async {
        if CommandLine.arguments.contains("library") { return await pausesAtHome() }
        if CommandLine.arguments.contains("photos") { return await pausesWithPhotos() }
        if CommandLine.arguments.contains("asking") { return await pausesWhileAsking() }
        if CommandLine.arguments.contains("held") { return await pausesWhileHeld() }
        let pulse = Pulse()
        defer { pulse.stop() }
        func took(_ name: String, rest: Double = 0.7, _ work: () async -> Void) async {
            await wait(0.4)
            _ = pulse.take()
            await work()
            await wait(rest)
            say("\(name): " + pulse.take())
        }
        /// A page with so many short lines on it, as of somebody who writes small.
        func full(_ many: Int, seed: Int) -> PKDrawing {
            let step = 1100 / Double(max(many / 60, 1))
            var strokes: [PKStroke] = []
            for one in 0..<many {
                let row = one / 60
                strokes.append(line(30 + Double(one % 60) * 13, 50 + Double(row) * step, one, seed, row % 7 == seed % 7 ? .systemBlue : .black))
            }
            return PKDrawing(strokes: strokes)
        }
        func line(_ x: Double, _ y: Double, _ one: Int, _ seed: Int, _ color: UIColor) -> PKStroke {
            var points: [PKStrokePoint] = []
            for at in 0..<16 {
                let across: Double = x + Double(at) * 0.7
                let wave: Double = sin(Double(at + one + seed)) * 4
                points.append(PKStrokePoint(location: CGPoint(x: across, y: y + wave), timeOffset: Double(at) * 0.01, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: 1))
            }
            let when = Date(timeIntervalSinceReferenceDate: 800_000_000 + Double(one) * 0.4)
            return PKStroke(ink: PKInk(one % 200 == 0 ? .marker : .pen, color: color), path: PKStrokePath(controlPoints: points, creationDate: when))
        }
        /// Where a point of the open page is in the window.
        func seen(_ at: CGPoint) -> CGPoint {
            guard let page = strip.page else { return .zero }
            let all = page.whole(in: strip), near = all.width / page.size.width
            return strip.convert(CGPoint(x: all.minX + at.x * near, y: all.minY + at.y * near), to: nil)
        }
        /// A finger or a Pencil along these points of the page.
        func go(_ points: [CGPoint], _ long: Double) async {
            guard let window = view.window else { return }
            let places = points.map(seen), finger = Finger(places[0], window, 0), begun = CACurrentMediaTime()
            Finger.send([finger])
            while true {
                try? await Task.sleep(for: .milliseconds(8))
                let now = CACurrentMediaTime() - begun
                if now > long { break }
                let at = now / long * Double(places.count - 1), index = min(Int(at), places.count - 2), a = places[index], b = places[index + 1]
                finger.be(.moved, CGPoint(x: a.x + (b.x - a.x) * (at - Double(index)), y: a.y + (b.y - a.y) * (at - Double(index))))
                Finger.send([finger])
            }
            finger.be(.ended)
            Finger.send([finger])
        }
        for (many, down) in [(800, false), (4000, false), (4000, true)] {
            say("— \(many) lines on every page, \(down ? "below each other" : "side by side")")
            let book = make(12, down: down)
            for (index, page) in store[book]!.pages.enumerated() { try! Disk.write(full(many, seed: index).dataRepresentation(), to: Disk.ink(book, page)) }
            await took("open the notebook", rest: 1.2) { open(book) }
            for (name, index) in [("the next page", 1), ("one more", 2), ("back", 1), ("far away", 8), ("and back to the first", 0)] {
                await took("to \(name)") { desk.go(to: index) }
            }
            Finger.kind = .pencil
            desk.pick(.pen)
            await took("write a line and turn the page at once") {
                await go([CGPoint(x: 100, y: 300), CGPoint(x: 300, y: 320), CGPoint(x: 420, y: 300)], 0.3)
                desk.go(to: 1)
            }
            await took("and back") { desk.go(to: 0) }
            await took("write three lines") {
                for line in 0..<3 {
                    await go([CGPoint(x: 100, y: 400 + line * 20), CGPoint(x: 300, y: 420 + line * 20), CGPoint(x: 420, y: 400 + line * 20)], 0.3)
                    await wait(0.1)
                }
            }
            await took("what was written dries and is saved", rest: 2.5) {}
            desk.pick(.lasso)
            await took("take everything into the lasso") { await go([CGPoint(x: 8, y: 20), CGPoint(x: 400, y: 400), CGPoint(x: 830, y: 760)], 0.5) }
            say("    \(strip.page?.picked?.strokes.count ?? 0) lines are in it")
            await took("carry it") { await go([CGPoint(x: 400, y: 400), CGPoint(x: 430, y: 440), CGPoint(x: 460, y: 420)], 0.5) }
            await took("copy it") { strip.page?.copyPicked() }
            await took("let go of it") { strip.page?.deselect() }
            await took("undo that") { desk.undo() }
            desk.pick(.eraser)
            await took("rub across the page") { await go([CGPoint(x: 60, y: 500), CGPoint(x: 700, y: 520), CGPoint(x: 100, y: 560)], 1) }
            await took("undo that too") { desk.undo() }
            desk.pick(.pen)
            await took("nearer") { strip.page?.magnify(around: CGPoint(x: 300, y: 300)) }
            await took("as wide as the window again") { desk.fitWidth() }
            await took("copy the page") { desk.copyPage() }
            await took("a new page after it") { desk.addPage(.after) }
            await took("paste into it") { desk.paste() }
            await took("remove it again") { desk.removePage() }
            await took("other paper, on this page") { desk.lay(.lines, desk.tint(store[book]!.pages[desk.at])) }
            await took("dark paper, on all pages", rest: 1.2) { desk.lay(.lines, .dark, everywhere: true) }
            await took("and white again", rest: 1.2) { desk.lay(.squares, .blue, everywhere: true) }
            await took("on its long side") { desk.turn(wide: true) }
            await took("and back on its short one") { desk.turn(wide: false) }
            await took("the page as the AI sees it") { _ = await desk.picture().value }
            await took("close it") { desk.close() }
        }
        // A whiteboard as large as a wall, with something in each of its corners.
        say("— a wide whiteboard")
        let wall = store.add("Wall", in: nil, board: true).id
        var far: [PKStroke] = []
        for one in 0..<900 { far.append(line(46_000 + Double(one % 30) * 270, 47_000 + Double(one / 30) * 200, one, 0, .black)) }
        try! Disk.write(PKDrawing(strokes: far).dataRepresentation(), to: Disk.ink(wall, store[wall]!.pages[0]))
        await took("open it", rest: 1.5) { open(wall) }
        await took("see all of it") { desk.showAll() }
        desk.pick(.lasso)
        func inside(_ x: Double, _ y: Double) -> CGPoint { strip.page?.spot(from: strip, CGPoint(x: strip.bounds.width * x, y: strip.bounds.height * y)) ?? .zero }
        await took("take everything into the lasso") { await go([inside(0.02, 0.1), inside(0.5, 0.5), inside(0.98, 0.98)], 0.5) }
        say("    \(strip.page?.picked?.strokes.count ?? 0) lines are in it")
        await took("carry it") { await go([inside(0.5, 0.5), inside(0.52, 0.52), inside(0.53, 0.5)], 0.4) }
        await took("copy it", rest: 1.5) { strip.page?.copyPicked() }
        say("    the copy is \(UIPasteboard.general.image.map { "\(Int($0.size.width * $0.scale)) x \(Int($0.size.height * $0.scale))" } ?? "nothing")")
        await took("let go of it") { strip.page?.deselect() }
        await took("share it as the AI sees it") { _ = await desk.picture().value }
        await took("close it") { desk.close() }
        say("pauses: \(wrong) things wrong")
    }

    /// The same on the home screen, with more in it than most people ever have.
    private func pausesAtHome() async {
        let pulse = Pulse()
        defer { pulse.stop() }
        func took(_ name: String, rest: Double = 1, _ work: () async -> Void) async {
            await wait(0.5)
            _ = pulse.take()
            await work()
            await wait(rest)
            say("\(name): " + pulse.take())
        }
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        var books: [UUID] = [], host: UIViewController?
        func leave() {
            host?.willMove(toParent: nil)
            host?.view.removeFromSuperview()
            host?.removeFromParent()
            host = nil
        }
        func come(_ all: some View) {
            let one = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Tabs()).environment(Talk())))
            one.traitOverrides.horizontalSizeClass = .regular
            addChild(one)
            one.view.frame = CGRect(x: 0, y: 0, width: 1180, height: 820)
            view.addSubview(one.view)
            one.didMove(toParent: self)
            host = one
        }
        /// After a new install the notebooks come from iCloud one after another, while the home screen shows.
        func arrive(_ many: Int, _ name: String, in folder: UUID?) async {
            await wait(1)
            _ = (pulse.take(), pulse.share())
            for number in 0..<many {
                var new = Notebook(name: "Arrived \(number)", folder: folder)
                new.changed = .now - Double(number) * 1_000
                store.adopt(new)
                books.append(new.id)
                await wait(0.05)
            }
            say("\(many) arrive \(name), one every 50 ms: \(pulse.take()); busy for \(pulse.share()) % of the time")
        }
        // The first time, SwiftUI itself has to come too.
        let thick = store.addFolder("Everything", in: nil).id
        for book in 0..<6 { books.append(store.add("First \(book)", in: nil).id) }
        for name in ["the home screen comes, with 6 notebooks", "and once more"] {
            await took(name, rest: 2) { come(LibraryView()) }
            leave()
        }
        for book in 0..<300 { books.append(store.add("One of many \(book)", in: thick).id) }
        let spot = PausesHome.Spot()
        await took("the same by another way", rest: 2) { come(NavigationStack { PausesHome(spot: spot) }) }
        await took("a folder with 300 notebooks opens", rest: 6) { spot.path = [.folder(thick)] }
        await took("and back", rest: 2) { spot.path = [] }
        leave()
        for book in books { store.delete(.notebook(book)) }
        books = []
        await took("the home screen comes, and is empty", rest: 2) { come(LibraryView()) }
        await arrive(60, "on an empty first page", in: nil)
        await arrive(60, "in a folder", in: thick)
        leave()
        for book in 0..<300 { books.append(store.add("One of many \(book)", in: thick).id) }
        for term in 0..<12 {
            let folder = store.addFolder("Semester \(term)", in: nil).id
            for course in 0..<4 {
                let inner = store.addFolder("Course \(term).\(course)", in: folder).id
                for book in 0..<6 {
                    let id = store.add("Notebook \(term).\(course).\(book)", in: inner).id
                    store.update(id) { $0.pages = (0..<30).map { _ in UUID() } }
                    books.append(id)
                }
            }
        }
        for book in 0..<60 { books.append(store.add("Loose \(book)", in: nil).id) }
        for id in books.suffix(30) { store.touch(id) }
        say("\(store.notebooks.count) notebooks, \(store.folders.count) folders")
        await took("the home screen comes with all of them", rest: 2) { come(LibraryView()) }
        for turn in 0..<2 {
            await took("the menu goes \(turn == 0 ? "" : "again")") { Home.shared.toggle(false) }
            await took("and comes \(turn == 0 ? "" : "again")") { Home.shared.toggle(false) }
        }
        await arrive(60, "on a first page with \(store.notebooks(in: nil).count) notebooks", in: nil)
        await arrive(60, "in a folder of a large library", in: thick)
        await took("one notebook gets another name") { store.update(books[320]) { $0.name = "Another name" } }
        await took("something was written in one") { store.touch(books[200]) }
        await took("forty go into the bin") { for id in books[100..<140] { store.delete(.notebook(id)) } }
        await took("and come back") { for id in books[100..<140] { store.putBack(id) } }
        await took("a folder with everything in it goes into the bin") { if let one = store.folders.first(where: { $0.name == "Semester 5" }) { store.delete(.folder(one.id)) } }
        for word in ["notebook", "course 3", "semester", "loose 41"] {
            await took("look for “\(word)”", rest: 0.2) { _ = store.notebooks.filter { $0.name.localizedCaseInsensitiveContains(word) } }
        }
        leave()
        say("pauses library: \(wrong) things wrong")
    }
}
