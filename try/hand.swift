import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// "ownhand key": nothing was ever written, and "2 + 2 =" gets its 4. Then the app learns a hand from the lines of a page, the
    /// AI writes in it, and lines are finished in it: shown, kept by a tap of the Pencil, gone when somebody writes on. LOOK at the pictures.
    func ownHand() async {
        Key.allow(.claude, true)
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        UserDefaults.standard.set(true, forKey: "pencil")
        let cloud = Cloud(store), reading = Reading(store), stage = Stage()
        Stage.now = stage
        OwnHand.shared.forget()
        // Somebody writes: letters of one of the styles, each time a little different.
        var writer = Hand()
        (writer.tall, writer.pen) = (9, 1.3)
        func write(_ words: String, _ x: Double, _ y: Double, climb: Double = 0) {
            writer.styles = [0]
            strip.page?.edit { old, _ in
                (PKDrawing(strokes: old.strokes + writer.filled(words, OwnHand.general).ink(words, tall: 9, gap: 40, pen: 2, color: .black, seed: UInt64(y)).strokes.map { one in
                    PKStroke(ink: one.ink, path: PKStrokePath(controlPoints: Array(one.path), creationDate: .now), transform: CGAffineTransform(a: 1, b: climb, c: 0, d: 1, tx: x, ty: y))
                }), nil)
            }
        }

        func shoot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }
        let book = make(2, down: false), page = store[book]!.pages[0]
        open(book)
        await wait(1.2)
        let chat = Chat()
        chat.open(book, on: desk)
        func ask(_ name: String, _ input: [String: Any]) async -> String {
            stage.script = [("", [("edit", input)]), ("Done.", [])]
            chat.ask(Turn(text: name), page: Task { Data() }, sight: desk.sight(), along: [], shelf: Shelf(store: store, cloud: cloud, reading: reading, id: book))
            for _ in 0..<160 where chat.busy { await wait(0.1) }
            let result = (stage.heard.last ?? []).flatMap { $0["content"] as? [[String: Any]] ?? [] }.last { $0["type"] as? String == "tool_result" }?["content"] as? [[String: Any]]
            let said = result?.first?["text"] as? String ?? ""
            say("\(name): \(said.replacingOccurrences(of: "\n", with: " / ").prefix(400))")
            return said
        }
        func px(_ left: Double, _ top: Double, _ right: Double, _ bottom: Double, _ words: String) -> [String: Any] {
            let box = desk.sight()!.pixels(CGRect(x: left, y: top, width: right - left, height: bottom - top))
            return ["kind": "handwriting", "left": Int(box.minX), "top": Int(box.minY), "right": Int(box.maxX), "bottom": Int(box.maxY), "words": words]
        }
        func count() -> Int { strip.page?.drawing.strokes.count ?? -1 }
        check(OwnHand.general.letters.count > 150, "the general letters aren't there: \(OwnHand.general.letters.count)")
        UserDefaults.standard.set(true, forKey: Foresight.key)
        desk.pick(.pen)
        stage.plain = "READ: 2 + 2 =\nNEXT: 4"
        write("2 + 2 =", 80, 100)
        await wait(6)
        shoot("the very first: 2 + 2 =")
        check(strip.page?.ghost != nil, "2 + 2 = gets nothing, \(Foresight.shared.trouble ?? "no trouble"), known \(OwnHand.shared.all[book]?.hand.forms.keys.sorted() ?? [])")
        desk.undo()
        await wait(0.5)
        UserDefaults.standard.set(false, forKey: Foresight.key)
        OwnHand.shared.forget()
        let said = ["The quick brown fox jumps over a lazy dog", "We meet at the station before the lesson", "I write my notes by hand every morning", "A matrix has 3 rows and 15 columns.", "ניפגש בתחנה לפני השיעור", "What is the fastest way to solve this?"]
        for (at, one) in said.enumerated() { write(one, Hand.isRight(one) ? 300 : 80, 80 + Double(at) * 60) }
        await wait(0.5)
        shoot("what stands there")
        stage.plain = said.reversed().enumerated().map { "\($0 + 1): \($1)" }.joined(separator: "\n")
        let begun = CACurrentMediaTime()
        await desk.meet()
        let known = OwnHand.shared.all[book]?.hand.forms ?? [:], wanted = Set(said.joined().filter { $0 != " " }.map(String.init))
        say("met: \(known.count) of \(wanted.count) letters, missing \(wanted.subtracting(known.keys).sorted()), \(CACurrentMediaTime() - begun) s, high \(OwnHand.shared.all[book]?.hand.tall ?? 0)")
        check(Double(known.count) > Double(wanted.count) * 0.7, "only \(known.count) letters were learned")
        desk.addPage(.after)
        await wait(1.5)
        let before = count()
        _ = await ask("write", ["add": [px(60, 80, 600, 160, "A matrix is invertible when its determinant is not zero. Then Ax = b has one solution."), px(200, 300, 700, 360, "ניפגש בתחנה לפני 15 השיעור"), px(60, 80, 400, 120, "And this has to go elsewhere")]])
        await wait(0.8)
        shoot("the AI writes")
        let after = count()
        check(after > before + 60, "only \(after - before) strokes were written")
        if let boxes = strip.page?.drawing.strokes.map(\.renderBounds) { check(boxes.allSatisfy { CGRect(x: 0, y: 0, width: Paper.size.width, height: Paper.size.height).contains($0) }, "something is beside the page") }
        desk.undo()
        await wait(0.6)
        check(count() == before, "after undo \(count()) strokes, and not \(before)")
        // Lines that are finished.
        UserDefaults.standard.set(true, forKey: Foresight.key)
        guard let window = view.window else { return }
        func spot(_ box: CGRect) -> CGPoint { strip.page!.convert(strip.page!.place(of: box).origin, to: nil) }
        func pen(_ from: CGPoint, _ to: CGPoint) async {
            (Finger.kind, Pen.plain) = (.pencil, false)
            let finger = Finger(from, window, 0)
            Finger.send([finger])
            for step in 1...6 {
                await wait(0.02)
                finger.be(.moved, CGPoint(x: from.x + (to.x - from.x) * Double(step) / 6, y: from.y + (to.y - from.y) * Double(step) / 6))
                Finger.send([finger])
            }
            finger.be(.ended)
            Finger.send([finger])
            await wait(0.4)
        }
        desk.pick(.pen)
        for (words, y, answer) in [("2 + 2 =", 104.0, "4"), ("17 - 9 =", 164.0, "8"), ("Meeting with Dana about", 224.0, "the new offer"), ("We meet at the station before the lesson and then we go", 440.0, "to the library to study")] {
            stage.plain = "READ: \(words)\nNEXT: \(answer)"
            write(words, 80, y)
            let was = count()
            await wait(4)
            shoot("faint after “\(words)”")
            guard let ghost = strip.page?.ghost else {
                if let page = strip.page, let spot = Foresight.Spot(page.drawing, page.size) { say("SPOT \(spot.box) base \(spot.base) tall \(spot.tall) climb \(spot.climb) last \(spot.last) gap \(Hand.gap(spot.tall)) page \(page.size) free \(page.free(CGRect(x: spot.box.minX, y: spot.box.maxY + 1, width: 300, height: 30))) writes \(spot.write(answer, true, words, page, book)?.count ?? -1)") } else { say("SPOT none") }
                check(false, "“\(words)”: nothing appears, \(Foresight.shared.trouble ?? "no trouble")"); continue }
            check(count() == was, "it was ink before anybody wanted it")
            if let page = strip.page, let spot = Foresight.Spot(page.drawing, page.size) { say("SIZE line \(spot.tall), ghost \(Learner.level(Hand.dots(ghost.strokes))?.tall ?? 0), box \(ghost.box)") }
            let middle = spot(CGRect(x: ghost.box.midX, y: ghost.box.midY, width: 0, height: 0))
            await pen(middle, middle)
            check(strip.page?.ghost == nil && count() == was + ghost.strokes.count, "kept: \(count()) strokes, and not \(was + ghost.strokes.count)")
            shoot("kept")
            await wait(2)
            check(strip.page?.ghost == nil, "something follows by itself")
            desk.undo()
            await wait(0.5)
            check(count() == was, "undo leaves \(count()) strokes, and not \(was)")
        }
        stage.plain = "READ: Meeting with Dana about\nNEXT: the kitchen"
        write("Meeting with Dana about", 80, 600)
        let was = count()
        await wait(4)
        check(strip.page?.ghost != nil, "the third time nothing appears")
        if let box = strip.page?.ghost?.box { await pen(spot(CGRect(x: box.minX + 10, y: box.midY, width: 0, height: 0)), spot(CGRect(x: box.minX + 60, y: box.midY + 14, width: 0, height: 0))) }
        check(strip.page?.ghost == nil && count() == was + 1, "writing on: \(count() - was) strokes more, and it is \(strip.page?.ghost == nil ? "gone" : "still there")")
        for answer in ["0", "~", "$x^2$", "?"] {
            stage.plain = "READ: ?\nNEXT: \(answer)"
            write("Meeting with Dana about", 80, 700 + Double.random(in: 0...1))
            await wait(2)
            check(strip.page?.ghost == nil, "“\(answer)” was shown")
            desk.undo()
            await wait(0.3)
        }

        // A line that climbs goes on as it climbs, to the right and to the left.
        desk.addPage(.after)
        await wait(1.5)
        for (words, x, y, climb, answer) in [("We meet at the station before the", 80.0, 300.0, -0.05, "lesson of today"), ("ניפגש בתחנה לפני השיעור", 400.0, 500.0, 0.05, "של היום")] {
            stage.plain = "READ: \(words)\nNEXT: \(answer)"
            write(words, x, y, climb: climb)
            await wait(4)
            shoot("a line that climbs, “\(words)”")
            let knows = OwnHand.shared.hand(for: answer, in: desk.notebook) ?? Hand()
            guard let ghost = strip.page?.ghost, let level = Learner.level(Hand.dots(ghost.strokes), answer, OwnHand.general, knows) else { check(false, "“\(words)”, which climbs: nothing appears"); continue }
            let middle = Double(ghost.box.midX), wanted = y + climb * (middle - x), found = level.base + level.climb * middle
            say("CLIMB \(words): stands at \(found), the line goes on at \(wanted), \(level.climb) and not \(climb)")
            check(abs(found - wanted) < 4.5, "“\(words)”, which climbs: \(found - wanted) points beside the line")
        }

        // The pages for it.
        func put(_ all: some View, _ name: String, _ language: String = "en") async {
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(reading).environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight)))
            host.view.frame = CGRect(x: 0, y: 0, width: 834, height: 900)
            view.addSubview(host.view)
            await wait(1.2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }))
            host.view.removeFromSuperview()
        }
        await put(NavigationStack { Sheeted { OwnHandRow() } }, "the page")
        await put(NavigationStack { Sheeted { OwnHandRow() } }, "the page in Hebrew", "he")
        OwnHand.shared.forget()
        // The files go a moment later, beside the main thread.
        await wait(0.5)
        check(!OwnHand.shared.knows && !FileManager.default.fileExists(atPath: URL.applicationSupportDirectory.appending(path: "hands").path), "it isn't forgotten")
        say("ownhand: \(wrong) wrong")
    }
}
