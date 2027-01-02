import PencilKit
import UIKit

extension Try {
    /// "grip": a photo, a note, a table and a rectangle are in the hand. Another tool puts them down where they are, also
    /// while they are being carried, and then the pen writes across them instead of carrying them. A palm on the page doesn't
    /// stop what a Pencil carries, and a short tap beside it still puts it down.
    func grip() async {
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        UserDefaults.standard.set(true, forKey: "pencil")
        guard let window = view.window else { return say("WRONG no window") }
        let begun = CACurrentMediaTime(), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 160), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 240, height: 160))
        }
        var book = UUID(), usually: Set<String> = [], tried = 0

        func fresh() async {
            strip.page?.letGo()
            // A made-up Pencil always presses alike. After its first line the app takes it for one that doesn't feel how hard it
            // is pressed, and leaves the lines to PencilKit, which doesn't hear it here.
            Pen.plain = false
            if store[book] != nil { desk.close(); store.delete(.notebook(book)) }
            book = make(2, down: false)
            open(book)
            await wait(0.5)
            usually = Set(strip.locks)
        }
        func holder() -> Holder? { strip.page?.canvas.subviews.compactMap { $0 as? Holder }.first }
        /// Where a place of the open page is in the window.
        func spot(_ x: Double, _ y: Double) -> CGPoint {
            guard let page = strip.page else { return .zero }
            return page.convert(page.place(of: CGRect(x: x, y: y, width: 0, height: 0)).origin, to: nil)
        }
        /// Where it lies, as it is kept.
        func kept() -> CGRect {
            desk.flush()
            guard let page = strip.page, let now = store[book] else { return .zero }
            return now.pictures(page.id).last?.box ?? now.things(page.id).last?.box ?? .zero
        }
        func lines() -> Int {
            desk.flush()
            return strip.page?.drawing.strokes.count ?? 0
        }
        func take(_ kind: String) async -> Bool {
            guard let page = strip.page else { return false }
            if kind == "a photo" {
                desk.insert(photo, at: CGPoint(x: 350, y: 430))
                for _ in 0..<150 where strip.hands.isEmpty { await wait(0.02) }
            } else {
                var new = Thing(kind == "a note" ? .note : .box, from: CGPoint(x: 240, y: 360), to: CGPoint(x: 460, y: 500), color: kind == "a note" ? "FFD84D" : "2338B8")
                if kind == "a note" { new.words = "Note" }
                if kind == "a table" {
                    new.table = Cells([["A", "B"], ["C", "D"]], head: true)
                    new.arrange()
                }
                desk.lay([new], on: page.id)
                page.hold(new.id)
            }
            await wait(0.05)
            return holder() != nil
        }
        func calm(_ name: String) {
            check(strip.hands.isEmpty, "\(name): it is still in the hand")
            let locks = strip.locks.filter { !usually.contains($0) }
            check(locks.isEmpty, "\(name): \(locks.joined(separator: "; "))")
        }
        func near(_ a: CGRect, _ b: CGRect, _ most: Double = 1) -> Bool { abs(a.minX - b.minX) < most && abs(a.minY - b.minY) < most }

        for kind in ["a photo", "a note", "a table", "a rectangle"] {
            // Another tool while it only lies in the hand.
            for tool in [Tool.pen, .fountain, .marker, .eraser, .lasso, .shape, .note, .text, .laser] {
                tried += 1
                await fresh()
                desk.pick(tool == .pen ? .marker : .pen)
                let name = "\(kind), then \(tool.rawValue)"
                guard await take(kind) else { check(false, "\(name): nothing is in the hand"); continue }
                let before = kept()
                desk.pick(tool)
                await wait(0.35)
                calm(name)
                check(kept() == before, "\(name): it lay at \(before) and lies at \(kept())")
                guard tool == .pen || tool == .fountain else { continue }
                // Right across it.
                let drawn = lines(), a = spot(before.midX - 60, before.midY), b = spot(before.midX + 90, before.midY + 40), ear = Ear()
                Finger.kind = .pencil
                if let page = strip.page { ear.listen(to: page.canvas) }
                await play([Glide(from: a, to: b, start: 0.02, long: 0.35)], ear)
                await wait(1.5)
                let now = lines()
                check(now == drawn + 1, "\(name): \(now - drawn) lines after one stroke across it")
                if now != drawn + 1 {
                    say("    heard: \(ear.told.joined(separator: " | "))")
                    for round in 1...3 {
                        let again = lines(), down = Double(round) * 60
                        await play([Glide(from: CGPoint(x: a.x, y: a.y + down), to: CGPoint(x: b.x, y: b.y + down), start: 0.02, long: 0.35)])
                        await wait(1.5)
                        say("    stroke \(round + 1): \(lines() - again) lines")
                    }
                }
                check(kept() == before, "\(name): the pen carried it from \(before) to \(kept())")
            }

            // Another pen while it is being carried.
            tried += 1
            await fresh()
            desk.pick(.pen)
            var name = "\(kind), another pen while it is carried"
            if await take(kind) {
                let before = kept(), from = spot(before.midX, before.midY)
                Finger.kind = .pencil
                let finger = Finger(from, window, 0)
                Finger.send([finger])
                for step in 1...12 {
                    await wait(0.012)
                    finger.be(.moved, CGPoint(x: from.x + 9 * Double(step), y: from.y + 6 * Double(step)))
                    Finger.send([finger])
                }
                check(holder()?.moves == true, "\(name): nothing carries it")
                desk.pick(.fountain)
                check(strip.hands.isEmpty, "\(name): it is still in the hand")
                for step in 13...18 {
                    await wait(0.012)
                    finger.be(.moved, CGPoint(x: from.x + 9 * Double(step), y: from.y + 6 * Double(step)))
                    Finger.send([finger])
                }
                finger.be(.ended)
                Finger.send([finger])
                await wait(0.5)
                calm(name)
                let after = kept()
                check(after.minX > before.minX + 40 && after.minY > before.minY + 25, "\(name): it jumped back, \(before) and \(after)")
                check(strip.page.map { ($0.pictures.last?.box ?? $0.things.last?.box) == after } == true, "\(name): it is shown somewhere else")
            } else { check(false, "\(name): nothing is in the hand") }

            // A palm comes down while the Pencil carries it.
            tried += 1
            await fresh()
            desk.pick(.pen)
            name = "\(kind), a palm beside the Pencil that carries it"
            if await take(kind) {
                let before = kept(), from = spot(before.midX, before.midY), scale = (spot(100, 0).x - spot(0, 0).x) / 100
                Finger.kind = .pencil
                let pencil = Finger(from, window, 0)
                Finger.send([pencil])
                for step in 1...6 {
                    await wait(0.012)
                    pencil.be(.moved, CGPoint(x: from.x + 3 * Double(step), y: from.y + 3 * Double(step)))
                    Finger.send([pencil])
                }
                Finger.kind = .direct
                let palm = Finger(spot(before.maxX + 120, before.maxY + 260), window, 1)
                pencil.be(.stationary)
                Finger.send([pencil, palm])
                for step in 7...60 {
                    await wait(0.012)
                    pencil.be(.moved, CGPoint(x: from.x + 3 * Double(step), y: from.y + 3 * Double(step)))
                    palm.be(.stationary)
                    Finger.send([pencil, palm])
                }
                check(!strip.hands.isEmpty, "\(name): the palm has put it down")
                pencil.be(.ended)
                palm.be(.stationary)
                Finger.send([pencil, palm])
                await wait(0.03)
                palm.be(.ended)
                Finger.send([palm])
                await wait(0.4)
                let after = kept(), way = 180 / scale
                check(near(after, before.offsetBy(dx: way, dy: way), 20 / scale), "\(name): it lay at \(before), was carried by \(Int(way)) and lies at \(after)")
                if !strip.hands.isEmpty {
                    let touch = Finger(spot(after.maxX + 90, after.maxY + 90), window, 0)
                    Finger.send([touch])
                    await wait(0.05)
                    touch.be(.ended)
                    Finger.send([touch])
                    for _ in 0..<40 where !strip.hands.isEmpty { await wait(0.02) }
                }
                calm("\(name), then a tap beside it")
                check(near(kept(), after), "\(name): the tap beside it moved it")
                // The pen writes at once again.
                let drawn = lines()
                Finger.kind = .pencil
                await play([Glide(from: spot(120, 120), to: spot(260, 150), start: 0.02, long: 0.3)])
                await wait(1.5)
                check(lines() == drawn + 1, "\(name): \(lines() - drawn) lines after the first stroke that comes then")
            } else { check(false, "\(name): nothing is in the hand") }
        }
        say("grip: \(tried) times in \(Int(CACurrentMediaTime() - begun)) s, \(wrong) things wrong")
    }
}
