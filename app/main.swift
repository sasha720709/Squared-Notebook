import PencilKit
import SwiftUI
import UIKit

// Opens notebooks with the app's own code and moves their pages: does everything lie where it should?

func say(_ text: String) { print("Z W " + text); fflush(stdout) }
var wrong = 0
var laps: [String: [Double]] = [:]
var theStore: Store!
func check(_ right: Bool, _ what: @autoclosure () -> String) { if !right { wrong += 1; say("WRONG " + what()) } }
func short(_ value: Double) -> String { String(format: "%.1f", value) }

let spots = stride(from: 60.0, to: 840, by: 120).flatMap { x in stride(from: 60.0, to: 840, by: 120).map { CGPoint(x: x, y: $0) } }
let grid = PKDrawing(strokes: spots.map { spot in
    PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<6).map { step in
        PKStrokePoint(location: CGPoint(x: spot.x - 5 + Double(step) * 2, y: spot.y), timeOffset: Double(step) * 0.01, size: CGSize(width: 7, height: 7), opacity: 1, force: 1, azimuth: 0, altitude: 1)
    }, creationDate: .now))
})

/// Moves the pages at every frame, as a finger that has thrown them, and notes how long each frame took.
final class Roller: NSObject {
    weak var canvas: UIScrollView?
    var frames: [Double] = []
    private var link: CADisplayLink?, last = 0.0

    func start() {
        link = CADisplayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    func stop() { link?.invalidate() }

    @objc func step(_ link: CADisplayLink) {
        if last > 0 { frames.append((link.timestamp - last) * 1000) }
        let gone = last > 0 ? min(link.timestamp - last, 0.05) : 0
        last = link.timestamp
        if let canvas { canvas.contentOffset.y += 2600 * gone }
    }
}

final class Try: UIViewController {
    let store: Store = { theStore = Store(); return theStore }()
    var desk = Desk()
    var strip: StripView { desk.strip }
    var shots: [(String, UIImage)] = []
    /// Where the ink of the grid begins on this page.
    var shift = CGPoint.zero

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        view.backgroundColor = UIColor(red: 0.8, green: 0.85, blue: 1, alpha: 1)
        view.overrideUserInterfaceStyle = .light
        UserDefaults.standard.set(true, forKey: "pencil")
        say("window \(view.window?.bounds.size ?? .zero), idiom \(UIDevice.current.userInterfaceIdiom.rawValue)")
        Task { @MainActor in
            await self.run()
            self.finish()
        }
    }

    func make(_ count: Int, down: Bool, wide: Set<Int> = []) -> UUID {
        let book = store.add("Try", in: nil).id
        let pages = (0..<count).map { _ in UUID() }
        store.update(book) {
            $0.pages = pages
            $0.down = down ? true : nil
            $0.wides = Set(wide.map { pages[$0].uuidString })
        }
        for page in pages { try! Disk.write(grid.dataRepresentation(), to: Disk.ink(book, page)) }
        return book
    }

    func open(_ book: UUID) {
        desk.close()
        desk.strip.removeFromSuperview()
        desk = Desk()
        desk.open(book, in: store, reading: false)
        desk.strip.frame = view.bounds
        view.addSubview(desk.strip)
        desk.bar = 60
        desk.strip.layoutIfNeeded()
    }

    func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// The pages that are alive, in their order, and where they are in the window.
    func alive() -> [(index: Int, view: PageView, place: CGRect)] {
        guard let book = desk.notebook.flatMap({ store[$0] }) else { return [] }
        func all(_ view: UIView) -> [PageView] { view.subviews.flatMap { ($0 as? PageView).map { [$0] } ?? all($0) } }
        return all(strip).compactMap { view in book.pages.firstIndex(of: view.id).map { ($0, view, view.whole(in: strip)) } }.sorted { $0.0 < $1.0 }
    }

    /// Everything is where it belongs: the pages follow each other, the ink lies on them, and the open one is in sight.
    func look(_ name: String, at: Int? = nil, near: Double? = nil, keep: Bool = false) {
        let all = alive(), high = strip.bounds.height
        let line = all.map { "\($0.index): \(short($0.place.minX)) \(short($0.place.minY)) \(short($0.place.width))x\(short($0.place.height))" }.joined(separator: " | ")
        say("\(name): open \(desk.at) of \(desk.count), zoom \(desk.zoom), alive \(line)")
        if let at { check(desk.at == at, "\(name): page \(desk.at) is open and not \(at)") }
        if let near { check(abs(Double(desk.zoom) / 100 - near) < 0.03, "\(name): zoom \(desk.zoom) and not \(near)") }
        check(strip.page != nil, "\(name): no open page")
        if let open = all.first(where: { $0.index == desk.at }) { check(open.place.maxY > 60 && open.place.minY < high && open.place.maxX > 0 && open.place.minX < strip.room.width, "\(name): the open page is out of sight") }
        if strip.down, let first = all.first {
            let near = first.place.width / 840 * (first.view.size.width > first.view.size.height ? 840.0 / 1188 : 1)
            for (one, next) in zip(all, all.dropFirst()) where next.index == one.index + 1 {
                let gap = next.place.minY - one.place.maxY, wide = 14 * first.place.width / min(strip.room.width, 1260)
                check(abs(gap - wide) < 1.5, "\(name): \(short(gap)) and not \(short(wide)) between \(one.index) and \(next.index)")
                check(abs(one.place.minX - next.place.minX) < 1 && abs(one.place.width - next.place.width) < 1, "\(name): \(one.index) and \(next.index) aren't one below the other")
            }
            _ = near
            // Whatever is in sight has to be alive.
            if let low = all.map(\.index).min(), let top = all.map(\.index).max() {
                if low > 0, let one = all.first(where: { $0.index == low }) { check(one.place.minY <= 61, "\(name): something is missing above \(low)") }
                if top < desk.count - 1, let one = all.first(where: { $0.index == top }) { check(one.place.maxY >= high - 1, "\(name): something is missing below \(top)") }
            }
        } else if let open = all.first(where: { $0.index == desk.at }) {
            for one in all where one.index != open.index {
                let far = one.view.convert(one.view.bounds, to: strip).minX - open.view.convert(open.view.bounds, to: strip).minX
                check(abs(far - Double(one.index - open.index) * (strip.room.width + 24)) < 1, "\(name): \(one.index) is \(short(far)) from the open page")
            }
        }
        shoot(name, all, keep)
    }

    /// Is the ink in the window where the pages say it is?
    func shoot(_ name: String, _ all: [(index: Int, view: PageView, place: CGRect)], _ keep: Bool) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
        if keep { shots.append((name, image)) }
        guard let picture = image.cgImage else { return }
        let wide = picture.width, high = picture.height
        var bytes = [UInt8](repeating: 0, count: wide * high * 4)
        CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
        var seen = 0, inked = 0, sum = 0.0, most = 0.0
        for one in all where one.view.drawing.strokes.isEmpty {
            let part = one.place.intersection(CGRect(x: 0, y: 102, width: strip.room.width, height: Double(high) - 102)).intersection(one.view.convert(one.view.bounds, to: strip))
            guard !part.isNull, part.width > 4, part.height > 4 else { continue }
            var many = 0
            for row in Int(part.minY) + 1..<Int(part.maxY) - 1 { for column in Int(part.minX) + 1..<Int(part.maxX) - 1 where bytes[(row * wide + column) * 4] < 90 && bytes[(row * wide + column) * 4 + 2] < 90 { many += 1 } }
            check(many == 0, "\(name): page \(one.index) is empty and shows \(many) dark points")
        }
        for one in all {
            let near = one.place.width / one.view.size.width
            for spot in one.view.drawing.strokes.count >= spots.count ? spots : [] {
                let at = CGPoint(x: one.place.minX + (spot.x + shift.x) * near, y: one.place.minY + (spot.y + shift.y) * near), half = 30 * near
                guard at.x > half, at.y > half, at.x < strip.room.width - half, at.y < Double(high) - half else { continue }
                seen += 1
                var many = 0.0, x = 0.0, y = 0.0
                for row in Int(at.y - half)..<Int(at.y + half) {
                    for column in Int(at.x - half)..<Int(at.x + half) where bytes[(row * wide + column) * 4] < 90 && bytes[(row * wide + column) * 4 + 2] < 90 { many += 1; x += Double(column) + 0.5; y += Double(row) + 0.5 }
                }
                guard many > 3 else { continue }
                inked += 1
                let off = hypot(x / many - at.x, y / many - at.y)
                sum += off
                most = max(most, off)
            }
        }
        say("    ink at \(inked) of \(seen) places, off by \(short(sum / Double(max(inked, 1)))), at most \(short(most))")
        check(inked == seen && most < 3, "\(name): ink \(inked) of \(seen), off by \(short(most))")
    }

    /// Whiteboards after notebooks, and notebooks after whiteboards.
    func boards() async {
        let empty = store.add("Empty", in: nil, board: true).id, full = store.add("Full", in: nil, board: true).id
        let middle = CGPoint(x: Board.size.width / 2 - 450, y: Board.size.height / 2 - 450)
        try! Disk.write(grid.transformed(using: CGAffineTransform(translationX: middle.x, y: middle.y)).dataRepresentation(), to: Disk.ink(full, store[full]!.pages[0]))
        for down in [false, true] {
            let book = make(5, down: down, wide: [1]), bare = make(5, down: down, wide: [1])
            for page in store[bare]?.pages ?? [] { try! Disk.write(PKDrawing().dataRepresentation(), to: Disk.ink(bare, page)) }
            for (name, id) in [("notebook", book), ("empty board", empty), ("notebook again", book), ("empty notebook", bare), ("full board", full), ("empty board after it", empty), ("full board again", full), ("empty notebook after it", bare), ("notebook at the end", book)] {
                shift = id == full ? middle : .zero
                open(id)
                await wait(1.2)
                look("\(down ? "down" : "side"): \(name)", keep: name == "full board")
            }
        }
        shift = .zero
        say("boards: \(wrong) things wrong")
    }

    func scroll(by: Double) async {
        guard let canvas = strip.page?.canvas else { return check(false, "no page to scroll") }
        canvas.setContentOffset(CGPoint(x: canvas.contentOffset.x, y: canvas.contentOffset.y + by), animated: true)
        await wait(1.2)
    }

    func run() async {
        await wait(0.5)
        Swallowed.listen()
        StepsEnd.begin()
        if CommandLine.arguments.contains("spares") { return await spares() }
        if CommandLine.arguments.contains("bubbles") { return await bubbles() }
        if CommandLine.arguments.contains("rereads") { return await rereads() }
        if CommandLine.arguments.contains("knobs") { return await knobs() }
        if CommandLine.arguments.contains("inks") { return await inks() }
        if CommandLine.arguments.contains("moodle") { return await moodle() }
        if CommandLine.arguments.contains("stress") { return await stress() }
        if CommandLine.arguments.contains("ownhand") { return await ownHand() }
        if CommandLine.arguments.contains("handpage") { return await handPage() }
        if CommandLine.arguments.contains("edits") { return await edits() }
        if CommandLine.arguments.contains("absurd") { return await absurd() }
        if CommandLine.arguments.contains("leaks") { return await leaks() }
        if CommandLine.arguments.contains("shell") { return await shell() }
        if CommandLine.arguments.contains("reader") { return await reads() }
        if CommandLine.arguments.contains("pieces") { return await pieces() }
        if CommandLine.arguments.contains("romp") { return await romp() }
        if CommandLine.arguments.contains("typing") { return await typing() }
        if CommandLine.arguments.contains("ramble") { return await ramble() }
        if CommandLine.arguments.contains("grip") { return await grip() }
        if CommandLine.arguments.contains("tally") { return await tally() }
        if CommandLine.arguments.contains("stuck") { return await stuck() }
        if CommandLine.arguments.contains("pauses") { return await pauses() }
        if CommandLine.arguments.contains("plain") { return plain() }
        if CommandLine.arguments.contains("merge") { return await merge() }
        if CommandLine.arguments.contains("talk") { return await talking() }
        if CommandLine.arguments.contains("ring") { return await ring() }
        if CommandLine.arguments.contains("looks") { return await layouts() }
        if CommandLine.arguments.contains("comments") { return await comments() }
        if CommandLine.arguments.contains("extras") { return await extras() }
        if CommandLine.arguments.contains("drawer") { return await drawer() }
        if CommandLine.arguments.contains("early") { return await early() }
        if CommandLine.arguments.contains("saves") { return await saves() }
        if CommandLine.arguments.contains("float") { return await floats() }
        if CommandLine.arguments.contains("tailor") { return await tailor() }
        if CommandLine.arguments.contains("papers") { return await papers() }
        if CommandLine.arguments.contains("flow") { return await flow() }
        if CommandLine.arguments.contains("deeds") { return await deeds() }
        if CommandLine.arguments.contains("marks") { return await marks() }
        if CommandLine.arguments.contains("claude") { return await claude() }
        if CommandLine.arguments.contains("vault") { return await vault() }
        if CommandLine.arguments.contains("upward") { return await upward() }
        if CommandLine.arguments.contains("pay") { return await pay() }
        if CommandLine.arguments.contains("iphone") { return await phone() }
        if CommandLine.arguments.contains("menu") { return await menu() }
        if CommandLine.arguments.contains("back") { return await back() }
        if CommandLine.arguments.contains("shelf") { return await shelf() }
        if CommandLine.arguments.contains("row") { return await rowOfTabs() }
        if CommandLine.arguments.contains("lever") { return await lever() }
        if CommandLine.arguments.contains("squeeze") { return await squeeze() }
        if CommandLine.arguments.contains("move") { return await move() }
        if CommandLine.arguments.contains("over") { return await over() }
        if CommandLine.arguments.contains("far") { return await far() }
        if CommandLine.arguments.contains("pinched") { return await pinched() }
        if CommandLine.arguments.contains("arrange") { return await arrange() }
        if CommandLine.arguments.contains("tabs") { return await tabs() }
        if CommandLine.arguments.contains("models") { return await models() }
        if CommandLine.arguments.contains("guide") { return await guide() }
        if CommandLine.arguments.contains("icloud") { return await icloud() }
        if CommandLine.arguments.contains("drive") { return await drive() }
        if CommandLine.arguments.contains("ghosts") { return await ghosts() }
        if CommandLine.arguments.contains("leaf") { return await leaf() }
        if CommandLine.arguments.contains("focus") { return await focus() }
        if CommandLine.arguments.contains("calm") { return await calm() }
        if CommandLine.arguments.contains("hello") { return await hello() }
        if CommandLine.arguments.contains("colours") { return await colours() }
        if CommandLine.arguments.contains("visit") { return await visit() }
        if CommandLine.arguments.contains("haunt") { return await haunt() }
        if CommandLine.arguments.contains("smooth") { return await smooth() }
        if CommandLine.arguments.contains("boards") { return await boards() }
        if CommandLine.arguments.contains("bars") { return await bars() }
        if CommandLine.arguments.contains("kept") { return kept() }
        if CommandLine.arguments.contains("hands") { return await hands() }
        if CommandLine.arguments.contains("soaks") { return await soaks() }
        if CommandLine.arguments.contains("touches") { return await touches() }
        if CommandLine.arguments.contains("mixed") {
            return await mixed()
        }
        // Downwards
        open(make(8, down: true, wide: [3]))
        await wait(1.5)
        look("opened downwards", at: 0, near: 1, keep: true)
        await scroll(by: 900)
        look("scrolled by 900", keep: true)
        desk.go(to: 4)
        await wait(1.5)
        look("gone to 4", at: 4, keep: true)
        desk.go(to: 3)
        await wait(1.5)
        look("one back to 3, in landscape", at: 3, keep: true)
        desk.addPage(.after)
        await wait(1.8)
        look("page added after 3", at: 4)
        check(desk.count == 9, "\(desk.count) pages and not 9")
        desk.addPage(.before)
        await wait(1.8)
        look("page added before it", at: 4)
        desk.addPage(.last)
        await wait(1.8)
        look("page added at the end", at: 10, keep: true)
        desk.removePage()
        await wait(1.8)
        look("the last one removed", at: 9)
        desk.go(to: 0)
        await wait(1.5)
        look("back to the beginning", at: 0)
        desk.removePage()
        await wait(1.8)
        look("the first one removed", at: 0)
        desk.go(to: 1)
        await wait(1.5)
        desk.turn(wide: true)
        await wait(1.8)
        look("page 1 turned to landscape", at: 1, keep: true)
        desk.undo()
        await wait(1.8)
        look("undone", at: 1)
        check(!desk.wide, "still landscape after undo")
        desk.redo()
        await wait(1.8)
        look("redone", at: 1)
        check(desk.wide, "not landscape after redo")
        strip.page?.magnify(around: CGPoint(x: 300, y: 500))
        await wait(2.5)
        look("twice as near", at: 1, near: 2.2, keep: true)
        await scroll(by: 1500)
        await wait(1)
        look("scrolled while near", near: 2.2)
        strip.page?.fitWidth()
        await wait(2.5)
        look("as wide as the window again", near: 1)
        desk.zoom(closer: false)
        await wait(2.5)
        look("further away", keep: true)
        desk.fitWidth()
        await wait(2.5)
        let before = desk.at
        desk.scroll(down: false)
        await wait(1.8)
        look("sideways now", at: before, near: 1, keep: true)
        desk.go(to: before + 1)
        await wait(1.8)
        look("the next one", at: before + 1)
        desk.addPage(.after)
        await wait(1.8)
        look("page added sideways", at: before + 2)
        desk.removePage()
        await wait(1.8)
        look("and removed", at: before + 2)
        desk.turn(wide: true)
        await wait(1.8)
        look("turned while sideways", keep: true)
        desk.scroll(down: true)
        await wait(1.8)
        look("downwards again", at: before + 2)
        desk.toggleStill()
        await wait(1.8)
        look("only read", at: before + 2, keep: true)
        desk.toggleStill()
        await wait(1.8)
        look("written again", at: before + 2)
        strip.side = 260
        await wait(1.8)
        look("answers beside it", at: before + 2, keep: true)
        strip.side = 0
        await wait(1.8)
        look("answers gone", at: before + 2)
        strip.frame = CGRect(x: 0, y: 0, width: 600, height: 700)
        strip.layoutIfNeeded()
        await wait(1.8)
        look("a smaller window", at: before + 2)
        strip.frame = view.bounds
        strip.layoutIfNeeded()
        await wait(1.8)
        look("the whole window", at: before + 2)
        // Many pages, and far down
        open(make(120, down: true))
        await wait(1.5)
        desk.go(to: 90)
        await wait(1.5)
        look("page 90 of 120", at: 90, keep: true)
        for _ in 0..<6 { await scroll(by: 1400) }
        look("further on")
        desk.go(to: 119)
        await wait(1.8)
        look("the last of 120", at: 119)
        strip.page?.magnify(around: CGPoint(x: 300, y: 500))
        await wait(2.5)
        look("near, at the end", near: 2.2)
        say("\(wrong) things wrong")
    }

    /// Pages with ink and empty ones, portrait and landscape, near and as a whole, one after the other.
    func mixed() async {
        for down in [false, true] {
            let name = "way 0 \(down ? "down" : "side")", book = make(12, down: down, wide: [2, 3, 6, 7, 10])
            for (index, page) in (store[book]?.pages ?? []).enumerated() where index % 2 == 1 { try! Disk.write(PKDrawing().dataRepresentation(), to: Disk.ink(book, page)) }
            open(book)
            await wait(1.2)
            for (turn, index) in [1, 3, 2, 7, 6, 9, 0, 3, 11, 10, 5, 4, 7, 1, 8].enumerated() {
                desk.go(to: index)
                await wait(0.9)
                await see("\(name) \(turn), page \(index)", at: index)
                if turn % 4 == 2 {
                    strip.page?.magnify(around: CGPoint(x: 300, y: 500))
                    await wait(1.3)
                }
            }
            // Leafed through too fast for the ink to be drawn.
            for (turn, all) in [[0, 2, 5], [7, 4, 9], [2, 8, 11], [6, 0, 3], [10, 4, 1], [8, 2, 7], [0, 6, 9, 4, 11], [2, 10, 5]].enumerated() {
                for index in all {
                    desk.go(to: index)
                    await wait(0.12)
                }
                await wait(1)
                await see("\(name) fast \(turn), page \(all.last!)", at: all.last!)
            }
            // A page is turned, emptied and filled again.
            for (turn, index) in [4, 9, 1, 6].enumerated() {
                desk.go(to: index)
                await wait(0.9)
                desk.turn(wide: !desk.wide)
                await wait(1)
                await see("\(name) turned \(turn), page \(index)", at: index)
                desk.undo()
                await wait(1)
                await see("\(name) turned back \(turn), page \(index)", at: index)
                desk.addPage(.after)
                await wait(1)
                await see("\(name) new page \(turn), after \(index)", at: index + 1)
                desk.removePage()
                await wait(1)
                await see("\(name) removed again \(turn), page \(index)")
            }
            if down {
                desk.go(to: 0)
                await wait(1)
                for step in 0..<14 {
                    await scroll(by: step % 5 == 4 ? 2600 : 900)
                    await see("\(name) scrolled \(step)")
                }
            }
        }
        say("way 0: \(wrong) things wrong")
    }

    /// Looks once, and if something is wrong, how long it stays wrong.
    func see(_ name: String, at: Int? = nil) async {
        let before = wrong
        look(name, at: at, keep: false)
        guard wrong > before else { return }
        look(name, at: at, keep: shots.count < 6)
        for time in 1...8 {
            await wait(0.5)
            let now = wrong
            look(name, at: at)
            if wrong == now { return say("    right after \(Double(time) / 2) s more") }
        }
        say("    STILL WRONG after 4 s")
    }

    /// Pages full of writing roll by. How long is each frame, and what takes the time?
    func smooth() async {
        let written = PKDrawing(strokes: (0..<350).map { line in
            let from = CGPoint(x: 60 + Double(line % 14) * 52, y: 60 + Double(line / 14) * 44)
            return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<40).map { step in
                let part = Double(step) / 39
                return PKStrokePoint(location: CGPoint(x: from.x + part * 40, y: from.y + sin(part * 14) * 9), timeOffset: part, size: CGSize(width: 4 + sin(part * 9), height: 4), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: .now))
        })
        let data = written.dataRepresentation()
        for down in [true, false] {
            let book = make(40, down: down)
            for page in store[book]?.pages ?? [] { try! Disk.write(data, to: Disk.ink(book, page)) }
            open(book)
            await wait(2.5)
            tell("\(down ? "down" : "side"), opened")
            let roller = Roller()
            if down {
                roller.canvas = strip.page?.canvas
                roller.start()
                await wait(9)
            } else {
                roller.start()
                for index in 1...10 {
                    desk.go(to: index)
                    await wait(0.9)
                }
            }
            roller.stop()
            tell("\(down ? "down" : "side"), rolled")
            let all = roller.frames.sorted()
            say("    \(all.count) frames, middle \(short(all[all.count / 2])) ms, over 25 ms: \(all.filter { $0 > 25 }.count), over 40 ms: \(all.filter { $0 > 40 }.count), longest \(all.suffix(6).map(short).joined(separator: " "))")
        }
    }

    func tell(_ name: String) {
        say(name)
        for (part, times) in laps.sorted(by: { $0.key < $1.key }) {
            let all = times.sorted()
            say("    \(part): \(all.count) times, middle \(String(format: "%.2f", all[all.count / 2])) ms, longest \(all.suffix(3).map { String(format: "%.2f", $0) }.joined(separator: " "))")
        }
        laps = [:]
    }

    /// Canvases are used again for other pages. Does anything stay of what they showed?
    func ghosts() async {
        for down in [false, true] {
            open(make(6, down: down))
            await wait(1.5)
            for index in 1..<6 {
                desk.go(to: index)
                await wait(1)
            }
            for turn in 0..<3 {
                desk.addPage(.last)
                for time in [0.6, 1.2, 3, 5] {
                    await wait(time)
                    look("\(down ? "down" : "side"), new page \(turn), after \(time) more", keep: time == 5)
                }
            }
            desk.go(to: 2)
            await wait(1.5)
            look("\(down ? "down" : "side"), back at 2")
            desk.go(to: 7)
            for time in [0.6, 1.2, 3] {
                await wait(time)
                look("\(down ? "down" : "side"), empty page 7, after \(time) more", keep: time == 3)
            }
        }
        say("\(wrong) things wrong")
    }

    /// How many fingers move the page with each tool, where fingers write and where only the Pencil does.
    func hands() async {
        for pencil in [false, true] {
            UserDefaults.standard.set(pencil, forKey: "pencil")
            UserDefaults.standard.set("stroke", forKey: "eraser.kind")
            open(make(4, down: true))
            await wait(0.4)
            say(pencil ? "Only the Pencil writes, fingers: \(strip.fingers)" : "Fingers write: \(strip.fingers)")
            for tool in [Tool.pen, .marker, .eraser, .lasso, .shape, .note, .text, .laser, .pencil, .fountain] {
                desk.pick(tool)
                await wait(0.7)
                guard let canvas = strip.page?.canvas else { continue }
                let pan = canvas.panGestureRecognizer
                let mine = (canvas.gestureRecognizers ?? []).filter { $0.isEnabled && Bundle(for: type(of: $0)) == .main }.map { "\(type(of: $0))\($0.allowedTouchTypes)" }
                say("  \(tool.rawValue): pan \(pan.minimumNumberOfTouches) to \(pan.maximumNumberOfTouches > 99 ? "all" : "\(pan.maximumNumberOfTouches)") of \(pan.allowedTouchTypes) \(pan.isEnabled), pinch \(canvas.pinchGestureRecognizer?.isEnabled == true), canvas writes \(canvas.drawingGestureRecognizer.isEnabled) \(canvas.drawingGestureRecognizer.allowedTouchTypes), \(mine)")
            }
            desk.toggleStill()
            await wait(0.7)
            if let pan = strip.page?.canvas.panGestureRecognizer { say("  reading: pan \(pan.minimumNumberOfTouches) of \(pan.allowedTouchTypes)") }
            desk.toggleStill()
        }
        // Whether the canvas leaves this number alone.
        UserDefaults.standard.set(false, forKey: "pencil")
        open(make(4, down: true))
        desk.pick(.lasso)
        await wait(0.7)
        guard let canvas = strip.page?.canvas else { return }
        let pan = canvas.panGestureRecognizer
        pan.minimumNumberOfTouches = 2
        await wait(0.3)
        say("set to 2, a moment later \(pan.minimumNumberOfTouches)")
        desk.pick(.shape)
        await wait(0.7)
        say("another tool \(pan.minimumNumberOfTouches)")
        desk.pick(.pen)
        await wait(0.7)
        say("the pen \(pan.minimumNumberOfTouches)")
        desk.toggleStill()
        await wait(0.7)
        say("reading \(pan.minimumNumberOfTouches)")
        for gesture in canvas.gestureRecognizers ?? [] { say("  \(type(of: gesture)) \(gesture.isEnabled)") }
    }

    /// The colour of a point of a picture.
    func color(_ image: UIImage, _ at: CGPoint) -> [Int] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        guard let picture = image.cgImage else { return [] }
        let scale = Double(picture.width) / image.size.width
        context.translateBy(x: -at.x * scale, y: at.y * scale - Double(picture.height) + 1)
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        return bytes.prefix(3).map(Int.init)
    }

    /// Bars that were saved by older builds: who never changed one gets the new one, and all others keep theirs.
    func kept() {
        func bar(_ groups: [String: String], numbers: Bool = true, paper: Bool = true) -> Data {
            let all = groups.map { key, items in "\"\(key)\":[" + items.split(separator: " ").map { "{\"item\":\"\($0)\",\"size\":1}" }.joined(separator: ",") + "]" }.joined(separator: ",")
            return Data("{\"groups\":{\(all)}\(paper ? ",\"paper\":true" : "")\(numbers ? ",\"numbers\":true" : "")}".utf8)
        }
        let book = ["left": "home pages read", "middle": "pen marker eraser lasso", "right": "photo template page share ai", "below": "undo redo", "foot.right": "number"]
        check(TopBar(Data()).looks(like: .usual), "nothing saved")
        check(TopBar(bar(book)).looks(like: .usual), "the one before")
        var one = book
        one["foot"] = ""
        check(TopBar(bar(one)).looks(like: .usual), "the one before with an empty place")
        one = book
        one["foot.right"] = nil
        check(TopBar(bar(one, numbers: false)).looks(like: .usual), "without the number of the page")
        one["right"] = "photo page share ai"
        check(TopBar(bar(one, numbers: false, paper: false)).looks(like: .usual), "without the paper")
        one = book
        one["middle"] = "pen marker eraser lasso laser"
        let own = TopBar(bar(one))
        check(own[.middle].map(\.item) == [.pen, .marker, .eraser, .lasso, .laser], "one with a laser pointer stays")
        one["middle"] = "eraser pen marker lasso"
        check(TopBar(bar(one))[.middle].map(\.item) == [.eraser, .pen, .marker, .lasso], "one in another order stays")
        let board = ["left": "home all", "middle": "pen marker eraser lasso shape note text", "right": "photo share ai", "below": "undo redo"]
        check(TopBar(bar(board), .board).looks(like: .board), "whiteboard before")
        let canvas = ["left": "home pages", "middle": "pencil brush fountain shape eraser", "right": "photo page share ai", "below": "undo redo"]
        check(TopBar(bar(canvas), .canvas).looks(like: .canvas), "canvas before")
        check(TopBar(TopBar.usual.data).looks(like: .usual), "saved and read again")
        for (width, stacked) in [(1180.0, false), (1024, false), (834, false), (820, false), (744, true), (590, true), (390, true)] {
            check(TopBar.usual.stacks(width, solid: true) == stacked, "rows at \(width)")
            let bar = TopBar.usual, fit = bar.fit(width, stacked ? [.left, .right] : TopBar.Zone.row, solid: true), tools = stacked ? bar.alone(width) : fit
            say("\(Int(width)): buttons \(short(40 * fit)) wide, tools \(short(40 * tools))")
        }
        say("kept bars: \(wrong) things wrong")
    }

    /// The bar as it is from the start, in windows of several widths.
    func bars() async {
        let book = make(3, down: false), board = store.add("Board", in: nil, board: true).id
        let canvas = store.add("Canvas", in: nil).id
        store.update(canvas) { $0.canvas = true }
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        for key in ["bar", "bar.board", "bar.canvas", "dock", "bar.solid", "bar.glass"] { UserDefaults.standard.removeObject(forKey: key) }
        func show(_ name: String, _ id: UUID?, _ width: Double, solid: Bool = true, tools: Double = 1, tall: Double? = nil) async {
            UserDefaults.standard.set(solid, forKey: "bar.solid")
            let all = VStack { if let id { NotebookView(id: id, path: .constant([])) } else { BarEditor() } }
            let host = UIHostingController(rootView: all.environment(store).environment(cloud).environment(icloud).environment(reading))
            addChild(host)
            host.view.frame = CGRect(x: 0, y: 0, width: width, height: tall ?? min(820, view.bounds.height))
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(0.9)
            let high = id == nil || tall != nil ? host.view.bounds.height : 190
            let format = UIGraphicsImageRendererFormat()
            format.scale = CommandLine.arguments.contains("float") || CommandLine.arguments.contains("picture") || CommandLine.arguments.contains("phone") ? 2 : 1
            shots.append((name + " (\(Int(width)))", UIGraphicsImageRenderer(size: CGSize(width: width, height: high), format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
            say("\(name): window \(host.view.bounds.size)")
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        if CommandLine.arguments.contains("phone") {
            await show("iPhone", book, 393)
            UserDefaults.standard.set("laser", forKey: "tool")
            await show("iPhone, laser pointer in the hand", book, 393)
            UserDefaults.standard.set("lasso", forKey: "tool")
            await show("iPhone, lasso, without a bar", book, 393, solid: false)
            await show("canvas", canvas, 393)
            await show("whiteboard", board, 393)
            await show("iPhone on its side", book, 852, tall: 393)
            UserDefaults.standard.set("left", forKey: "dock")
            await show("on its side, tools on the left", book, 852, tall: 393)
            UserDefaults.standard.set("bottom", forKey: "dock")
            await show("tools at the bottom", book, 393, tall: 500)
            UserDefaults.standard.removeObject(forKey: "dock")
            await show("arranging", nil, 393)
        } else if CommandLine.arguments.contains("picture") {
            await show("iPad on its side", book, 1180)
            await show("iPad upright", book, 820)
            await show("Half of the screen", book, 590)
        } else {
            await show("11 inch on its side", book, 1180)
            await show("11 inch upright", book, 820)
            await show("mini upright", book, 744)
            await show("half of the screen", book, 590)
            await show("a third", book, 390)
            await show("without a bar", book, 820, solid: false)
            await show("without a bar, half", book, 590, solid: false)
            await show("whiteboard", board, 820)
            await show("canvas", canvas, 820)
            await show("arranging", nil, 744)
            await show("arranging", nil, 1180)
        }
        high = true
    }

    /// The pictures below each other in their own size, and not as a table.
    var high: Bool {
        get { stacked }
        set { stacked = newValue }
    }
    private var stacked = false

    func finish() {
        if high, !shots.isEmpty {
            let format = UIGraphicsImageRendererFormat()
            format.scale = CommandLine.arguments.contains("float") || CommandLine.arguments.contains("picture") || CommandLine.arguments.contains("phone") ? 2 : 1
            let size = CGSize(width: shots.map(\.1.size.width).max() ?? 1, height: shots.reduce(0) { $0 + $1.1.size.height + 24 })
            let sheet = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                var y = 0.0
                for (name, image) in shots {
                    (name as NSString).draw(at: CGPoint(x: 4, y: y), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.white])
                    image.draw(at: CGPoint(x: 0, y: y + 22))
                    y += image.size.height + 24
                }
            }
            let data = sheet.jpegData(compressionQuality: 0.75)!.base64EncodedString()
            for start in stride(from: 0, to: data.count, by: 4000) { print("P:" + data.dropFirst(start).prefix(4000)) }
            fflush(stdout)
            exit(0)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let columns = 4, small = CGSize(width: 420, height: 450), rows = max((shots.count + columns - 1) / columns, 1)
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: Double(columns) * (small.width + 10), height: Double(rows) * (small.height + 30)), format: format).image { _ in
            for (index, shot) in shots.enumerated() {
                let place = CGPoint(x: Double(index % columns) * (small.width + 10), y: Double(index / columns) * (small.height + 30))
                (shot.0 as NSString).draw(at: place, withAttributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: UIColor.white])
                shot.1.draw(in: CGRect(origin: CGPoint(x: place.x, y: place.y + 22), size: small))
            }
        }
        let data = sheet.jpegData(compressionQuality: 0.7)!.base64EncodedString()
        for start in stride(from: 0, to: data.count, by: 4000) { print("P:" + data.dropFirst(start).prefix(4000)) }
        fflush(stdout)
        exit(0)
    }
}

final class Delegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: CommandLine.arguments.contains("bars") || CommandLine.arguments.contains("tabs") ? 1180 : 840, height: 900))
        window.rootViewController = Try()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

// "strict": the system closes the program as soon as anything beside the main thread changes a layer.
if CommandLine.arguments.contains("strict"), getenv("CA_ASSERT_MAIN_THREAD_TRANSACTIONS") == nil {
    setenv("CA_ASSERT_MAIN_THREAD_TRANSACTIONS", "1", 1)
    setenv("CA_DEBUG_TRANSACTIONS", "1", 1)
    if let path = CommandLine.unsafeArgv[0] { execv(path, CommandLine.unsafeArgv) }
}
for one in [SIGTRAP, SIGABRT, SIGSEGV, SIGBUS, SIGILL] {
    signal(one) { which in
        print("Z S stopped by \(which)")
        for line in Thread.callStackSymbols.dropFirst(["pieces", "strict", "ramble"].contains(where: CommandLine.arguments.contains) ? 0 : 14).prefix(200) where !line.contains("AttributeGraph") { print("Z L S " + line.dropFirst(4).prefix(200)) }
        fflush(stdout)
        // Somebody would open the app again: the workflow does that for "ramble", which goes on then.
        _exit(CommandLine.arguments.contains("ramble") ? 77 : 1)
    }
}
NSSetUncaughtExceptionHandler { error in
    print("Z W stopped: \(error.name.rawValue) \(error.reason ?? "")\n" + error.callStackSymbols.prefix(24).map { "Z W " + $0 }.joined(separator: "\n"))
    fflush(stdout)
}
_ = UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Delegate.self))
