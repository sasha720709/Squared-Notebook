import PencilKit
import SwiftUI
import UIKit

/// Stands in for the cloud: it gives codes, each only good until the next. "claude" has the real one, on this Mac.
enum Calls {
    static let on = !CommandLine.arguments.contains("claude") && !CommandLine.arguments.contains("vault")
    /// As if the app wasn't on the screen.
    static var away = false
    /// There is no Keychain for this small program.
    static var secrets: [String: String] = [:]
    static var codes = 0, others: [String] = []
    @MainActor static func answer(_ path: String, _ method: String) async throws -> [String: Any] {
        guard path == "/app/code" else { others.append(method + " " + path); return [:] }
        codes += 1
        let mine = "ABCD234\(codes % 10)"
        try? await Task.sleep(for: .seconds(0.3))
        return ["code": mine]
    }
}

extension Try {
    /// The places that the AI points at: do light and words lie where they should, and does everything else on the page go on working?
    func marks() async {
        Key.allow(.claude, true)
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        high = true
        /// Lines of made-up words, with room on the right.
        func notes(_ seed: Int, lines: Int = 16, shift: CGPoint = .zero) -> PKDrawing {
            var all: [PKStroke] = [], next = UInt64(seed * 7919 + 13)
            func dice(_ from: Double, _ to: Double) -> Double {
                next = next &* 6364136223846793005 &+ 1442695040888963407
                return from + Double(next >> 33) / Double(UInt64(1) << 31) * (to - from)
            }
            for line in 0..<lines {
                var x = 60.0
                let y = 110 + Double(line) * 62, end = dice(430, 700)
                while x < end {
                    let wide = dice(24, 74), high = dice(6, 12)
                    all.append(PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<24).map { step in
                        let part = Double(step) / 23
                        return PKStrokePoint(location: CGPoint(x: shift.x + x + part * wide, y: shift.y + y + sin(part * wide / 3.4) * high), timeOffset: part, size: CGSize(width: 2.6, height: 2.6), opacity: 1, force: 1, azimuth: 0, altitude: 1)
                    }, creationDate: Date(timeIntervalSinceReferenceDate: 700_000_000 + Double(all.count) * 0.7 + Double(seed) * 5000))))
                    x += wide + 15
                }
            }
            return PKDrawing(strokes: all)
        }
        let words = ["The sign is wrong here: it should be a minus", "Right", "כאן חסר סימן מינוס, ולכן התוצאה שונה", "Forgotten: + C", "Здесь потерян множитель 2", "This follows from line 2, but only for x > 0, so say that first"]
        let kinds = ["mistake", "right", "mistake", "note"]
        /// Points at strokes of the open page, about as exactly as a model does.
        func point(_ boxes: [CGRect]) async -> String {
            guard let book = desk.notebook, let sight = desk.sight() else { return "no sight" }
            var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book)
            shelf.sight = sight
            let across = sight.size.width / sight.area.width, down = sight.size.height / sight.area.height
            let places: [[String: Any]] = boxes.enumerated().map { index, box in
                ["left": (box.minX - sight.area.minX - 5) * across, "top": (box.minY - sight.area.minY - 4) * down, "right": (box.maxX - sight.area.minX + 3) * across, "bottom": (box.maxY - sight.area.minY + 6) * down,
                 "words": words[index % words.count], "kind": kinds[index % kinds.count]]
            }
            return await shelf.act("point", ["places": places]) { _ in }
        }
        func box(_ stroke: PKStroke) -> CGRect { stroke.renderBounds }

        /// Light on its stroke, words of the right size on the page, and the pages beside it without any.
        func lie(_ name: String, _ meant: [CGRect]) {
            guard let page = strip.page else { return check(false, "\(name): no page") }
            check(page.signs.allSatisfy { sign in sign.words.subviews.allSatisfy { $0.layer.contentsScale >= view.traitCollection.displayScale * 1.19 } }, "\(name): the words aren't sharp: \(page.signs.flatMap { $0.words.subviews.map(\.layer.contentsScale) })")
            let all = page.whole(in: strip), near = all.width / page.size.width, part = min(max(near, 0.6, 0.8 * min(Double(desk.zoom) / 100, 1)), 1.2)
            check(page.signs.count == meant.count && page.signs.map(\.remark.id) == desk.remarks(page.id).map(\.id), "\(name): \(page.signs.count) signs, \(desk.remarks(page.id).count) marks and not \(meant.count)")
            var hides = 0
            for (sign, box) in zip(page.signs, meant) {
                let light = sign.light.convert(sign.light.path?.boundingBox ?? .zero, to: strip.layer), there = CGRect(x: all.minX + box.minX * near, y: all.minY + box.minY * near, width: box.width * near, height: box.height * near)
                check(light.insetBy(dx: -1, dy: -1).contains(there) && light.width < there.width + 14 * near && light.height < there.height + 14 * near, "\(name): light at \(light.integral), ink at \(there.integral)")
                let at = sign.words.convert(sign.words.bounds, to: strip)
                check(abs(at.width / sign.words.bounds.width - part) < 0.02, "\(name): words \(short(at.width / sign.words.bounds.width)) as large and not \(short(part))")
                check(all.insetBy(dx: -1, dy: -1).contains(at), "\(name): words at \(at.integral), page at \(all.integral)")
                check(hypot(at.midX - all.minX - sign.place.midX * near, at.midY - all.minY - sign.place.midY * near) < 1, "\(name): the words are seen at \(at.integral) and tapped somewhere else")
                hides += page.drawing.strokes.filter { let both = $0.renderBounds.intersection(sign.place); return !both.isNull && both.width * both.height > 30 }.count
            }
            for (one, other) in zip(page.signs, page.signs.dropFirst()) { check(!one.place.intersects(other.place), "\(name): two words lie over each other") }
            for one in alive() where one.view !== page { check(one.view.signs.count == desk.remarks(one.view.id).count, "\(name): page \(one.index) shows \(one.view.signs.count) marks and not \(desk.remarks(one.view.id).count)") }
            say("\(name): zoom \(desk.zoom), \(page.signs.count) signs, ink under words \(hides)")
        }
        /// The darkest point there, or the lightest.
        func darkest(_ image: UIImage, _ box: CGRect, light: Bool = false) -> Int {
            guard let piece = image.cgImage?.cropping(to: box.integral) else { return -1 }
            var bytes = [UInt8](repeating: 255, count: piece.width * piece.height * 4)
            bytes.withUnsafeMutableBytes { room in
                let context = CGContext(data: room.baseAddress, width: piece.width, height: piece.height, bitsPerComponent: 8, bytesPerRow: piece.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                context?.draw(piece, in: CGRect(x: 0, y: 0, width: piece.width, height: piece.height))
            }
            let all = stride(from: 0, to: bytes.count, by: 4).map { Int(bytes[$0]) }
            return (light ? all.max() : all.min()) ?? -1
        }
        func shoot(_ name: String, _ part: CGRect? = nil) {
            let format = UIGraphicsImageRendererFormat(), part = part ?? view.bounds
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: part.size, format: format).image { _ in view.drawHierarchy(in: view.bounds.offsetBy(dx: -part.minX, dy: -part.minY), afterScreenUpdates: false) }))
        }
        /// A notebook with notes on every page.
        func written(_ count: Int, down: Bool, wide: Set<Int> = []) -> UUID {
            let book = make(count, down: down, wide: wide)
            for (index, page) in (store[book]?.pages ?? []).enumerated() { try! Disk.write(notes(index, lines: wide.contains(index) ? 11 : 16).dataRepresentation(), to: Disk.ink(book, page)) }
            return book
        }

        // "quick": only where they lie, the paper that changes its colour, and the pictures.
        let phone = Phone.here, quick = CommandLine.arguments.contains("quick")
        if !phone {
            // Where they lie, while the pages move.
            for down in quick ? [true] : [true, false] {
                let name = down ? "down" : "side", book = written(4, down: down, wide: [2])
                open(book)
                await wait(1.2)
                guard let strokes = strip.page?.drawing.strokes, strokes.count > 60 else { check(false, "no notes"); continue }
                let meant = [4, 17, 30, 44, 58].map { box(strokes[$0]) }, before = Export.picture(store[book]!, store[book]!.pages[0], scale: 1).pngData()
                let said = await point(meant)
                check(said == "5 marked.", "\(name): it says \(said)")
                await wait(0.8)
                lie("\(name), pointed", meant)
                if down { shoot("marks on a page") }
                check(Export.picture(store[book]!, store[book]!.pages[0], scale: 1).pngData() == before, "\(name): the marks are in the exported page")
                strip.page?.magnify(around: CGPoint(x: 300, y: 500))
                await wait(1.2)
                lie("\(name), twice as near", meant)
                if down { shoot("twice as near") }
                await scroll(by: 260)
                lie("\(name), scrolled near", meant)
                desk.fitWidth()
                await wait(1.2)
                desk.zoom(closer: false)
                await wait(1)
                desk.zoom(closer: false)
                await wait(1)
                lie("\(name), further away", meant)
                if down { shoot("further away") }
                desk.fitWidth()
                await wait(1)
                desk.go(to: 2)
                await wait(1.2)
                let others = strip.page.map { page in [3, 20, 31].map { box(page.drawing.strokes[$0]) } } ?? []
                _ = await point(others)
                await wait(0.6)
                lie("\(name), another page, sideways", others)
                desk.go(to: 3)
                await wait(1)
                lie("\(name), a page without marks", [])
                desk.go(to: 0)
                await wait(1.2)
                lie("\(name), back again", meant)
                strip.frame = CGRect(x: 0, y: 0, width: 620, height: 700)
                strip.layoutIfNeeded()
                await wait(1.2)
                lie("\(name), a smaller window", meant)
                strip.frame = view.bounds
                strip.layoutIfNeeded()
                await wait(0.8)
                let kept = desk.remarks.count
                open(book)
                await wait(1.2)
                check(desk.remarks.count == kept && kept == 8, "\(name): \(desk.remarks.count) marks after opening it again, and \(kept) before")
                lie("\(name), opened again", meant)
                // The place is written anew elsewhere: another look replaces what was said.
                _ = await point([meant[0]])
                await wait(0.6)
                lie("\(name), pointed again", [meant[0]])
                desk.clearRemarks()
                await wait(0.6)
                lie("\(name), cleared", [])
                check(desk.remarks.count == 3, "\(name): the marks of the other page went too")
            }
            // Buttons that float over the top of the page: no words are under them where it begins.
            let bar = 60.0
            for down in [true, false] {
                let name = down ? "floating, down" : "floating, side", book = written(2, down: down)
                open(book)
                desk.cover(bar, afloat: bar)
                await wait(1.2)
                guard let page = strip.page, page.drawing.strokes.count > 60 else { check(false, "\(name): no notes"); continue }
                check(abs(page.whole(in: strip).minY) < 1, "\(name): the page begins at \(short(page.whole(in: strip).minY))")
                // The first line: at its beginning, in its middle and at its end.
                let first = page.drawing.strokes.filter { $0.renderBounds.midY < 140 }, meant = [first[0], first[first.count / 2], first[first.count - 1]].map(box)
                _ = await point(meant)
                await wait(0.8)
                lie(name, meant)
                let head = Double(strip.safeAreaInsets.top) + bar, glass = [CGRect(x: 0, y: 0, width: strip.bounds.width, height: head), CGRect(x: 0, y: head, width: 110, height: 50)]
                for sign in page.signs {
                    let at = sign.words.convert(sign.words.bounds, to: strip)
                    check(!glass.contains { $0.intersects(at) }, "\(name): words at \(at.integral), under the buttons that end at \(short(head))")
                }
                if down { shoot("words clear of the buttons", CGRect(x: 0, y: 0, width: strip.bounds.width, height: 420)) }
            }

            // Taps and lines, with made-up fingers and a made-up Pencil.
            let book = written(2, down: true)
            func fresh(_ pencil: Bool, _ tool: Tool) async -> [CGRect] {
                UserDefaults.standard.set(pencil, forKey: "pencil")
                for (index, page) in (store[book]?.pages ?? []).enumerated() { try! Disk.write(notes(index).dataRepresentation(), to: Disk.ink(book, page)) }
                Remark.keep([], book)
                store.update(book, quietly: true) { $0.things = nil }
                open(book)
                desk.pick(tool)
                await wait(1)
                let meant = strip.page.map { page in [4, 30].map { box(page.drawing.strokes[$0]) } } ?? []
                _ = await point(meant)
                await wait(1.7)
                return meant
            }
            func middle(_ index: Int) -> CGPoint {
                guard let page = strip.page, page.signs.indices.contains(index) else { return .zero }
                let words = page.signs[index].words
                return words.convert(CGPoint(x: words.bounds.midX, y: words.bounds.midY), to: nil)
            }
            func state() -> (ink: Int, marks: Int, things: Int) { (strip.page?.drawing.strokes.count ?? -1, desk.remarksHere, strip.page?.things.count ?? -1) }
            func tap(_ at: CGPoint, _ kind: UITouch.TouchType) async {
                Finger.kind = kind
                await play([Glide(from: at, to: at, long: 0.02)])
                await wait(1.2)
            }
            func line(_ at: CGPoint, _ kind: UITouch.TouchType, _ way: CGPoint = CGPoint(x: 90, y: 14)) async {
                Finger.kind = kind
                await play([Glide(from: CGPoint(x: at.x - way.x / 2, y: at.y - way.y / 2), to: CGPoint(x: at.x + way.x / 2, y: at.y + way.y / 2), long: 0.35)])
                await wait(1.2)
            }
            for (name, pencil, kind, tools) in quick ? [] : [("finger beside a Pencil", true, UITouch.TouchType.direct, [Tool.pen, .marker, .eraser, .lasso, .note]), ("Pencil", true, .pencil, [.pen, .fountain, .brush, .eraser, .lasso, .note, .shape, .text]), ("finger that writes", false, .direct, [.pen, .marker, .eraser, .lasso, .note])] {
                for tool in tools {
                    _ = await fresh(pencil, tool)
                    let before = state()
                    await tap(middle(0), kind)
                    let after = state()
                    say("\(name), \(tool.rawValue), tap on words: ink \(before.ink) to \(after.ink), marks \(before.marks) to \(after.marks), things \(before.things) to \(after.things)")
                    check(before.marks == 2 && after.marks == 1 && after.things == before.things && (after.ink == before.ink || tool == .eraser), "\(name), \(tool.rawValue): a tap on the words")
                }
            }
            for (name, pencil, kind) in quick ? [] : [("Pencil", true, UITouch.TouchType.pencil), ("finger that writes", false, .direct)] {
                let meant = await fresh(pencil, .pen)
                var before = state()
                await line(middle(1), kind)
                await wait(1)
                var after = state()
                say("\(name), line over words: ink \(before.ink) to \(after.ink), marks \(before.marks) to \(after.marks)")
                check(after.ink == before.ink + 1 && after.marks == 2, "\(name): a line over the words")
                if pencil { shoot("a line over the words") }
                // The dot of an i, right after what was written.
                before = state()
                Finger.kind = kind
                await play([Glide(from: CGPoint(x: middle(1).x - 30, y: middle(1).y - 8), to: CGPoint(x: middle(1).x - 26, y: middle(1).y + 16), long: 0.15)])
                await wait(0.35)
                await play([Glide(from: CGPoint(x: middle(1).x - 28, y: middle(1).y - 14), to: CGPoint(x: middle(1).x - 28, y: middle(1).y - 14), long: 0.02)])
                await wait(1.4)
                after = state()
                say("\(name), an i over words: ink \(before.ink) to \(after.ink), marks \(before.marks) to \(after.marks)")
                check(after.ink == before.ink + 2 && after.marks == 2, "\(name): the dot of an i over the words")
                // Written where it points: that one goes, the other stays, and undo knows nothing of it.
                before = state()
                guard let page = strip.page else { continue }
                let all = page.whole(in: strip), near = all.width / page.size.width
                await line(strip.convert(CGPoint(x: all.minX + meant[0].midX * near, y: all.minY + meant[0].midY * near), to: nil), kind, CGPoint(x: 60, y: 40))
                await wait(2.5)
                desk.flush()
                await wait(0.6)
                after = state()
                say("\(name), written at the place: ink \(before.ink) to \(after.ink), marks \(before.marks) to \(after.marks)")
                check(after.ink == before.ink + 1 && after.marks == 1, "\(name): written where it points")
                desk.undo()
                await wait(0.8)
                // Undo ends its groups with the events of a Mac, and made-up fingers are none: here it takes back all lines at once.
                check(state().ink < after.ink && state().marks == 1, "\(name): undo gives \(state())")
            }
            UserDefaults.standard.set(true, forKey: "pencil")
            Finger.kind = .direct

            // A full page: how long does it take?
            let full = make(2, down: true), many = (0..<8).flatMap { notes($0, lines: 17, shift: CGPoint(x: Double($0 % 3) * 9, y: Double($0) * 5)).strokes }
            for page in store[full]?.pages ?? [] { try! Disk.write(PKDrawing(strokes: many).dataRepresentation(), to: Disk.ink(full, page)) }
            open(full)
            await wait(2)
            if let page = strip.page {
                let strokes = page.drawing.strokes, eight = (0..<8).map { box(strokes[$0 * strokes.count / 9]) }
                var start = CACurrentMediaTime()
                _ = await point(eight)
                say("\(strokes.count) strokes: pointed in \(short((CACurrentMediaTime() - start) * 1000)) ms")
                await wait(1)
                start = CACurrentMediaTime()
                for _ in 0..<100 { page.scrollViewDidZoom(page.canvas) }
                say("a step of zooming with 8 marks: \(short((CACurrentMediaTime() - start) * 10)) ms")
                start = CACurrentMediaTime()
                let ink = Remark.places(page.drawing), gone = page.signs.filter { Remark.ink(ink, in: $0.remark.box) != $0.remark.ink }
                say("looking whether something was written there: \(short((CACurrentMediaTime() - start) * 1000)) ms, \(gone.count) gone")
                check(gone.isEmpty, "\(gone.count) marks would go though nothing was written")
            }

            // Over print the highlighter is multiplied with the page: not so what is said about it.
            let sheet = CGRect(x: 0, y: 0, width: 595, height: 842), file = FileManager.default.temporaryDirectory.appending(path: "Sheet.pdf")
            try! UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
                context.beginPage()
                (String(repeating: "What is printed stays dark. ", count: 130) as NSString).draw(in: sheet.insetBy(dx: 40, dy: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
            }.write(to: file)
            let print = store.add("Print", in: nil).id, new = try! await Papers.take(file, into: print)
            store.update(print) {
                $0.pages = new.map(\.page)
                $0.prints = Dictionary(uniqueKeysWithValues: new.map { ($0.page.uuidString, $0.print) })
            }
            let light = PKStroke(ink: PKInk(.marker, color: Ink.color(Ink.lights[0])), path: PKStrokePath(controlPoints: (0...30).map {
                PKStrokePoint(location: CGPoint(x: 70 + Double($0) * 22, y: 200), timeOffset: Double($0) / 30, size: CGSize(width: 36, height: 36), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: .now))
            for page in new { try! Disk.write(PKDrawing(strokes: [light]).dataRepresentation(), to: Disk.ink(print, page.page)) }
            open(print)
            desk.pick(.marker)
            await wait(2)
            if let page = strip.page {
                check(await point([CGRect(x: 60, y: 300, width: 320, height: 26), CGRect(x: 120, y: 620, width: 200, height: 26)]) == "2 marked.", "nothing is marked on a printed page")
                await wait(1.2)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
                for sign in page.signs {
                    let at = sign.words.convert(CGPoint(x: 5, y: sign.words.bounds.midY), to: view), tone = color(image, at)
                    check(tone.count >= 3 && tone.prefix(3).allSatisfy { $0 > 245 }, "print: the words are \(tone) and not white, soaked \(page.soaked)")
                }
                say("print: soaked \(page.soaked), \(page.signs.count) signs")
                check(page.soaked, "the highlighter isn't multiplied, so this says nothing")
                shoot("print, with a highlighter")
            }

            // Whiteboard and dark paper.
            let board = store.add("Board", in: nil, board: true).id
            try! Disk.write(notes(3, lines: 8, shift: CGPoint(x: Board.size.width / 2 - 380, y: Board.size.height / 2 - 300)).dataRepresentation(), to: Disk.ink(board, store[board]!.pages[0]))
            open(board)
            await wait(1.2)
            if let page = strip.page {
                let meant = [2, 14, 25].map { box(page.drawing.strokes[$0]) }
                check(await point(meant) == "3 marked.", "nothing is marked on a whiteboard")
                await wait(0.8)
                lie("whiteboard", meant)
                shoot("whiteboard")
            }
            let night = written(1, down: true)
            store.update(night) { $0.sheets = nil }
            open(night)
            desk.lay(.squares, .dark)
            await wait(1)
            if let page = strip.page {
                let meant = [4, 17, 30, 44].map { box(page.drawing.strokes[$0]) }
                _ = await point(meant)
                await wait(1)
                Finger.kind = .pencil
                desk.pick(.pen)
                await line(middle(0), .pencil)
                check(page.dark, "the paper isn't dark")
                shoot("dark paper, with a line over the first words")
                // Then the paper changes at once after a line, or a little later: all of the ink has to change with it.
                /// How many lines can't be seen on this paper.
                func faint() -> (count: Int, first: CGRect?) {
                    let all = page.whole(in: strip), near = all.width / page.size.width, format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
                    let lost = page.drawing.strokes.map { stroke in
                        let box = stroke.renderBounds
                        return strip.convert(CGRect(x: all.minX + box.minX * near, y: all.minY + box.minY * near, width: box.width * near, height: box.height * near), to: view)
                    }.filter { view.bounds.contains($0) && !page.signs.map { sign in sign.words.convert(sign.words.bounds, to: view) }.contains(where: $0.intersects) && (page.dark ? 255 - darkest(image, $0, light: true) : darkest(image, $0)) > 110 }
                    return (lost.count, lost.first?.integral)
                }
                desk.clearRemarks()
                for (index, pause) in [0.0, 0.5, 1.1, 1.2, 1.25, 1.3, 1.4, 1.6, 2.0].enumerated() {
                    for tint in [Tint.blue, .dark] {
                        // The made-up Pencil presses always the same. Once the app has noticed, PencilKit writes, which begins
                        // too late on a Mac for so short a line.
                        Pen.plain = false
                        desk.pick(.pen)
                        let all = page.whole(in: strip), before = page.drawing.strokes.count
                        await play([Glide(from: strip.convert(CGPoint(x: all.minX + 300, y: all.minY + 78 + Double(index) * 3), to: nil), to: strip.convert(CGPoint(x: all.minX + 380, y: all.minY + 82 + Double(index) * 3), to: nil), long: 0.3)])
                        await wait(pause)
                        desk.lay(.squares, tint)
                        await wait(1.6)
                        let now = faint()
                        say("\(tint.rawValue) paper \(pause) s after a line: \(now.count) of \(page.drawing.strokes.count) lines can't be seen\(now.first.map { ", the first at \($0)" } ?? "")")
                        check(now.count == 0, "ink stays in the colours of the other paper")
                        check(page.drawing.strokes.count == before + 1, "a line is missing")
                        if index == 4 || now.count > 0 { shoot("\(tint.rawValue) paper, \(pause) s after a line") }
                    }
                }
            }
            Finger.kind = .direct
            desk.close()
            desk.strip.removeFromSuperview()
        }

        // The whole notebook, with the line below the page.
        func put(_ all: some View, _ size: CGSize, _ language: String = "en", dark: Bool = false) -> UIViewController {
            let right = ["he", "ar"].contains(language)
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk())
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 600 ? .compact : .regular
            host.traitOverrides.userInterfaceStyle = dark ? .dark : .light
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            return host
        }
        func away(_ host: UIViewController) {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        func shot(_ host: UIViewController, _ part: CGRect? = nil) -> UIImage {
            let format = UIGraphicsImageRendererFormat(), part = part ?? host.view.bounds
            format.scale = 1
            return UIGraphicsImageRenderer(size: part.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds.offsetBy(dx: -part.minX, dy: -part.minY), afterScreenUpdates: false) }
        }
        func row(_ name: String, _ some: [UIImage]) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let wide = some.reduce(0) { $0 + $1.size.width + 8 }, tall = some.map(\.size.height).max() ?? 1
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: wide, height: tall), format: format).image { _ in
                var x = 0.0
                for one in some { one.draw(at: CGPoint(x: x, y: 0)); x += one.size.width + 8 }
            }))
        }
        Voices.on()
        let lecture = written(3, down: !phone)
        store.update(lecture) { $0.name = "Lecture 5" }
        for (size, languages) in phone ? [(CGSize(width: 393, height: 760), ["en", "he"]), (CGSize(width: 320, height: 568), ["de", "ru"])] : [(CGSize(width: 1180, height: 820), ["en"]), (CGSize(width: 420, height: 800), ["de", "ru", "he"])] {
            var some: [UIImage] = []
            for (index, language) in languages.enumerated() {
                let host = put(NavigationStack { NotebookView(id: lecture, path: .constant([.notebook(lecture)])).id(lecture) }, size, language, dark: index == 1)
                await wait(1.2)
                guard let open = Desk.opened.last else { check(false, "no desk"); away(host); continue }
                desk = open
                let meant = strip.page.map { page in [4, 17, 30].map { box(page.drawing.strokes[$0]) } } ?? []
                _ = await point(meant)
                await wait(1.2)
                some.append(shot(host))
                let line = Voices.of(host.view).filter { $0.name.hasPrefix("Marks on the page") || $0.name == "Clear" }
                say("\(Int(size.width)) wide, \(language): \(open.remarksHere) marks here, writing \(open.writing), the line: \(line.map { "\($0.name) \($0.box.integral)" })")
                check(language != "en" || line.count == 2, "the line about the marks isn't there")
                open.togglePanel()
                await wait(3)
                some.append(shot(host))
                open.togglePanel()
                await wait(0.8)
                if language == "en", let clear = Voices.of(host.view).last(where: { $0.name == "Clear" }) {
                    Finger.kind = .direct
                    await play([Glide(from: CGPoint(x: clear.box.midX, y: clear.box.midY), to: CGPoint(x: clear.box.midX, y: clear.box.midY), long: 0.05)])
                    await wait(1)
                    say("a tap on Clear leaves \(open.remarksHere) marks, the line: \(Voices.of(host.view).filter { $0.name.hasPrefix("Marks on the page") }.count)")
                }
                away(host)
                await wait(0.5)
            }
            row("the notebook, \(Int(size.width)) wide: \(languages.joined(separator: ", ")), without and with the answers", some)
        }
        desk = Desk()
        guard !phone else { return say("marks: \(wrong) things wrong") }

        // Settings: the switch, the code, and how often a new one is asked for.
        for (name, on, linked) in [("off", false, false), ("not connected", true, false), ("connected", true, true)] {
            var some: [UIImage] = []
            for language in name == "not connected" ? ["en", "de", "ru", "he", "ar", "fr", "es", "it"] : ["en", "de"] {
                Remote.shared.turn(on)
                Remote.shared.linked = linked
                Calls.codes = 0
                let host = put(NavigationStack { RemoteSettings() }, CGSize(width: 500, height: 640), language, dark: language == "de")
                await wait(1.2)
                some.append(shot(host))
                if on, !linked { check(Calls.codes == 1 && Remote.shared.code != nil, "\(language): \(Calls.codes) codes were asked for at once, shown \(Remote.shared.code ?? "none")") }
                away(host)
                Remote.shared.turn(false)
                await wait(0.3)
            }
            row("Connect to Claude, \(name)", some)
        }
        Remote.shared.turn(true)
        Calls.codes = 0
        let host = put(NavigationStack { RemoteSettings() }, CGSize(width: 500, height: 640))
        await wait(1)
        say("asked for a code \(Calls.codes) times, shown \(Remote.shared.code ?? "none"), other calls \(Set(Calls.others).sorted())")
        away(host)
        Remote.shared.turn(false)
        let settings = put(SettingsView(), CGSize(width: 560, height: 900))
        await wait(1.2)
        shots.append(("Settings", shot(settings)))
        away(settings)
        say("marks: \(wrong) things wrong")
    }
}
