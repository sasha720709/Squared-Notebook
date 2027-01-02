import PencilKit
import SwiftUI
import UIKit

/// What the app has offered since the last look.
enum Offers {
    static var all: [(name: String, at: Double)] = []
    /// The made-up Pencil presses with no force at all. The app may only notice that where it is meant.
    static var numb = !CommandLine.arguments.contains("ring")
}

/// An exception in a touch is swallowed by the system, and whoever sent the touch waits for ever: so each one is told.
enum Swallowed {
    typealias Way = @convention(c) (AnyObject) -> AnyObject
    static func listen() {
        guard let code = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_setExceptionPreprocessor") else { return say("exceptions can't be heard") }
        let way: Way = { error in
            // VoiceOver's own code asks for things that aren't there, and catches that itself.
            if let error = error as? NSException, error.name.rawValue != "NSUnknownKeyException" {
                say("EXCEPTION \(error.name.rawValue): \(error.reason ?? "")")
                for line in Thread.callStackSymbols.dropFirst(2).prefix(24) { say("    " + line.dropFirst(4).prefix(180)) }
            }
            return error
        }
        typealias Set = @convention(c) (Way) -> UnsafeRawPointer?
        _ = unsafeBitCast(code, to: Set.self)(way)
    }
}

extension Try {
    /// Circle something with the pen, tap the circle, and move what is inside, as in GoodNotes.
    func ring() async {
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        high = true

        func words(_ seed: Int, shift: CGPoint = .zero) -> PKDrawing {
            PKDrawing(strokes: (0..<30).map { index in
                let x = 70 + Double(index % 5) * 150, y = 130 + Double(index / 5) * 120
                return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<24).map { step in
                    let part = Double(step) / 23
                    return PKStrokePoint(location: CGPoint(x: shift.x + x + part * 80, y: shift.y + y + sin(part * 24) * 9), timeOffset: part, size: CGSize(width: 2.8, height: 2.8), opacity: 1, force: 1, azimuth: 0, altitude: 1)
                }, creationDate: Date(timeIntervalSinceReferenceDate: 700_000_000 + Double(index) + Double(seed) * 100)))
            })
        }
        /// The one from the video: slantwise, begun at the upper right, and it goes on over its beginning.
        func oval(_ middle: CGPoint, _ wide: Double, _ high: Double, turn: Double = -0.25, from: Double = -1.1, around: Double = 1.06, steps: Int = 50) -> [CGPoint] {
            (0...steps).map { step in
                let part = Double(step) / Double(steps), at = from - part * around * 2 * .pi, grow = 1 + 0.06 * part
                let x = cos(at) * wide / 2 * grow, y = sin(at) * high / 2 * grow
                return CGPoint(x: middle.x + x * cos(turn) - y * sin(turn), y: middle.y + x * sin(turn) + y * cos(turn))
            }
        }

        // Which lines are circles.
        func stroke(_ points: [CGPoint]) -> PKStroke {
            PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points.enumerated().map { PKStrokePoint(location: $1, timeOffset: Double($0) / 100, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: .now))
        }
        func way(_ points: [(Double, Double)]) -> [CGPoint] {
            zip(points, points.dropFirst()).flatMap { a, b in (0..<12).map { CGPoint(x: a.0 + (b.0 - a.0) * Double($0) / 12, y: a.1 + (b.1 - a.1) * Double($0) / 12) } }
        }
        let middle = CGPoint(x: 400, y: 400)
        for (name, points, meant) in [
            ("as in the video", oval(middle, 180, 80), true), ("nearly closed", oval(middle, 160, 90, around: 0.86), true), ("one and a half times around", oval(middle, 150, 100, around: 1.35), true), ("a spiral", oval(middle, 150, 100, around: 4), false),
            ("thin and slantwise", oval(middle, 400, 60, turn: -0.75), true), ("around a long line", oval(middle, 640, 44, turn: 0), true), ("small", oval(middle, 26, 24), true),
            ("a box", way([(300, 300), (520, 306), (515, 420), (296, 410), (302, 296)]), true), ("with corners", way([(300, 340), (400, 290), (520, 330), (500, 420), (380, 440), (290, 390), (306, 336)]), true),
            ("open like a C", oval(middle, 120, 120, turn: 0, from: -0.9, around: 0.7), false), ("a line", way([(100, 100), (500, 130)]), false), ("there and back", way([(100, 100), (500, 300), (110, 112)]), false),
            ("a Z", way([(100, 100), (200, 100), (100, 200), (200, 200)]), false), ("a V", way([(100, 100), (150, 200), (200, 100)]), false), ("a tiny o", oval(middle, 11, 11), false),
        ] { check((Stroke.ring(stroke(points)) != nil) == meant, "\(name) is \(meant ? "no" : "a") circle") }

        let clock = CACurrentMediaTime(), nap = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "fingers")
        defer { ProcessInfo.processInfo.endActivity(nap) }
        func step(_ name: String) { say("  \(String(format: "%.1f", CACurrentMediaTime() - clock)) s: \(name)") }
        /// Every step of undo is a group of its own here (tools: ways.py), because made-up touches have no event that would end one.
        func part() {}
        func seen(_ at: CGPoint) -> CGPoint {
            guard let page = strip.page else { return .zero }
            let all = page.whole(in: strip), near = all.width / page.size.width
            return strip.convert(CGPoint(x: all.minX + at.x * near, y: all.minY + at.y * near), to: nil)
        }
        /// One touch: along these points of the page, with rests before it moves and before it leaves.
        /// Returns how often it moved: on a busy Mac that can be too seldom to tell what kind of pen it is.
        @discardableResult func go(_ points: [CGPoint], _ long: Double, rest: Double = 0, stay: Double = 0) async -> Int {    guard let window = view.window else { return 0 }
            step("touch, \(points.count) points")
            let places = points.map(seen), finger = Finger(places[0], window, 0), begun = CACurrentMediaTime()
            var moves = 0, sent = 0.0
            // What the main thread works for it, however busy the Mac is with other things.
            func work() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }
            let before = work()
            Finger.send([finger])
            while true {
                try? await Task.sleep(for: .milliseconds(7))
                let now = CACurrentMediaTime() - begun
                if now > rest + long + stay { break }
                let at = min(max((now - rest) / max(long, 0.001), 0), 1) * Double(places.count - 1), index = min(Int(at), places.count - 2)
                guard index >= 0 else { continue }
                let a = places[index], b = places[index + 1], here = CGPoint(x: a.x + (b.x - a.x) * (at - Double(index)), y: a.y + (b.y - a.y) * (at - Double(index)))
                if hypot(here.x - finger.at.x, here.y - finger.at.y) > 0.4 {
                    finger.be(.moved, here)
                    let now = work()
                    Finger.send([finger])
                    (moves, sent) = (moves + 1, sent + work() - now)
                }
            }
            finger.be(.ended)
            Finger.send([finger])
            step("lifted after \(moves) moves")
            if moves > 5 { say("    written: \(moves) moves in \(short(long)) s, \(short(sent / Double(moves))) ms of work for each, \(short((work() - before) / Double(moves))) with drawing") }
            return moves
        }
        func tap(_ at: CGPoint) async { await go([at, at], 0.05) }
        func ink() -> Int { strip.page?.drawing.strokes.count ?? -1 }
        func box(_ index: Int) -> CGRect { strip.page?.drawing.strokes[index].renderBounds ?? .null }
        func picked() -> [Int]? { strip.page?.picked?.strokes }
        func shoot(_ name: String) {
            let part = CGRect(x: 0, y: 60, width: view.bounds.width, height: 330), format = UIGraphicsImageRendererFormat()
            step("picture \(name)")
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: part.size, format: format).image { _ in view.drawHierarchy(in: view.bounds.offsetBy(dx: -part.minX, dy: -part.minY), afterScreenUpdates: false) }))
        }

        /// On a printed page a circle may have no ink in it. Only one around something printed counts.
        func overPrint() async {
            let file = FileManager.default.temporaryDirectory.appending(path: "Words.pdf"), look: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 20)]
            let text = "Where does the line end?" as NSString, k = 840.0 / 595
            try! UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { context in
                context.beginPage()
                text.draw(at: CGPoint(x: 60, y: 150), withAttributes: look)
            }.write(to: file)
            let book = store.add("Print", in: nil).id, new = try! await Papers.take(file, into: book)
            store.update(book) {
                $0.pages = new.map(\.page)
                $0.prints = Dictionary(uniqueKeysWithValues: new.map { ($0.page.uuidString, $0.print) })
            }
            // Something else has been written on it before.
            let before = PKDrawing(strokes: [stroke(way([(100, 700), (300, 710)]))])
            UserDefaults.standard.set(true, forKey: "pencil")
            Finger.kind = .pencil
            let words = CGPoint(x: 60 * k + 90, y: 162 * k), end = CGPoint(x: (60 + text.size(withAttributes: look).width) * k + 14, y: words.y)
            let large = oval(words, 150, 84)
            func zero(_ at: CGPoint) -> [CGPoint] { oval(at, 20, 28, turn: 0, from: -1.2, around: 1.02, steps: 30) }
            func behind(_ at: CGPoint) -> CGPoint { CGPoint(x: at.x + 15, y: at.y + 13) }
            for far in [false, true] {
                let free = CGPoint(x: 500, y: 420), one = [CGPoint(x: 499, y: 412), CGPoint(x: 501, y: 428)], small = oval(free, 28, 28, turn: 0, from: -1.2, around: 1.02, steps: 40)
                for (name, inside, around, dot, meant) in [
                    ("around words, tapped on its line", [], large, large[20], true), ("around words, tapped inside", [], large, words, true),
                    ("a 0 with a point behind it, on empty paper", [], zero(free), behind(free), false),
                    ("a 0 with a point behind it, right behind the words", [], zero(end), behind(end), false),
                    ("a dot in a circle on empty paper", [], oval(free, 40, 36), free, false),
                    ("a 1 in a circle, tapped on its line", one, small, small[10], true), ("a 1 in a circle, tapped inside", one, small, CGPoint(x: free.x + 6, y: free.y), true),
                    ("a 1 in a circle with a point behind it", one, small, CGPoint(x: free.x + 22, y: free.y + 13), false),
                ] as [(String, [CGPoint], [CGPoint], CGPoint, Bool)] {
                    for _ in 0 ..< 3 {
                        try! Disk.write(before.dataRepresentation(), to: Disk.ink(book, new[0].page))
                        open(book)
                        await wait(0.6)
                        if ink() == 1 { break }
                    }
                    desk.pick(.pen)
                    if far { desk.zoom(closer: false) }
                    await wait(1.2)
                    if !inside.isEmpty {
                        await go(inside, 0.15)
                        part()
                        await wait(0.25)
                    }
                    await go(around, 0.4)
                    part()
                    await wait(0.25)
                    await tap(dot)
                    await wait(0.5)
                    part()
                    if name.hasSuffix("words"), !far { shoot(name) }
                    let few = inside.isEmpty ? 1 : 2
                    let right = meant ? picked() == Array(1 ..< few) && ink() == few : picked() == nil && ink() == few + 2
                    say("\(name)\(far ? ", far" : "") (zoom \(short(Double(strip.page?.canvas.zoomScale ?? 0)))): \(ink()) strokes, \(picked() == nil ? "nothing" : "a circle") picked")
                    check(right, "\(name)\(far ? ", far" : "")")
                }
            }
        }
        if CommandLine.arguments.contains("print") {
            await overPrint()
            return say("circles: \(wrong) things wrong")
        }

        for (name, pencil, kind, tool, zoom, board, dark) in [
            ("Pencil", true, UITouch.TouchType.pencil, Tool.pen, 1.0, false, false), ("Pencil, near", true, .pencil, .pen, 2.2, false, false), ("Pencil, far", true, .pencil, .pen, 0.6, false, false),
            ("fountain pen, dark paper", true, .pencil, .fountain, 1, false, true), ("whiteboard", true, .pencil, .pen, 1, true, false), ("finger that writes", false, .direct, .pen, 1, false, false),
        ].filter({ one in !CommandLine.arguments.contains("near") && !CommandLine.arguments.contains("other") || (CommandLine.arguments.contains("near") ? CommandLine.arguments.contains("one") ? ["Pencil"] : ["Pencil, near", "Pencil, far"] : ["fountain pen, dark paper", "whiteboard", "finger that writes"]).contains(one.0) }) {
            UserDefaults.standard.set(pencil, forKey: "pencil")
            Finger.kind = kind
            let shift = board ? CGPoint(x: Board.size.width / 2 - 400, y: Board.size.height / 2 - 350) : .zero
            let book = board ? store.add("Board", in: nil, board: true).id : make(2, down: true)
            for page in store[book]?.pages ?? [] { try! Disk.write(words(1, shift: shift).dataRepresentation(), to: Disk.ink(book, page)) }
            func fresh() async {
                // The page that was open before may still save its own ink over this one.
                for _ in 0 ..< 3 {
                    try! Disk.write(words(1, shift: shift).dataRepresentation(), to: Disk.ink(book, store[book]!.pages[0]))
                    open(book)
                    await wait(0.6)
                    if ink() == 30 { break }
                    say("  opened with \(ink()) strokes, once more")
                }
                if dark { desk.lay(.squares, .dark) }
                desk.pick(tool)
                await wait(1)
                if zoom > 1 { strip.page?.magnify(around: CGPoint(x: 220, y: 300)); await wait(1.2) } else if zoom < 1 { desk.zoom(closer: false); await wait(1.2) }
                Offers.all = []
            }
            await fresh()
            guard strip.page != nil else { check(false, "\(name): no page"); continue }
            let near = strip.page!.canvas.zoomScale, first = box(6), around = oval(CGPoint(x: first.midX, y: first.midY), 150, 84), on = around[20], count = ink()
            say("\(name): zoom \(short(near)), \(count) strokes")

            // Tapped a moment later, on its line; then carried with a second touch.
            await go(around, 0.6)
            part()
            if pencil { check(ink() == count + 1, "\(name): \(ink()) strokes after the circle") }
            await wait(0.35)
            check(ink() == count + 1, "\(name): \(ink()) strokes, 0.35 s after the circle")
            if name == "Pencil" { shoot("circled") }
            await tap(on)
            let tapped = CACurrentMediaTime()
            if name == "Pencil" || dark && !CommandLine.arguments.contains("pause") {
                for moment in [0.06, 0.16, 0.28, 0.5] {
                    await wait(max(tapped + moment - CACurrentMediaTime(), 0.001))
                    shoot("\(name): \(Int((CACurrentMediaTime() - tapped) * 1000)) ms after the tap")
                }
            } else {
                // How long nothing else could happen after the tap.
                var last = CACurrentMediaTime(), pause = 0.0
                while last < tapped + 0.4 {
                    await wait(0.005)
                    let now = CACurrentMediaTime()
                    (pause, last) = (max(pause, now - last), now)
                }
                say("\(name): the longest pause after the tap is \(Int(pause * 1000)) ms")
                check(pause < 0.1, "\(name): the tap holds everything up")
            }
            part()
            check(ink() == count && picked() == [6], "\(name): tapped on its line: \(ink()) strokes, \(picked().map { "\($0)" } ?? "nothing") picked")
            // Pictures can take longer than the menu waits.
            check(Offers.all.allSatisfy { $0.at - tapped > 0.6 }, "\(name): the menu came at once")
            Offers.all = []
            let inside = CGPoint(x: first.midX, y: first.midY + 20), far = CGPoint(x: 60, y: 45)
            await go([inside, CGPoint(x: inside.x + far.x, y: inside.y + far.y)], 0.3, stay: 0.1)
            let dropped = CACurrentMediaTime()
            await wait(0.5)
            part()
            var now = box(6)
            check(ink() == count && abs(now.midX - first.midX - far.x) < 1.5 && abs(now.midY - first.midY - far.y) < 1.5, "\(name): carried by \(short(now.midX - first.midX)) \(short(now.midY - first.midY)) and not 60 45")
            check(Offers.all.count == 1 && Offers.all[0].name == "picked" && picked() == [6], "\(name): after it was put down: \(Offers.all.map(\.name)), \(picked() ?? []) picked")
            if let one = Offers.all.first { say("\(name): the menu came \(Int((one.at - dropped) * 1000)) ms after it was put down") }
            if name == "Pencil" { shoot("put down") }
            // Beside it: it lets go, and the pen writes again.
            await tap(CGPoint(x: first.midX, y: first.midY + 190))
            await wait(0.4)
            check(picked() == nil && ink() == count, "\(name): a tap beside it: \(ink()) strokes")
            await go([CGPoint(x: first.midX, y: first.midY + 180), CGPoint(x: first.midX + 60, y: first.midY + 190)], 0.25)
            await wait(1)
            part()
            check(ink() == count + 1, "\(name): the pen doesn't write any more: \(ink())")
            desk.undo()
            await wait(0.4)
            desk.undo()
            await wait(0.6)
            now = box(6)
            check(ink() == count && abs(now.midX - first.midX) < 1 && abs(now.midY - first.midY) < 1, "\(name): undo gives \(ink()) strokes, off by \(short(now.midX - first.midX))")

            // Later, inside, and then nothing: the menu comes by itself.
            await fresh()
            await go(around, 0.6)
            part()
            await wait(1.9)
            await tap(CGPoint(x: first.midX - 10, y: first.midY + 24))
            await wait(1.1)
            part()
            check(ink() == count && picked() == [6] && Offers.all.map(\.name) == ["picked"], "\(name): tapped inside, later: \(ink()) strokes, \(picked() ?? []), \(Offers.all.map(\.name))")

            // Held on the line, and moved without lifting.
            await fresh()
            await go(around, 0.6)
            part()
            await wait(0.4)
            await go([on, CGPoint(x: on.x + far.x, y: on.y + far.y)], 0.3, rest: 0.6, stay: 0.1)
            await wait(0.6)
            part()
            now = box(6)
            let direct = !board && pencil || board
            if direct { check(ink() == count && abs(now.midX - first.midX - far.x) < 1.5 && abs(now.midY - first.midY - far.y) < 1.5 && picked() == [6], "\(name): held and moved: \(ink()) strokes, by \(short(now.midX - first.midX)) \(short(now.midY - first.midY)), \(picked() ?? []) picked") } else { say("\(name): held and moved: \(ink()) strokes of \(count)") }
            if direct {
                await go([CGPoint(x: now.midX, y: now.midY + 20), CGPoint(x: now.midX - 30, y: now.midY + 50)], 0.3, stay: 0.1)
                await wait(0.6)
                part()
                check(ink() == count && abs(box(6).midX - now.midX + 30) < 1.5, "\(name): and once more: by \(short(box(6).midX - now.midX))")
                // Undo while it is still circled.
                desk.undo()
                await wait(0.5)
                desk.undo()
                await wait(0.5)
                check(ink() == count && abs(box(6).midX - first.midX) < 1 && picked() == nil, "\(name): undo after both: off by \(short(box(6).midX - first.midX))")
            }
            // Held and lifted.
            await fresh()
            await go(around, 0.6)
            part()
            await wait(0.4)
            await go([on, on], 0.01, rest: 0.6)
            await wait(1.1)
            part()
            check(ink() == count && picked() == [6] && Offers.all.map(\.name) == ["picked"], "\(name): held and lifted: \(ink()) strokes, \(picked() ?? []), \(Offers.all.map(\.name))")

            // What is only writing.
            await fresh()
            await go(oval(CGPoint(x: first.midX, y: first.midY + 60), 40, 36), 0.4)
            part()
            await wait(0.3)
            await tap(CGPoint(x: first.midX, y: first.midY + 60))
            await wait(0.8)
            part()
            check(ink() == count + 2 && picked() == nil, "\(name): a dot in an empty circle: \(ink()) strokes")
            await fresh()
            await go(around, 0.6)
            part()
            await wait(0.3)
            await go([on, CGPoint(x: on.x - 50, y: on.y + 30)], 0.3)
            await wait(0.8)
            part()
            check(ink() == count + 2 && picked() == nil, "\(name): a line that begins on the circle: \(ink()) strokes")
            await go([CGPoint(x: first.midX, y: first.midY + 200), CGPoint(x: first.midX + 1, y: first.midY + 200)], 0.05, rest: 0.6)
            await wait(0.8)
            part()
            check(ink() == count + 3 && picked() == nil, "\(name): a dot that is held elsewhere: \(ink()) strokes")
        }
        // A Pencil that doesn't feel the hand: that is found out with the first line, which may be the circle.
        if !CommandLine.arguments.contains("other") {
            UserDefaults.standard.set(true, forKey: "pencil")
            Finger.kind = .pencil
            Offers.numb = true
            let book = make(1, down: true)
            try! Disk.write(words(1).dataRepresentation(), to: Disk.ink(book, store[book]!.pages[0]))
            open(book)
            desk.pick(.pen)
            await wait(1)
            let first = box(6), around = oval(CGPoint(x: first.midX, y: first.midY), 150, 84)
            // The app wants more than 20 points before it is sure, and a busy Mac moves the Pencil only 20 times a second.
            await go(around, 2)
            part()
            await wait(0.3)
            await tap(around[20])
            await wait(0.8)
            part()
            check(Pen.plain && picked() == [6] && ink() == 30, "a Pencil without pressure: plain \(Pen.plain), \(ink()) strokes, \(picked().map { "\($0)" } ?? "nothing") picked")
            await tap(CGPoint(x: first.midX, y: first.midY + 190))
            await wait(0.4)
            let page = strip.page
            let held = page?.canvas.tool as? PKInkingTool
            // Without pressure the pen is PencilKit's even line, see `Pen.tool`.
            check(picked() == nil && page?.canvas.drawingGestureRecognizer.isEnabled == true && held?.inkType == Pen.tool(.pen, .black).inkType, "a Pencil without pressure: afterwards \(picked()?.count ?? 0) picked, writing \(page?.canvas.drawingGestureRecognizer.isEnabled == true ? "on" : "off"), \(held?.inkType.rawValue ?? "no pen")")
        }
        say("circles: \(wrong) things wrong")
    }
}
