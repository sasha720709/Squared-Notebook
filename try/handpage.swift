import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// "handpage": the page on which somebody writes a sample of their hand. Every spot of a row's paper belongs to the paper, and a
    /// finger that begins where the last letter is written leaves a line there. What stands beside it takes back one line after the
    /// other, "Next" waits for every row, and the rows stay as wide when the iPad is turned. LOOK at the pictures.
    func handPage() async {
        UserDefaults.standard.set(false, forKey: "pencil")
        for sample in Sample.all where ["en", "he"].contains(sample.language) {
            await handPage(sample)
        }
        say("handpage: \(wrong) wrong")
    }

    private func handPage(_ sample: Sample) async {
        let name = sample.language, host = UIHostingController(rootView: SampleView(sample: sample))
        addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 744, height: 890)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Voices.on()
        await wait(1.2)
        guard let window = view.window else { return check(false, "\(name): no window") }

        func papers(_ view: UIView) -> [PKCanvasView] {
            var all: [PKCanvasView] = []
            for one in view.subviews {
                if let paper = one as? PKCanvasView { all.append(paper) } else { all += papers(one) }
            }
            return all
        }
        func every(_ thing: NSObject, _ word: String, _ deep: Int = 0) -> [NSObject] {
            if thing.isAccessibilityElement { return thing.accessibilityLabel == word ? [thing] : [] }
            guard deep < 60 else { return [] }
            var all: [NSObject] = [], seen = Set<ObjectIdentifier>()
            let inside = (thing.accessibilityElements as? [NSObject] ?? []) + ((thing as? UIView)?.subviews ?? [])
            for one in inside where seen.insert(ObjectIdentifier(one)).inserted { all += every(one, word, deep + 1) }
            return all
        }
        func undos() -> [NSObject] { every(host.view, String(localized: "Undo")).filter { !$0.accessibilityTraits.contains(.notEnabled) } }
        func place(_ thing: NSObject) -> CGRect { thing.accessibilityFrame }
        func next() -> NSObject? { every(host.view, String(localized: "Next")).first }
        func look(_ what: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append(("\(name) \(what)", UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }))
        }
        /// Spots of the papers that something else would get.
        func lost() -> [String] {
            var all: [String] = []
            for (row, paper) in papers(host.view).enumerated() {
                for x in stride(from: 4.0, to: Double(paper.bounds.width), by: 11) {
                    for y in stride(from: 4.0, to: Double(paper.bounds.height), by: 11) {
                        let hit = window.hitTest(paper.convert(CGPoint(x: x, y: y), to: nil), with: nil)
                        if hit?.isDescendant(of: paper) != true { all.append("row \(row) at \(Int(x)) \(Int(y))") }
                    }
                }
            }
            return all
        }
        func line(_ x: Double) -> PKStroke {
            let points = (0..<12).map { PKStrokePoint(location: CGPoint(x: x + Double($0), y: 30 + 2 * Double($0)), timeOffset: 0.01 * Double($0), size: CGSize(width: 2.4, height: 2.4), opacity: 1, force: 1, azimuth: 0, altitude: 1) }
            return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date()))
        }

        let rows = papers(host.view), wide = rows.map { Double($0.bounds.width) }
        say("\(name): \(rows.count) rows, \(wide.map { Int($0) }) wide")
        check(rows.count == sample.steps[0].count, "\(name): \(rows.count) rows, and not \(sample.steps[0].count)")
        check(undos().isEmpty, "\(name): something can be taken back on an empty page")
        check(next()?.accessibilityTraits.contains(.notEnabled) != false, "\(name): one could go on with nothing written")
        var nobody = lost()
        check(nobody.isEmpty, "\(name), empty: \(nobody.count) spots aren't the paper's, \(nobody.prefix(3))")
        look("empty")

        // Letters in every row, the last one at the very end.
        for (at, paper) in rows.enumerated() {
            let cells = Double(max(sample.steps[0][at].letters.count, 2)), cell = wide[at] / cells
            paper.drawing = PKDrawing(strokes: (0..<Int(cells)).map { line((Double($0) + 0.4) * cell) })
        }
        await wait(0.6)
        check(undos().count == rows.count, "\(name): \(undos().count) rows can be taken back, and not \(rows.count)")
        check(next().map { !$0.accessibilityTraits.contains(.notEnabled) } == true, "\(name): with something in every row one can't go on")
        nobody = lost()
        check(nobody.isEmpty, "\(name), written: \(nobody.count) spots aren't the paper's, \(nobody.prefix(3))")
        for (at, one) in undos().enumerated() {
            for paper in papers(host.view) {
                let both = place(one).intersection(UIAccessibility.convertToScreenCoordinates(paper.bounds, in: paper))
                check(both.isNull || both.width < 1 || both.height < 1, "\(name): undo \(at) lies on a paper, \(both)")
            }
        }
        look("written")

        // One line after the other, and the other rows keep theirs.
        for (at, paper) in rows.enumerated() {
            let before = rows.map { $0.drawing.strokes.count }
            guard at < undos().count else { check(false, "\(name): no undo for row \(at)"); break }
            check(undos()[at].accessibilityActivate(), "\(name): the undo of row \(at) doesn't answer")
            await wait(0.4)
            var right = before
            right[at] -= 1
            let now = rows.map { $0.drawing.strokes.count }
            check(now == right, "\(name): after the undo of row \(at) there are \(now) lines, and not \(right)")
            _ = paper
        }

        // A finger that begins where the last letter is written.
        if let last = rows.last {
            let edge = last.convert(last.bounds, to: nil), x = sample.right ? edge.minX + 12 : edge.maxX - 30
            for turn in 1...3 {
                let before = last.drawing.strokes.count
                await play([Glide(from: CGPoint(x: x, y: edge.minY + 16), to: CGPoint(x: x + 14, y: edge.minY + 52), long: 0.6)])
                await wait(0.9)
                let now = last.drawing.strokes.count
                say("  \(name), a finger at the end of the last row, \(turn): \(before) lines, then \(now)")
                // PencilKit doesn't hear the very first touch of a program.
                if turn > 1 { check(now == before + 1, "\(name): a finger at the end of the row left \(now - before) lines") }
            }
        }

        // Turned.
        host.view.frame = CGRect(x: 0, y: 0, width: 840, height: 744)
        await wait(0.8)
        let turned = papers(host.view).map { Double($0.bounds.width) }
        check(turned.count == wide.count && zip(turned, wide).allSatisfy { abs($0 - $1) < 1 }, "\(name): turned the rows are \(turned.map { Int($0) }) wide, and were \(wide.map { Int($0) })")
        nobody = lost().filter { _ in host.view.frame.height > 700 }
        check(nobody.isEmpty, "\(name), turned: \(nobody.count) spots aren't the paper's, \(nobody.prefix(3))")
        look("turned")
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
        await wait(0.3)
    }
}
