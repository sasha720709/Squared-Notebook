import CoreText
import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// "ownhand key": a sample is written with the letters of a font, learned as somebody's hand, and then the AI writes in it, and
    /// lines are finished in it: shown, kept by a tap of the Pencil, and gone when somebody writes on. LOOK at the pictures.
    func ownHand() async {
        Key.allow(.claude, true)
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        UserDefaults.standard.set(true, forKey: "pencil")
        let cloud = Cloud(store), reading = Reading(store), stage = Stage()
        Stage.now = stage
        for one in Sample.all { OwnHand.shared.keep(nil, one.language) }
        func letter(_ sign: String, _ size: Double) -> [[CGPoint]] {
            let font = UIFont(name: "BradleyHandITCTT-Bold", size: size) ?? UIFont.systemFont(ofSize: size)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: sign, attributes: [.font: font]))
            var all: [[CGPoint]] = []
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let used = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
                var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                for glyph in glyphs {
                    CTFontCreatePathForGlyph(used, glyph, nil)?.applyWithBlock { part in
                        let points = part.pointee.points
                        func at(_ i: Int) -> CGPoint { CGPoint(x: points[i].x, y: -points[i].y) }
                        switch part.pointee.type {
                        case .moveToPoint: all.append([at(0)])
                        case .addLineToPoint: all[all.count - 1].append(at(0))
                        case .addQuadCurveToPoint: all[all.count - 1] += [at(0), at(1)]
                        case .addCurveToPoint: all[all.count - 1] += [at(0), at(1), at(2)]
                        default: break
                        }
                    }
                }
            }
            return all.filter { $0.count > 2 }
        }
        func stroke(_ points: [CGPoint], _ x: Double, _ y: Double) -> PKStroke {
            PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points.enumerated().map { PKStrokePoint(location: CGPoint(x: $1.x + x, y: $1.y + y), timeOffset: 0.01 * Double($0), size: Line.size(1.4), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: .now))
        }
        func row(_ row: Row, _ wide: Double, _ right: Bool) -> PKDrawing {
            var all: [PKStroke] = [], x = 20.0
            if row.single {
                let cell = wide / Double(row.letters.count)
                for (at, sign) in row.letters.enumerated() { all += letter(sign, 26).map { stroke($0, (Double(right ? row.letters.count - 1 - at : at) + 0.3) * cell, 56) } }
                return PKDrawing(strokes: all)
            }
            if right { x = wide - 20 }
            for sign in row.text {
                let lines = letter(String(sign), 22), far = lines.joined().map(\.x).max() ?? 0
                if right { x -= sign == " " ? 14 : far + 1.5 }
                all += lines.map { stroke($0, x, 56) }
                if !right { x += sign == " " ? 14 : far + 1.5 }
            }
            return PKDrawing(strokes: all)
        }
        for sample in Sample.all where ["en", "he"].contains(sample.language) {
            let rows = sample.steps.joined().map { one -> (row: Row, ink: [[Hand.Dot]]) in
                var wide = one
                wide.wide = 700
                return (wide, Hand.dots(row(one, 700, sample.right)))
            }
            let begun = CACurrentMediaTime(), right = sample.right
            let found = await Task.detached { Learner.learn(rows, right: right) }.value
            say("\(sample.language): \(found.hand.forms.count) letters, a small one is \(found.hand.tall) high, \(found.cuts.count) found in words, unclear \(found.unclear), \(CACurrentMediaTime() - begun) s")
            check(found.unclear.isEmpty, "\(sample.language): rows that weren't understood: \(found.unclear)")
            let all = Set(sample.steps.joined().flatMap(\.letters))
            check(all.isSubset(of: found.hand.forms.keys), "\(sample.language): letters are missing: \(all.subtracting(found.hand.forms.keys))")
            OwnHand.shared.keep(found.hand, sample.language)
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
        let none = await ask("Russian", ["add": [px(60, 80, 600, 160, "Привет")]])
        check(none.contains("no") && count() == before, "Russian was written without a sample")

        // Lines that are finished.
        UserDefaults.standard.set(true, forKey: Foresight.key)
        guard let hand = OwnHand.shared.hand(for: "about"), let window = view.window else { return say("WRONG no hand") }
        func line(_ words: String, _ x: Double, _ y: Double) {
            strip.page?.edit { old, _ in
                (PKDrawing(strokes: old.strokes + hand.ink(words, tall: 9, gap: 40, pen: 2, color: .black, seed: 5).strokes.map { one in
                    PKStroke(ink: one.ink, path: PKStrokePath(controlPoints: Array(one.path), creationDate: .now), transform: CGAffineTransform(translationX: x, y: y))
                }), nil)
            }
        }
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
        for (words, y, answer) in [("Meeting with Dana about", 200.0, "the new offer"), ("We meet at the station before the lesson and then we go", 440.0, "to the library to study")] {
            stage.plain = answer
            line(words, 80, y)
            let was = count()
            await wait(2.4)
            shoot("faint after “\(words)”")
            guard let ghost = strip.page?.ghost else {
                if let page = strip.page, let spot = Foresight.Spot(page.drawing, page.size) { say("SPOT \(spot.box) base \(spot.base) tall \(spot.tall) climb \(spot.climb) last \(spot.last) gap \(Hand.gap(spot.tall)) page \(page.size) free \(page.free(CGRect(x: spot.box.minX, y: spot.box.maxY + 1, width: 300, height: 30))) writes \(spot.write(answer, true, page)?.count ?? -1)") } else { say("SPOT none") }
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
        stage.plain = "the kitchen"
        line("Meeting with Dana about", 80, 600)
        let was = count()
        await wait(2.4)
        check(strip.page?.ghost != nil, "the third time nothing appears")
        if let box = strip.page?.ghost?.box { await pen(spot(CGRect(x: box.minX + 10, y: box.midY, width: 0, height: 0)), spot(CGRect(x: box.minX + 60, y: box.midY + 14, width: 0, height: 0))) }
        check(strip.page?.ghost == nil && count() == was + 1, "writing on: \(count() - was) strokes more, and it is \(strip.page?.ghost == nil ? "gone" : "still there")")
        for answer in ["0", "~", "$x^2$", "Привет"] {
            stage.plain = answer
            line("Meeting with Dana about", 80, 700 + Double.random(in: 0...1))
            await wait(2)
            check(strip.page?.ghost == nil, "“\(answer)” was shown")
            desk.undo()
            await wait(0.3)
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
        await put(NavigationStack { OwnHandPage() }, "the page")
        await put(NavigationStack { OwnHandPage() }, "the page in Hebrew", "he")
        for sample in Sample.all.prefix(3) { await put(SampleView(sample: sample), "the sample \(sample.language)", sample.language == "he" ? "he" : "en") }
        say("ownhand: \(wrong) wrong")
    }
}
