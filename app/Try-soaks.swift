import PencilKit
import UIKit

extension Try {
    /// The highlighter over print: what is dark stays dark, unless some ink would get lost that way.
    func soaks() async {
        let paper = CGRect(x: 0, y: 0, width: 595, height: 842), k = 840.0 / 595
        func made(_ tones: [Bool]) -> Data { UIGraphicsPDFRenderer(bounds: paper).pdfData { context in
            for dark in tones {
                context.beginPage()
                (dark ? UIColor(red: 0.08, green: 0.1, blue: 0.25, alpha: 1) : .white).setFill()
                context.fill(paper)
                (dark ? UIColor.white : .black).setFill()
                context.fill(CGRect(x: 60, y: 80, width: 200, height: 60))
                (String(repeating: "What is printed has to stay dark under the highlighter. ", count: 8) as NSString).draw(in: CGRect(x: 60, y: 170, width: 470, height: 200), withAttributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: dark ? UIColor.white : .black])
                UIColor(red: 0.75, green: 0.86, blue: 1, alpha: 1).setFill()
                context.fill(CGRect(x: 60, y: 420, width: 200, height: 60))
            }
        } }
        let folder = FileManager.default.temporaryDirectory, file = folder.appending(path: "Print.pdf"), other = folder.appending(path: "Dark.pdf")
        try! made([false, true, false, false]).write(to: file)
        try! made([true]).write(to: other)
        func line(_ ink: PKInk, _ from: CGPoint, _ to: CGPoint, _ wide: Double) -> PKStroke {
            PKStroke(ink: ink, path: PKStrokePath(controlPoints: (0...30).map { step in
                let part = Double(step) / 30
                return PKStrokePoint(location: CGPoint(x: (from.x + (to.x - from.x) * part) * k, y: (from.y + (to.y - from.y) * part) * k), timeOffset: part, size: CGSize(width: wide, height: wide), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: .now))
        }
        let light = PKInk(.marker, color: Ink.color(Ink.lights[0])), blue = PKInk(.pen, color: Ink.color("2338B8")), white = PKInk(.pen, color: .white)
        func shot() -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
        }
        let over = line(blue, CGPoint(x: 220, y: 60), CGPoint(x: 220, y: 500), 8), beside = line(blue, CGPoint(x: 330, y: 60), CGPoint(x: 330, y: 500), 8)
        let marks = [line(light, CGPoint(x: 40, y: 110), CGPoint(x: 560, y: 110), 36), line(light, CGPoint(x: 50, y: 206), CGPoint(x: 500, y: 206), 34), line(light, CGPoint(x: 40, y: 450), CGPoint(x: 310, y: 450), 36)]
        // When the ink is seen after a notebook has been opened: first without a highlighter, then with one, each twice.
        for (name, ink) in [("without a highlighter", [over]), ("with one", [beside] + marks), ("without a highlighter, again", [over]), ("with one, again", [beside] + marks)] {
            let book = store.add(name, in: nil).id
            let new = try! await Papers.take(file, into: book)
            store.update(book) {
                $0.pages = new.map(\.page)
                $0.prints = Dictionary(uniqueKeysWithValues: new.map { ($0.page.uuidString, $0.print) })
            }
            for page in new { try! Disk.write(PKDrawing(strokes: ink).dataRepresentation(), to: Disk.ink(book, page.page)) }
            open(book)
            let start = CACurrentMediaTime(), x = ink.count == 1 ? 220.0 : 330
            var told: [String] = []
            for _ in 0..<9 {
                await wait(0.25)
                guard let one = alive().first(where: { $0.index == 0 }) else { continue }
                let image = shot(), near = one.place.width / 595
                let seen = [70.0, 155, 390, 490].map { color(image, CGPoint(x: one.place.minX + x * near, y: one.place.minY + $0 * near)) }.map { $0.count == 3 && $0[2] > $0[0] + 60 ? "x" : "-" }.joined()
                told.append(String(format: "%.1f %@%@", CACurrentMediaTime() - start, seen, strip.page?.soaked == true ? " soaked" : ""))
            }
            say("ink \(name): " + told.joined(separator: ", "))
        }
        let book = store.add("Print", in: nil).id
        var new = try! await Papers.take(file, into: book)
        let dark = try! await Papers.take(other, into: book)
        let prints = Dictionary(uniqueKeysWithValues: new.map { ($0.page.uuidString, $0.print) })
        let first = new[0].print
        // Two squared pages with a picture each, a light one and a dark one.
        new.insert((page: UUID(), print: first), at: 3)
        new.insert((page: UUID(), print: dark[0].print), at: 4)
        store.update(book) {
            $0.pages = new.map(\.page)
            $0.prints = prints
            $0.pictures = [new[3].page.uuidString: [Picture(file: first.file, box: CGRect(x: 0, y: 0, width: 840, height: 1188))], new[4].page.uuidString: [Picture(file: dark[0].print.file, box: CGRect(x: 0, y: 0, width: 840, height: 1188))]]
        }
        let inks = [[beside] + marks, [over] + marks, [beside] + marks + [line(white, CGPoint(x: 70, y: 90), CGPoint(x: 250, y: 90), 10)], [over] + marks, [over] + marks, [beside, line(light, CGPoint(x: 70, y: 110), CGPoint(x: 250, y: 110), 36), marks[2]]]
        for (index, page) in new.enumerated() { try! Disk.write(PKDrawing(strokes: inks[index]).dataRepresentation(), to: Disk.ink(book, page.page)) }
        let places = ["bar": CGPoint(x: 100, y: 110), "paper": CGPoint(x: 290, y: 110), "box": CGPoint(x: 100, y: 450), "over the bar": CGPoint(x: 220, y: 90), "over paper": CGPoint(x: 220, y: 390), "beside": CGPoint(x: 330, y: 390)]
        for tool in [Tool.pen, .marker] {
            open(book)
            desk.pick(tool)
            for index in new.indices {
                desk.go(to: index)
                await wait(1.4)
                guard let page = strip.page, let one = alive().first(where: { $0.index == index }) else { continue }
                let image = shot(), near = one.place.width / 595
                say("\(tool.rawValue), page \(index), soaked \(page.soaked), sunk \(page.sunk): " + places.sorted { $0.key < $1.key }.map { "\($0.key) \(color(image, CGPoint(x: one.place.minX + $0.value.x * near, y: one.place.minY + $0.value.y * near)))" }.joined(separator: ", "))
                shots.append(("\(tool.rawValue), page \(index)", image))
            }
        }
        // A line on its way, and one that has come.
        desk.pick(.pen)
        desk.go(to: 0)
        await wait(1.4)
        if let page = strip.page {
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * k, y: y * k) }
            check(page.soaked, "not soaked at the start")
            page.trail = (0, 0)
            page.wade([at(400, 600), at(400, 300), at(420, 206)])
            check(page.soaked, "a line on paper and over words changes it")
            page.wade([at(200, 100)])
            check(page.soaked, "one point on the bar changes it already")
            page.wade([at(201, 101), at(202, 102)])
            check(!page.soaked, "a line on the bar would get lost")
            page.canvas.drawing = page.canvas.drawing.appending(PKDrawing(strokes: [over]))
            check(!page.soaked, "the line that has come would get lost")
            await wait(0.6)
            check(!page.soaked && page.sunk, "later the line on the bar would get lost")
            let image = shot()
            if let one = alive().first(where: { $0.index == 0 }) { say("written over the bar: \(color(image, CGPoint(x: one.place.minX + 220 * one.place.width / 595, y: one.place.minY + 90 * one.place.width / 595)))") }
            shots.append(("written over the bar", image))
            desk.undo()
            await wait(1)
            check(page.soaked, "not soaked again after undo, \(page.canvas.drawing.strokes.count) strokes")
            desk.pick(.marker)
            page.trail = (0, 0)
            page.wade([at(100, 100), at(120, 100)])
            check(!page.soaked, "the highlighter on the bar isn't seen")
            page.wade([at(300, 100), at(320, 100), at(340, 100)])
            check(page.soaked, "the highlighter that crossed the bar")
            desk.pick(.eraser)
            page.trail = (0, 0)
            page.wade([at(100, 100), at(120, 100)])
            check(page.soaked, "the eraser changes it")
        }
        guard let notebook = store[book] else { return }
        for (index, page) in new.enumerated() {
            let image = Export.picture(notebook, page.page, scale: 1), near = image.size.width / 595
            say("saved, page \(index): " + places.sorted { $0.key < $1.key }.map { "\($0.key) \(color(image, CGPoint(x: $0.value.x * near, y: $0.value.y * near)))" }.joined(separator: ", "))
            shots.append(("saved, page \(index)", image))
        }
        let whole = Export.pdf(notebook)
        if let source = CGDataProvider(data: whole as CFData), let document = CGPDFDocument(source) {
            for index in 1...document.numberOfPages {
                guard let page = document.page(at: index) else { continue }
                let image = Papers.image(Papers.Leaf(page), CGSize(width: 840, height: 1188)), near = 840.0 / 595
                say("PDF, page \(index - 1): " + places.sorted { $0.key < $1.key }.map { "\($0.key) \(color(image, CGPoint(x: $0.value.x * near, y: $0.value.y * near)))" }.joined(separator: ", "))
            }
        }
        // How long it takes to look at a page that is full of ink.
        let tone = Papers.tone(book, dark[0].print, [], Paper.size)
        var many: [PKStroke] = []
        for number in 0..<4000 {
            let x = Double(40 + number % 500), y = Double(60 + number % 700)
            many.append(line(blue, CGPoint(x: x, y: y), CGPoint(x: x + 20, y: y + 10), 6))
        }
        let begun = CACurrentMediaTime(), lost = many.filter { tone?.sinks($0) == true }.count
        say(String(format: "looking at 4000 lines took %.0f ms, \(lost) would get lost", (CACurrentMediaTime() - begun) * 1000))
        let again = CACurrentMediaTime()
        _ = Papers.tone(book, first, [], Paper.size)
        say(String(format: "looking at a print took %.0f ms", (CACurrentMediaTime() - again) * 1000))
    }
}
