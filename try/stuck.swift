import PencilKit
import UIKit

/// Something that is done with a touch.
private struct StuckTool {
    let name: String
    var kind = UITouch.TouchType.pencil
    var from = CGPoint(x: 290, y: 290), to = CGPoint(x: 430, y: 312)
    /// A finger that rests on a printed word.
    var held = false
    /// Whether the app says that somebody writes.
    var tells = true
    /// PencilKit draws for it.
    var theirs = false
    let set: @MainActor () -> Void
    var ready: (@MainActor () async -> Void)? = nil
}

/// Something that happens while the touch is still down.
private struct StuckElse {
    let name: String
    /// Without a touch there is nothing of it.
    var touch = false
    let act: @MainActor (Finger?) async -> Void
    var back: (@MainActor () -> Void)? = nil
}

extension Try {
    /// "stuck": every tool, and something else that happens while its touch is still down: another tool is chosen, the page
    /// is turned or removed, a photo comes in, the system takes the touch away. Afterwards the pages have to turn again,
    /// the buttons have to be back, and the next touch has to write. Nothing of that is a freeze, but it feels like one.
    /// "stuck 1 4" tries the first quarter of all pairs, "stuck down 1 4" has the pages below each other, "stuck fingers
    /// 1 4" writes with a finger. Only there are the tools that PencilKit draws tried, as it doesn't hear a made-up Pencil.
    /// "stuck fingers eraser" tries only PencilKit's own eraser. After every pair what is in sight has to be what is kept.
    /// "stuck hand": the same with a photo, a shape or words in the hand, and no ink gets lost when the eraser for whole
    /// strokes is interrupted.
    func stuck() async {
        let words = CommandLine.arguments, down = words.contains("down"), fingers = words.contains("fingers"), numbers = words.compactMap { Int($0) }
        let part = numbers.first ?? 1, of = numbers.count > 1 ? numbers[1] : 1, begun = CACurrentMediaTime(), usual = view.bounds
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        if fingers { UserDefaults.standard.set(false, forKey: "pencil") }
        defer { UserDefaults.standard.set(true, forKey: "pencil") }
        guard let window = view.window else { return say("WRONG no window") }

        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842), word = CGPoint(x: 400, y: 200)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for _ in 0..<9 {
                context.beginPage()
                ("Semester" as NSString).draw(at: CGPoint(x: word.x - 80, y: word.y - 22), withAttributes: [.font: UIFont.systemFont(ofSize: 36), .foregroundColor: UIColor.black])
            }
        }
        let file = URL.temporaryDirectory.appending(path: "Stuck.pdf")
        try! pdf.write(to: file)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 160), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 240, height: 160))
        }

        var book = UUID(), usually: Set<String> = [], since = 0, before = "the beginning", late: [String] = [], tried = 0
        /// Nine printed pages with ink on them, and the third is open.
        func fresh() async {
            let new = try! await store.importPages(file, in: nil)
            for page in new.pages { try! Disk.write(grid.dataRepresentation(), to: Disk.ink(new.id, page)) }
            if down { store.update(new.id) { $0.down = true } }
            (book, since) = (new.id, 0)
            strip.frame = usual
            open(book)
            await wait(0.6)
            desk.go(to: 2)
            await wait(0.6)
            let now = Set(strip.locks)
            if now != usually, !now.isEmpty { say("as usual: \(now.sorted().joined(separator: "; "))") }
            usually = now
        }
        /// Where a place of the open page is in the window.
        func place(_ at: CGPoint) -> CGPoint? {
            strip.page.map { page in page.convert(page.place(of: CGRect(origin: at, size: .zero)).origin, to: nil) }
        }
        func printed() -> CGPoint {
            let size = strip.page?.size ?? Paper.size
            return CGPoint(x: word.x / sheet.width * size.width, y: word.y / sheet.height * size.height)
        }
        func between(_ a: CGPoint, _ b: CGPoint, _ part: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part) }
        func move(_ finger: Finger, _ at: CGPoint) {
            finger.be(.moved, at)
            Finger.send([finger])
        }
        func lift(_ finger: Finger) {
            guard ![.ended, .cancelled].contains(finger.touch.phase) else { return }
            finger.be(.ended)
            Finger.send([finger])
        }
        /// A touch goes on until the app has heard of it, and a little further.
        func touch(_ a: CGPoint, _ b: CGPoint, _ kind: UITouch.TouchType, held: Bool = false, tells: Bool = true) async -> (finger: Finger, began: Bool) {
            Finger.kind = kind
            let finger = Finger(a, window, 0), start = CACurrentMediaTime(), most = !tells ? 0.2 : held ? 2.0 : 0.9
            Finger.send([finger])
            var step = 0
            while CACurrentMediaTime() - start < most, !desk.writing {
                await wait(0.008)
                step += 1
                // PencilKit wants to see that it moves.
                if !held { move(finger, between(a, b, min(Double(step) / 60, 0.5))) }
            }
            let began = desk.writing, so = min(Double(step) / 60, 0.5)
            for one in 1...6 where !held {
                await wait(0.008)
                move(finger, between(a, b, so + (0.7 - so) * Double(one) / 6))
            }
            return (finger, began)
        }
        /// All of a line.
        func line(_ from: CGPoint, _ to: CGPoint, _ kind: UITouch.TouchType = .pencil) async {
            guard let a = place(from), let b = place(to) else { return }
            let (finger, _) = await touch(a, b, kind)
            await wait(0.008)
            move(finger, b)
            await wait(0.008)
            lift(finger)
        }
        /// Once the touch is gone everything is let go. What only the last net has let go took longer.
        func calm(_ name: String, _ from: Double = CACurrentMediaTime(), _ most: Double = 1.6) async {
            var all: [String] = []
            repeat {
                await wait(0.02)
                all = strip.locks.filter { !usually.contains($0) }
            } while !all.isEmpty && CACurrentMediaTime() - from < most
            let time = CACurrentMediaTime() - from
            check(all.isEmpty, "\(name): \(all.joined(separator: "; "))")
            if all.isEmpty, time > 0.75 { late.append("\(name), \(Int(time * 1000)) ms") }
            if !all.isEmpty { since = 1000 }
        }
        /// A finger touches the page beside what is in the hand.
        func putDown(_ name: String) async {
            guard !strip.hands.isEmpty else { return }
            let seen = strip.page.map { strip.convert($0.whole(in: strip).intersection(strip.bounds), to: nil) } ?? usual
            Finger.kind = .direct
            let finger = Finger(CGPoint(x: seen.maxX - 24, y: seen.maxY - 24), window, 0)
            Finger.send([finger])
            await wait(0.04)
            lift(finger)
            for _ in 0..<50 where !strip.hands.isEmpty { await wait(0.02) }
            check(strip.hands.isEmpty, "\(name): a tap beside it doesn't put it down")
            strip.hands.forEach { $0.letGo() }
            await calm("\(name), put down")
        }

        /// How many lines are on every page but this one. Whatever happens on that one, they stay as they are.
        func inks(but page: UUID?) -> [UUID: Int] {
            desk.flush()
            var all: [UUID: Int] = [:]
            for one in store[book]?.pages ?? [] where one != page {
                all[one] = strip.view(one)?.drawing.strokes.count ?? Disk.queue.sync { Disk.drawing(book, one) }.strokes.count
            }
            return all
        }
        /// What is in sight is what is kept. A line that only one of them has would be gone, or back, the next time.
        func same(_ name: String) {
            desk.flush()
            for (index, id) in (store[book]?.pages ?? []).enumerated() {
                guard let page = strip.view(id) else { continue }
                let seen = page.drawing.strokes, there = Disk.queue.sync { Disk.drawing(book, id) }.strokes
                guard seen.count != there.count else { continue }
                func tell(_ one: PKStroke) -> String {
                    let box = one.renderBounds, masks = one.maskedPathRanges
                    return "\(one.ink.inkType.rawValue) at \(Int(box.minX.isFinite ? box.minX : -1)) \(Int(box.minY.isFinite ? box.minY : -1)), \(Int(box.width.isFinite ? box.width : -1)) x \(Int(box.height.isFinite ? box.height : -1)), \(one.path.count) points, seen \(masks.map { String(format: "%.1f-%.1f", $0.lowerBound, $0.upperBound) })"
                }
                let gone = seen.filter { one in !there.contains { $0.path.creationDate == one.path.creationDate && $0.path.count == one.path.count } }
                let back = there.filter { one in !seen.contains { $0.path.creationDate == one.path.creationDate && $0.path.count == one.path.count } }
                check(false, "\(name): page \(index + 1) shows \(seen.count) lines and keeps \(there.count). Only shown: \(gone.prefix(3).map(tell)). Only kept: \(back.prefix(3).map(tell))")
                // Said once.
                since = 1000
            }
        }

        let others: [StuckElse] = [
            StuckElse(name: "nothing else", touch: true, act: { _ in }),
            StuckElse(name: "another pen", act: { _ in
                let other = fingers ? Tool.marker : .fountain
                self.desk.pick(self.desk.tool == other ? .pen : other)
            }),
            StuckElse(name: "another tool", act: { _ in if self.desk.tool == .lasso { self.desk.erase(.stroke) } else { self.desk.lasso(free: false) } }),
            StuckElse(name: "the next page", act: { _ in self.desk.go(to: self.desk.at + 1) }),
            StuckElse(name: "a page far away", act: { _ in self.desk.go(to: self.desk.count - 1) }),
            StuckElse(name: "a glide to the next page", act: { _ in self.strip.glide(to: self.desk.at + 1) }),
            StuckElse(name: "a new page", act: { _ in self.desk.addPage(.after) }),
            StuckElse(name: "a new first page", act: { _ in self.desk.addPage(.first) }),
            StuckElse(name: "the page is removed", act: { _ in self.desk.removePage() }),
            StuckElse(name: "the page before is removed", act: { _ in self.desk.removePage(self.desk.at - 1) }),
            StuckElse(name: "another order", act: { _ in if let now = self.desk.notebook.flatMap({ self.store[$0] }) { self.desk.order(now.pages.reversed()) } }),
            StuckElse(name: "undo", act: { _ in self.desk.undo() }),
            StuckElse(name: "the system takes it away", touch: true, act: { finger in
                guard let finger else { return }
                finger.be(.cancelled)
                Finger.send([finger])
            }),
            StuckElse(name: "a second finger", touch: true, act: { finger in
                guard let finger else { return }
                Finger.kind = .direct
                let two = Finger(CGPoint(x: finger.at.x + 160, y: finger.at.y + 120), window, 1)
                finger.be(.stationary)
                Finger.send([finger, two])
                await self.wait(0.05)
                two.be(.ended)
                finger.be(.stationary)
                Finger.send([finger, two])
            }),
            StuckElse(name: "another window", act: { _ in
                self.strip.frame = CGRect(x: 0, y: 0, width: 520, height: 760)
                self.strip.layoutIfNeeded()
            }, back: {
                self.strip.frame = usual
                self.strip.layoutIfNeeded()
            }),
            StuckElse(name: "still and back", act: { _ in
                self.desk.toggleStill()
                self.desk.toggleStill()
            }),
            StuckElse(name: "a photo", act: { _ in self.desk.insert(photo, at: CGPoint(x: 300, y: 300)) }),
            StuckElse(name: "the window for questions", act: { _ in self.desk.togglePanel() }, back: { if self.desk.panel { self.desk.togglePanel() } }),
            StuckElse(name: "the ruler", act: { _ in self.desk.rule() }, back: { if self.desk.ruled { self.desk.rule() } }),
            StuckElse(name: "other paper", act: { _ in self.desk.lay(.dots, .gray) }),
            StuckElse(name: "the other direction", act: { _ in self.desk.scroll(down: !down) }, back: { self.desk.scroll(down: down) }),
            StuckElse(name: "closed and opened", act: { _ in self.open(book) }),
            StuckElse(name: "nearer", act: { _ in self.desk.zoom(closer: true) }, back: { self.desk.fitWidth() }),
            StuckElse(name: "memory is short", act: { _ in
                NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared)
            }),
            StuckElse(name: "the page is wiped", act: { _ in self.desk.clearPage() }),
            StuckElse(name: "the AI draws something", act: { _ in
                guard let page = self.strip.page else { return }
                let new = Thing(.oval, from: CGPoint(x: 500, y: 200), to: CGPoint(x: 600, y: 280), color: "C42B30")
                self.desk.lay(page.things + [new], on: page.id)
            }),
        ]
        let hand: UITouch.TouchType = fingers ? .direct : .pencil
        var tools: [StuckTool] = [
            StuckTool(name: "pen", kind: hand, set: { self.desk.pick(.pen) }),
            StuckTool(name: "fountain pen", kind: hand, set: { self.desk.pick(.fountain) }),
            StuckTool(name: "fineliner", kind: hand, theirs: true, set: { self.desk.pick(.liner) }),
            StuckTool(name: "brush", kind: hand, set: { self.desk.pick(.brush) }),
            StuckTool(name: "pencil", kind: hand, theirs: true, set: { self.desk.pick(.pencil) }),
            StuckTool(name: "highlighter", kind: hand, theirs: true, set: { self.desk.pick(.marker) }),
            StuckTool(name: "eraser", kind: hand, theirs: true, set: { self.desk.erase(.part) }),
            StuckTool(name: "eraser for strokes", kind: hand, set: { self.desk.erase(.stroke) }),
            StuckTool(name: "eraser for the highlighter", kind: hand, set: { self.desk.erase(.light) }),
            StuckTool(name: "lasso", kind: hand, from: CGPoint(x: 240, y: 240), to: CGPoint(x: 460, y: 460), set: { self.desk.lasso(free: false) }),
            StuckTool(name: "drawn lasso", kind: hand, from: CGPoint(x: 240, y: 240), to: CGPoint(x: 460, y: 460), set: { self.desk.lasso(free: true) }),
            StuckTool(name: "shape", kind: hand, set: { self.desk.draw(.box) }),
            StuckTool(name: "note", kind: hand, set: { self.desk.pick(.note) }),
            StuckTool(name: "text", kind: hand, set: { self.desk.pick(.text) }),
            StuckTool(name: "tape", kind: hand, set: { self.desk.pick(.tape) }),
            StuckTool(name: "comment", kind: hand, set: { self.desk.pick(.comment) }),
            StuckTool(name: "laser", kind: hand, tells: false, set: { self.desk.pick(.laser) }),
        ]
        // What is circled is carried away.
        tools.append(StuckTool(name: "carried ink", kind: hand, from: CGPoint(x: 360, y: 360), to: CGPoint(x: 420, y: 400), set: { self.desk.lasso(free: false) }, ready: {
            await line(CGPoint(x: 240, y: 240), CGPoint(x: 460, y: 460), hand)
            for _ in 0..<60 where self.strip.page?.keeps != true || self.desk.writing { await self.wait(0.02) }
        }))
        if !fingers { tools.append(StuckTool(name: "held finger", kind: .direct, held: true, set: { self.desk.pick(.pen) })) }

        /// The notebook as it was, and everything lets go of it.
        func again() async {
            if since > 11 || store[book] == nil || desk.count < 7 { await fresh() }
            since += 1
            if strip.down != down { desk.scroll(down: down); await wait(0.3) }
            if desk.at != 2 { desk.go(to: 2); await wait(0.25) }
            for _ in 0..<50 where desk.writing { await wait(0.02) }
            Pen.plain = false
        }

        // MARK: Something in the hand

        if words.contains("hand") {
            func thing(_ kind: Thing.Kind, _ write: Bool) async {
                guard let page = strip.page else { return }
                let new = Thing(kind, from: CGPoint(x: 300, y: 300), to: CGPoint(x: 460, y: 380), color: "C42B30")
                desk.lay(page.things + [new], on: page.id)
                page.hold(new.id)
                if write { page.write(new) }
            }
            let hands: [(String, () async -> Void)] = [
                ("a photo", {
                    self.desk.insert(photo, at: CGPoint(x: 300, y: 300))
                    for _ in 0..<150 where self.strip.hands.isEmpty { await self.wait(0.02) }
                }),
                ("a shape", { await thing(.box, false) }), ("words", { await thing(.text, true) }), ("a note", { await thing(.note, true) }),
            ]
            for other in others where !other.touch {
                for (what, take) in hands {
                    tried += 1
                    await again()
                    desk.pick(.pen)
                    await take()
                    let name = "\(what) in the hand, then \(other.name)"
                    guard !strip.hands.isEmpty else { check(false, "\(name): nothing is in the hand"); continue }
                    await wait(0.1)
                    await other.act(nil)
                    await wait(0.5)
                    await calm(name)
                    await putDown(name)
                    check(desk.count == store[book]?.pages.count, "\(name): \(desk.count) pages on the screen, \(store[book]?.pages.count ?? 0) kept")
                    strip.page?.leave()
                    other.back?()
                    desk.pick(.pen)
                    if let a = place(CGPoint(x: 290, y: 500)), let b = place(CGPoint(x: 400, y: 520)) {
                        let (finger, began) = await touch(a, b, .pencil)
                        lift(finger)
                        check(began, "\(name): afterwards nothing can be written")
                        if !began { since = 1000 }
                        await calm("\(name), and a line")
                    }
                }
            }
            say("in the hand: \(tried) pairs in \(Int(CACurrentMediaTime() - begun)) s, \(wrong) things wrong")
            await ink()
        } else {
            // MARK: A touch

            var pairs: [(StuckTool, StuckElse)] = []
            if !fingers { tools.removeAll(where: \.theirs) }
            // "stuck fingers eraser": only this one, with everything that can happen.
            if words.contains("eraser") { tools.removeAll { $0.name != "eraser" } }
            for (a, tool) in tools.enumerated() { for (b, other) in others.enumerated() where (a + b) % of == part - 1 { pairs.append((tool, other)) } }
            // First each tool alone, then the others, so that one that never begins here is known.
            pairs.sort { $0.1.name == "nothing else" && $1.1.name != "nothing else" }
            // PencilKit doesn't hear the very first touch here.
            if fingers {
                await again()
                desk.pick(.liner)
                await line(CGPoint(x: 290, y: 500), CGPoint(x: 400, y: 520), hand)
                await wait(1)
            }
            for (tool, other) in pairs where CACurrentMediaTime() - begun < 330 {
                tried += 1
                await again()
                // A page may have come in where no word is printed.
                if tool.held, strip.page.flatMap({ desk.print($0.id) }) == nil { await fresh() }
                tool.set()
                await tool.ready?()
                let name = "\(tool.name), then \(other.name)", from = tool.held ? printed() : tool.from, to = tool.held ? printed() : tool.to
                guard let a = place(from), let b = place(to) else { check(false, "\(name): no page is open"); continue }
                let mine = strip.page?.id, lines = inks(but: mine)
                let (finger, began) = await touch(a, b, tool.kind, held: tool.held, tells: tool.tells)
                if tool.tells { check(began, "\(name): the touch doesn't begin (after \(before))") }
                before = name
                await other.act(finger)
                if ![.ended, .cancelled].contains(finger.touch.phase) {
                    for one in 1...5 {
                        await wait(0.008)
                        if !tool.held { move(finger, between(a, b, 0.7 + 0.06 * Double(one))) }
                    }
                }
                lift(finger)
                await calm(name)
                // The photo takes a moment.
                if other.name == "a photo" { for _ in 0..<75 where strip.hands.isEmpty { await wait(0.02) } }
                await putDown(name)
                check(desk.count == store[book]?.pages.count, "\(name): \(desk.count) pages on the screen, \(store[book]?.pages.count ?? 0) kept")
                same(name)
                let now = inks(but: mine), others = now.filter { lines[$0.key, default: 0] != $0.value }
                check(others.isEmpty, "\(name): \(others.count) other pages have \(others.map { "\($0.value) instead of \(lines[$0.key, default: 0])" }.joined(separator: ", ")) lines")
                strip.page?.leave()
                other.back?()
                // All pages are laid anew for that.
                if other.back != nil { await wait(0.4) }
                // The same tool, or the one that was chosen meanwhile, goes on. On a new page no word is printed.
                guard tool.tells, desk.tool != .laser, !tool.held || strip.page.flatMap({ desk.print($0.id) }) != nil, let c = place(tool.held ? printed() : CGPoint(x: 290, y: 410)), let d = place(tool.held ? printed() : CGPoint(x: 430, y: 430)) else { continue }
                let (next, goes) = await touch(c, d, tool.kind, held: tool.held)
                check(goes, "\(name): the next touch doesn't begin")
                if !goes { since = 1000 }
                lift(next)
                await calm("\(name), and again")
                same("\(name), and again")
                strip.hands.forEach { $0.letGo() }
                strip.page?.leave()
            }
            say("\(tried) of \(pairs.count) pairs")
        }

        // MARK: The eraser for whole strokes

        /// What it remembers of the ink belongs to one touch and one page.
        func ink() async {
            func strokes(_ page: UUID) -> Int {
                desk.flush()
                return strip.view(page)?.drawing.strokes.count ?? Disk.queue.sync { Disk.drawing(book, page) }.strokes.count
            }
            let all = grid.strokes.count
            func erase(_ at: CGPoint) async -> Finger? {
                desk.erase(.stroke)
                guard let a = place(CGPoint(x: at.x - 12, y: at.y)), let b = place(CGPoint(x: at.x + 16, y: at.y)) else { return nil }
                let (finger, began) = await touch(a, b, .pencil)
                check(began, "the eraser doesn't begin")
                return finger
            }
            // Another tool meanwhile, then a line, then the eraser again.
            await fresh()
            Pen.plain = false
            if let page = strip.page?.id, let finger = await erase(CGPoint(x: 300, y: 300)) {
                desk.pick(.pen)
                await wait(0.02)
                lift(finger)
                await wait(0.8)
                let one = strokes(page)
                check(one == all - 1, "another tool under the eraser: \(one) of \(all) lines are left")
                await line(CGPoint(x: 330, y: 480), CGPoint(x: 390, y: 500))
                await wait(1.5)
                let two = strokes(page)
                check(two == one + 1, "a line after it: \(two) instead of \(one + 1)")
                if let finger = await erase(CGPoint(x: 420, y: 300)) { lift(finger) }
                await wait(0.8)
                check(strokes(page) == one, "the eraser after another tool: \(strokes(page)) lines are left instead of \(one), so a new one is lost")
                let kept = strip.page?.drawing.strokes.contains { $0.renderBounds.midY > 470 && $0.renderBounds.midY < 510 && $0.renderBounds.width > 30 }
                check(kept == true, "the line that was written in between is gone")
            }
            // The page goes away under it, in three ways.
            for (name, act) in [("another page", { self.desk.go(to: 8) }), ("the page is removed", { self.desk.removePage() }), ("the notebook is closed", { self.open(book) })] as [(String, () -> Void)] {
                await fresh()
                guard let page = strip.page?.id, let finger = await erase(CGPoint(x: 300, y: 300)) else { continue }
                act()
                await wait(0.3)
                lift(finger)
                await wait(1)
                for (index, other) in (store[book]?.pages ?? []).enumerated() where other != page {
                    check(strokes(other) == all, "\(name) under the eraser: page \(index + 1) has \(strokes(other)) of \(all) lines")
                }
                guard let index = store[book]?.pages.firstIndex(of: page) else { continue }
                check((all - 1...all).contains(strokes(page)), "\(name) under the eraser: its own page has \(strokes(page)) of \(all) lines")
                desk.go(to: index)
                await wait(0.8)
                let before = strokes(page)
                if let finger = await erase(CGPoint(x: 420, y: 420)) { lift(finger) }
                await wait(0.8)
                check(strokes(page) == before - 1, "\(name) under the eraser: afterwards it erases \(before - strokes(page)) lines instead of one")
            }
        }
        if !late.isEmpty { say("only let go by the last net, \(late.count) times: " + late.prefix(14).joined(separator: ", ")) }
        desk.close()
        say("stuck\(down ? " down" : "")\(fingers ? " fingers" : ""): \(tried) pairs in \(Int(CACurrentMediaTime() - begun)) s, \(wrong) things wrong")
    }
}
