import PencilKit
import SwiftUI
import UIKit

/// The same numbers for the same beginning.
private struct RompDice: RandomNumberGenerator {
    var s: UInt64
    init(_ seed: Int) { s = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15 &+ 1234 }
    mutating func next() -> UInt64 {
        s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var x = s
        x ^= x >> 33
        x = x &* 0xff51_afd7_ed55_8ccd
        return x ^ (x >> 33)
    }
    mutating func up(_ count: Int) -> Int { Int.random(in: 0..<max(count, 1), using: &self) }
    mutating func one<T>(_ all: [T]) -> T { all[up(all.count)] }
    mutating func chance(_ part: Double) -> Bool { Double.random(in: 0..<1, using: &self) < part }
    mutating func number(_ low: Double, _ high: Double) -> Double { Double.random(in: low..<max(high, low + 1), using: &self) }
}

extension Try {
    /// "romp": somebody who never rests. Pencil and fingers write, tap, hold and pinch anywhere, and in between pages are
    /// added, removed, turned, put in another order, copied and pasted, photos come in, notebooks are opened and closed,
    /// the window gets another size and the memory gets short. Nothing may close the app, and what is on the screen has to
    /// be what is kept. "romp 7" takes other deeds, "romp 7 600" goes on for 600 of them. Each is in the log behind "Z A".
    func romp() async {
        let given = CommandLine.arguments.compactMap { Int($0) }, seed = given.first ?? 1, most = given.count > 1 ? given[1] : 100_000
        let pulse = Pulse(), begun = CACurrentMediaTime(), usual = view.bounds
        defer { pulse.stop() }
        var dice = RompDice(seed), longest: [String: (Int, String, Int)] = [:], number = 0, count: [String: Int] = [:], troubles: [String: Int] = [:]
        UserDefaults.standard.set(News.updates.count, forKey: "news")

        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<3 {
                context.beginPage()
                ("Printed page \(page + 1), with a few words to choose" as NSString).draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.systemFont(ofSize: 18)])
            }
        }
        let file = URL.temporaryDirectory.appending(path: "Romp.pdf")
        try! pdf.write(to: file)
        func photo(_ wide: Double, _ high: Double) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: wide, height: high), format: format).image { context in
                UIColor.systemTeal.setFill()
                context.fill(CGRect(x: 0, y: 0, width: wide, height: high))
                UIColor.systemRed.setFill()
                context.fill(CGRect(x: 0, y: 0, width: wide / 2, height: high / 2))
            }
        }
        let photos = [photo(900, 600), photo(300, 1400), photo(3000, 2000)]

        func fresh(_ kind: Int) -> UUID {
            switch kind {
            case 0: return store.add("Board", in: nil, board: true).id
            case 1: return store.sketch(in: nil).id
            default: return make(kind, down: kind % 2 == 0, wide: kind == 5 ? [0, 2] : [])
            }
        }
        var book = fresh(4)
        open(book)
        await wait(1)

        /// Anywhere in the window, mostly on the page.
        func spot() -> CGPoint {
            let all = strip.convert(strip.bounds, to: nil), page = strip.page.map { strip.convert($0.whole(in: strip).intersection(strip.bounds), to: nil) } ?? all
            let room = dice.chance(0.93) && !page.isEmpty && !page.isNull ? page : all
            return CGPoint(x: dice.number(room.minX + 2, room.maxX - 2), y: dice.number(room.minY + 2, room.maxY - 2))
        }
        func near(_ at: CGPoint, _ far: Double) -> CGPoint { CGPoint(x: at.x + dice.number(-far, far), y: at.y + dice.number(-far, far)) }
        /// Each of them along its own way, for so long.
        func go(_ ways: [[CGPoint]], _ long: Double, _ kind: UITouch.TouchType) async {
            guard let window = view.window, ways.allSatisfy({ $0.count > 1 }) else { return }
            Finger.kind = kind
            let fingers = ways.enumerated().map { Finger($1[0], window, $0) }, start = CACurrentMediaTime()
            Finger.send(fingers)
            while true {
                try? await Task.sleep(for: .milliseconds(8))
                let now = CACurrentMediaTime() - start
                if now > long { break }
                for (finger, way) in zip(fingers, ways) {
                    let at = now / long * Double(way.count - 1), index = min(Int(at), way.count - 2), a = way[index], b = way[index + 1], part = at - Double(index)
                    finger.be(.moved, CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part))
                }
                Finger.send(fingers)
            }
            for finger in fingers { finger.be(.ended) }
            Finger.send(fingers)
        }
        func tap(_ at: CGPoint, _ kind: UITouch.TouchType, _ long: Double = 0.05) async { await go([[at, at]], long, kind) }

        /// What the notebook says of itself has to fit together at any moment.
        func whole(_ what: String) {
            guard let now = store[book] else { return check(false, "\(number) \(what): the notebook is gone") }
            check(!now.pages.isEmpty, "\(number) \(what): no page is left")
            check(Set(now.pages).count == now.pages.count, "\(number) \(what): a page is in it twice")
            check(desk.count == now.pages.count, "\(number) \(what): \(desk.count) pages on the screen, \(now.pages.count) kept")
            check(now.pages.indices.contains(desk.at), "\(number) \(what): page \(desk.at) of \(now.pages.count)")
            let keys = Set(now.pages.map(\.uuidString)), lost = Set((now.things ?? [:]).keys).union((now.pictures ?? [:]).keys).union((now.prints ?? [:]).keys).subtracting(keys)
            check(lost.isEmpty, "\(number) \(what): \(lost.count) pages that are gone still have something on them")
            let boxes = now.pages.flatMap { now.things($0).map(\.box) + now.pictures($0).map(\.box) }
            check(boxes.allSatisfy { [$0.minX, $0.minY, $0.width, $0.height].allSatisfy { $0.isFinite && abs($0) < 200_000 } }, "\(number) \(what): something lies nowhere")
        }
        /// Once nothing moves any more, the screen and the disk say the same.
        func calm(_ what: String) async {
            await wait(2.2)
            guard let now = store[book] else { return }
            desk.flush()
            guard let page = strip.page else { return check(false, "\(number) \(what): no page is on the screen") }
            check(now.pages.contains(page.id) && now.pages.firstIndex(of: page.id) == desk.at, "\(number) \(what): page \(desk.at) is meant, \(now.pages.firstIndex(of: page.id).map(String.init) ?? "one that is gone") is shown")
            for one in now.pages {
                guard let shown = strip.view(one) else { continue }
                let kept = Disk.queue.sync { Disk.drawing(book, one) }
                check(shown.drawing.strokes.count == kept.strokes.count, "\(number) \(what): \(shown.drawing.strokes.count) lines are shown, \(kept.strokes.count) kept")
                // A text without a letter is only there while somebody writes in it, and isn't kept.
                let things = shown.things.filter { !$0.blank }
                check(things.count == shown.things.count || shown.typed, "\(number) \(what): \(shown.things.count - things.count) empty texts lie there, and nobody writes in them")
                check(things.count == now.things(one).count && shown.pictures.count == now.pictures(one).count, "\(number) \(what): \(things.count) things and \(shown.pictures.count) pictures are shown, \(now.things(one).count) and \(now.pictures(one).count) kept")
            }
            check((try? JSONEncoder().encode(now)) != nil, "\(number) \(what): it can't be saved any more")
        }

        let tools: [Tool] = [.pen, .pen, .pen, .fountain, .liner, .pencil, .brush, .marker, .marker, .eraser, .eraser, .lasso, .lasso, .lasso, .shape, .note, .text, .tape, .comment, .laser]
        let papers: [Sheet] = Sheet.allCases
        /// One thing that somebody may do, and its name.
        func deed() async -> String {
            switch dice.up(100) {
            case 0..<22:
                let kind: UITouch.TouchType = dice.chance(0.85) ? .pencil : .direct, from = spot(), steps = dice.up(5) + 1, far: Double = dice.one([6.0, 40, 160, 500])
                var way = [from]
                for _ in 0..<steps { way.append(near(way[way.count - 1], far)) }
                // A circle, as around something.
                if dice.chance(0.15) {
                    way = (0...14).map { step -> CGPoint in
                        let turn: Double = Double(step) / 14 * 2 * Double.pi
                        return CGPoint(x: from.x + cos(turn) * far, y: from.y + sin(turn) * far)
                    }
                }
                await go([way], dice.number(0.05, 0.5), kind)
                return "\(kind == .pencil ? "pencil" : "finger") line with \(desk.tool.rawValue)"
            case 22..<30:
                let at = spot(), kind: UITouch.TouchType = dice.chance(0.6) ? .direct : .pencil
                await tap(at, kind)
                if dice.chance(0.3) { await wait(0.08); await tap(at, kind) }
                return "tap with \(desk.tool.rawValue)"
            case 30..<33:
                await tap(spot(), .direct, 0.7)
                return "hold a finger down"
            case 33..<37:
                let a = spot(), b = near(a, 200), far = dice.number(0.3, 2.5), middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                func out(_ one: CGPoint) -> CGPoint { CGPoint(x: middle.x + (one.x - middle.x) * far, y: middle.y + (one.y - middle.y) * far) }
                await go([[a, out(a)], [b, out(b)]], dice.number(0.08, 0.4), .direct)
                return "two fingers"
            case 37..<45:
                desk.pick(dice.one(tools))
                if desk.tool == .eraser { desk.erase(dice.one([Eraser.part, .stroke, .light])) }
                if desk.tool == .shape { desk.draw(dice.one(Thing.Kind.shapes)) }
                if desk.tool == .lasso { desk.lasso(free: dice.chance(0.5)) }
                return "another tool"
            case 45..<52:
                for _ in 0...dice.up(4) { desk.undo() }
                return "undo"
            case 52..<56:
                for _ in 0...dice.up(4) { desk.redo() }
                return "redo"
            case 56..<63:
                desk.go(to: dice.up(desk.count))
                return "another page"
            case 63..<66:
                strip.glide(to: dice.up(desk.count))
                return "glide to another page"
            case 66..<69:
                if desk.count < 14, store[book]?.isBoard == false { desk.addPage(dice.one([.before, .after, .first, .last])) }
                return "new page"
            case 69..<72:
                desk.removePage(dice.chance(0.5) ? nil : dice.up(desk.count))
                return "remove a page"
            case 72:
                if let now = store[book] { desk.order(now.pages.shuffled(using: &dice)) }
                return "another order"
            case 73: desk.turn(wide: dice.chance(0.5)); return "turn the page"
            case 74: desk.scroll(down: dice.chance(0.5)); return "scroll the other way"
            case 75: desk.lay(dice.one(papers), dice.one(Tint.allCases), everywhere: dice.chance(0.3)); return "other paper"
            case 76..<79:
                desk.insert(dice.one(photos), at: dice.chance(0.5) ? CGPoint(x: dice.number(20, 800), y: dice.number(20, 1100)) : nil)
                return "a photo"
            case 79: desk.copyPage(); return "copy the page"
            case 80: strip.page?.copyPicked(); return "copy what is in the lasso"
            case 81, 82: if desk.count < 20 { desk.paste() }; return "paste"
            case 83: if desk.count < 14, store[book]?.isBoard == false { try? await desk.addPages(file) }; return "a PDF"
            case 84..<87:
                // What is being written in a note, a cell or a text.
                if let field = strip.page?.writing?.field {
                    field.text = dice.one(["", "x", "Some words that take more than one line of it, and a few more", "שלום עולם", "1\n2\n3"])
                    strip.page?.textViewDidChange(field)
                    return "type"
                }
                let box = CGRect(x: dice.number(20, 600), y: dice.number(20, 900), width: 160, height: 90), kind = dice.one(Thing.Kind.allCases)
                var new = Thing(kind, from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY), color: "C42B30")
                new.words = dice.chance(0.5) || kind == .text ? "Words" : ""
                if let now = store[book], let page = now.pages.randomElement(using: &dice) { desk.lay(now.things(page) + [new], on: page) }
                return "a thing"
            case 87: strip.page?.letGo(); return "let go"
            case 88: strip.page?.deselect(); return "deselect"
            case 89: if dice.chance(0.4) { desk.clearPage() }; return "wipe the page"
            case 90: desk.zoom(closer: dice.chance(0.6)); return "nearer or further"
            case 91: if dice.chance(0.5) { desk.fitWidth() } else { desk.showAll() }; return "fit"
            case 92:
                let sizes = [usual.size, CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180), CGSize(width: 375, height: 820), CGSize(width: 590, height: 400), CGSize(width: 320, height: 300)]
                strip.frame = CGRect(origin: .zero, size: dice.one(sizes))
                strip.layoutIfNeeded()
                return "another window"
            case 93: NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared); return "memory is short"
            case 94:
                if let now = store[book], let page = now.pages.randomElement(using: &dice) {
                    let box = CGRect(x: dice.number(20, 600), y: dice.number(20, 900), width: 80, height: 30)
                    desk.point([Remark(.note, "Look here", near: box, page: page, on: desk.drawing(page) ?? PKDrawing())])
                    if dice.chance(0.4) { desk.clearRemarks() }
                }
                return "a remark"
            case 95: desk.rule(); return "ruler"
            case 96: desk.flush(); return "save"
            case 97: desk.toggleStill(); if desk.still { desk.toggleStill() }; return "still and back"
            default:
                let old = book, others = store.notebooks.map(\.id).filter { $0 != old }
                if dice.chance(0.3) { store.delete(.notebook(old)) }
                book = others.count < 3 || dice.chance(0.3) ? fresh(dice.up(7)) : dice.one(others)
                open(book)
                return "another notebook"
            }
        }

        while CACurrentMediaTime() - begun < 300, number < most, wrong < 30 {
            number += 1
            _ = pulse.take()
            let what = await deed()
            eventEnds()
            print("Z A \(number) \(what), page \(desk.at) of \(desk.count)")
            fflush(stdout)
            await wait(dice.one([0, 0, 0, 0.02, 0.1, 0.4]))
            eventEnds()
            whole(what)
            if let trouble = desk.trouble { troubles[trouble, default: 0] += 1; desk.trouble = nil }
            let told = pulse.take(), long = told.split(separator: " ").compactMap { Int($0) }.first ?? 0
            count[what, default: 0] += 1
            if long > longest[what]?.0 ?? -1 { longest[what] = (long, told, number) }
            if dice.chance(0.05) { await calm(what) }
        }
        await calm("at the end")
        for (what, one) in longest.sorted(by: { $0.value.0 > $1.value.0 }).prefix(25) { say("\(what), \(count[what] ?? 0) times: \(one.1) (\(one.2))") }
        for (trouble, times) in troubles.sorted(by: { $0.value > $1.value }) { say("said \(times) times: \(trouble)") }
        desk.close()
        say("romp \(seed): \(number) deeds in \(Int(CACurrentMediaTime() - begun)) s, \(wrong) things wrong")
    }
}
