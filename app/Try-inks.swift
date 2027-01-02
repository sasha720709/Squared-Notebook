import CryptoKit
import PencilKit
import UIKit

extension Try {
    /// "inks": while the app isn't on the screen PencilKit can't draw a picture, and the lines come from `Nib`. They have to be
    /// where PencilKit has them, as thick and about as dark: for every ink, moved, turned, partly erased, on dark paper and
    /// under the highlighter. First it says how PencilKit draws each ink here, for the numbers in `Nib.look`.
    /// "inks short" leaves these numbers out.
    func inks() async {
        struct Seen {
            var wide = 0, high = 0
            var bytes: [UInt8] = []
            func covers(_ x: Int, _ y: Int) -> Double { Double(bytes[(y * wide + x) * 4 + 3]) / 255 }
            func sum(_ columns: Range<Int>, _ rows: Range<Int>) -> Double { rows.reduce(0) { all, y in all + columns.reduce(0) { $0 + covers($1, y) } } }
        }
        func look(_ image: UIImage) -> Seen {
            guard let picture = image.cgImage else { return Seen() }
            var seen = Seen(wide: picture.width, high: picture.height, bytes: Array(repeating: 0, count: picture.width * picture.height * 4))
            seen.bytes.withUnsafeMutableBytes { place in
                let context = CGContext(data: place.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                context?.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            }
            return seen
        }
        func two(_ value: Double) -> String { String(format: "%.2f", value) }
        func name(_ type: PKInk.InkType) -> String { type.rawValue.replacingOccurrences(of: "com.apple.ink.", with: "") }

        var types: [PKInk.InkType] = [.pen, .pencil, .marker, .monoline, .fountainPen, .watercolor, .crayon]
        if #available(iOS 26, *) { types.append(.reed) }

        // MARK: How PencilKit draws
        /// A line of 60 points to the right, or down: how thick it is, how much it covers, how far it reaches beyond its ends.
        func measure(_ type: PKInk.InkType, _ wide: Double, _ high: Double, az: Double = 0, al: Double = 1, force: Double = 1, opacity: Double = 1, second: Double = 1, down: Bool = false, color: UIColor = .black) -> String {
            let points = (0...30).map { step in
                let along = 40 + 2 * Double(step)
                return PKStrokePoint(location: down ? CGPoint(x: 70, y: along) : CGPoint(x: along, y: 70), timeOffset: Double(step) / 100, size: CGSize(width: wide, height: high), opacity: opacity, force: force, azimuth: az, altitude: al, secondaryScale: second)
            }
            let line = PKStroke(ink: PKInk(type, color: color), path: PKStrokePath(controlPoints: points, creationDate: .now)), scale = 4
            var image = UIImage()
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent { image = PKDrawing(strokes: [line]).image(from: CGRect(x: 0, y: 0, width: 140, height: 140), scale: CGFloat(scale)) }
            let seen = look(image)
            guard seen.wide == 140 * scale, seen.high == 140 * scale else { return "\(seen.wide) x \(seen.high)" }
            func at(_ along: Int, _ across: Int) -> Double { down ? seen.covers(across, along) : seen.covers(along, across) }
            let rows = (0..<140 * scale).map { across in (60 * scale..<80 * scale).reduce(0) { $0 + at($1, across) } / Double(20 * scale) }
            let most = rows.max() ?? 0
            guard most > 0.01 else { return "nothing" }
            let thick = rows.reduce(0, +) / most / Double(scale), half = Double(rows.filter { $0 > most / 2 }.count) / Double(scale)
            let middle = rows.indices.filter { rows[$0] > most / 2 }
            let columns = (0..<140 * scale).map { along in middle.reduce(0) { $0 + at(along, $1) } / Double(middle.count) }
            let first = columns.firstIndex { $0 > most / 2 } ?? 0, last = columns.lastIndex { $0 > most / 2 } ?? 0
            return "\(two(thick)) (\(two(half))) covers \(two(most)) beyond \(two(40 - Double(first) / Double(scale))) \(two(Double(last + 1) / Double(scale) - 100))"
        }
        if !CommandLine.arguments.contains("short") {
            for type in types {
                say("\(name(type)), by size: " + [2.0, 3, 4, 6, 8, 12, 20].map { "\(Int($0)): " + measure(type, $0, $0) }.joined(separator: " | "))
                say("  across: " + [3.0, 4, 8, 12, 20].map { "\(Int($0)): " + measure(type, $0, $0, az: .pi / 2) }.joined(separator: " | "))
                say("  slantwise: " + [8.0, 20].map { "\(Int($0)): " + measure(type, $0, $0, az: .pi / 4) + ", the other way " + measure(type, $0, $0, az: -.pi / 4) }.joined(separator: " | "))
                say("  12 x 4: \(measure(type, 12, 4)) | down \(measure(type, 12, 4, down: true)) | leaning by a quarter \(measure(type, 12, 4, az: .pi / 2)) | by an eighth \(measure(type, 12, 4, az: .pi / 4)) | 4 x 12: \(measure(type, 4, 12)) | down \(measure(type, 4, 12, down: true))")
                say("  8, lightly: \(measure(type, 8, 8, force: 0.2)) | flat: \(measure(type, 8, 8, al: 0.4)) | half clear: \(measure(type, 8, 8, opacity: 0.5)) | second 0.5: \(measure(type, 8, 8, second: 0.5)) | clear colour: \(measure(type, 8, 8, color: UIColor.black.withAlphaComponent(0.5)))")
                await wait(0.02)
            }
            // What its own tools write.
            UserDefaults.standard.set(false, forKey: "pencil")
            UserDefaults.standard.set(News.updates.count, forKey: "news")
            let book = make(1, down: false)
            try? Disk.write(PKDrawing().dataRepresentation(), to: Disk.ink(book, store[book]!.pages[0]))
            open(book)
            await wait(0.8)
            Finger.kind = .direct
            await play([Glide(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 420, y: 320), long: 0.6)])
            await wait(1.5)
            for (index, tool) in [Tool.pen, .liner, .pencil, .marker, .fountain, .brush].enumerated() {
                desk.pick(tool)
                await wait(0.2)
                let before = strip.page?.drawing.strokes.count ?? 0, y = 200 + Double(index) * 90
                await play([Glide(from: CGPoint(x: 200, y: y), to: CGPoint(x: 600, y: y + 30), by: [CGPoint(x: 300, y: y + 40), CGPoint(x: 420, y: y - 20)], start: 0.05, long: 1.2)])
                await wait(1.6)
                guard let strokes = strip.page?.drawing.strokes, strokes.count > before, let stroke = strokes.last else { say("\(tool.rawValue): nothing was written"); continue }
                let path = stroke.path, some = [0, path.count / 3, path.count * 2 / 3, path.count - 1].map { path[$0] }
                say("\(tool.rawValue), \(short(Pen.width(tool))) wide, writes \(name(stroke.ink.inkType)): " + some.map { "\(two($0.size.width)) x \(two($0.size.height)), az \(two($0.azimuth)), al \(two($0.altitude)), force \(two($0.force)), covers \(two($0.opacity)), second \(two($0.secondaryScale))" }.joined(separator: " | "))
            }
            desk.close()
        }

        // MARK: The same lines from here
        UserDefaults.standard.removeObject(forKey: "nib.made")
        let learning = CACurrentMediaTime()
        await Nib.learn()
        say("looked at in \(Int((CACurrentMediaTime() - learning) * 1000)) ms: " + types.map { type in { "\(name(type)) \(two($0.times)) times and \(two($0.more)) more, covers \(two($0.covers)), flat \(two($0.flat))" }(Nib.look(type)) }.joined(separator: " | "))
        var pictures: [(String, UIImage, UIImage)] = []
        /// Writing of one ink. Its points are as large as people have them.
        func writing(_ type: PKInk.InkType, _ size: Double, _ at: CGPoint, _ color: UIColor, mask: Bool = false, moved: Bool = false, leans: Double = 0) -> PKStroke {
            let points = (0..<60).map { step in
                let along = Double(step), wide = size * (1 + 0.25 * sin(along / 5))
                return PKStrokePoint(location: CGPoint(x: at.x + along * 3, y: at.y + 16 * sin(along / 3.5) + 5 * sin(along / 1.9)), timeOffset: along / 60, size: CGSize(width: wide, height: wide), opacity: 1, force: 0.6, azimuth: 0.8 + leans * along / 60, altitude: 1)
            }
            let middle = CGPoint(x: at.x + 90, y: at.y)
            let move = moved ? CGAffineTransform(translationX: middle.x, y: middle.y).rotated(by: 0.3).scaledBy(x: 1.3, y: 1.3).translatedBy(x: -middle.x, y: -middle.y) : .identity
            return PKStroke(ink: PKInk(type, color: color), path: PKStrokePath(controlPoints: points, creationDate: .now), transform: move, mask: mask ? UIBezierPath(rect: CGRect(x: at.x - 20, y: at.y - 60, width: 110, height: 120)) : nil)
        }
        /// How much ink there is compared with PencilKit, and how much of it is in the same places.
        func compare(_ name: String, _ drawing: PKDrawing, dark: Bool = false, _ much: ClosedRange<Double>, _ same: Double) {
            let box = CGRect(x: 0, y: 0, width: 420, height: 130), scale = 2.0
            let theirs = Export.ink(drawing, box, scale, dark: dark), ours = Nib.draw(Ink.fit(drawing, dark: dark), box, scale, dark: dark), a = look(theirs), b = look(ours)
            pictures.append((name + (dark ? ", dark" : ""), theirs, ours))
            guard a.wide == b.wide, a.high == b.high, a.wide > 0 else { return check(false, "\(name): \(a.wide) x \(a.high) from PencilKit, \(b.wide) x \(b.high) from here") }
            let all = (a.sum(0..<a.wide, 0..<a.high), b.sum(0..<b.wide, 0..<b.high))
            func most(_ seen: Seen) -> Double { (0..<seen.wide * seen.high).reduce(0) { max($0, Double(seen.bytes[$1 * 4 + 3]) / 255) } }
            let limits = (most(a) * 0.35, most(b) * 0.35)
            var both = 0, either = 0
            for y in 0..<a.high { for x in 0..<a.wide {
                let here = (a.covers(x, y) > limits.0, b.covers(x, y) > limits.1)
                if here.0 && here.1 { both += 1 }
                if here.0 || here.1 { either += 1 }
            } }
            let share = Double(both) / Double(max(either, 1)), times = all.1 / max(all.0, 0.001)
            say("\(name)\(dark ? ", dark" : ""): \(two(times)) times as much ink, \(Int(share * 100))% in the same places, covers \(two(most(b))) for \(two(most(a)))")
            check(much.contains(times) && share >= same, "\(name)\(dark ? ", dark" : ""): it doesn't look like PencilKit's")
        }
        let blue = Ink.color("2338B8")
        for type in types {
            let grain = type == .pencil || type == .watercolor || type == .crayon
            let size: Double
            switch type {
            case .marker: size = 18
            case .watercolor, .crayon: size = 10
            case .pencil: size = 4
            default: size = 3.6
            }
            let much: ClosedRange<Double> = grain ? 0.5...2 : 0.8...1.25, same: Double = grain ? 0.5 : 0.75
            let lines = PKDrawing(strokes: [writing(type, size, CGPoint(x: 24, y: 60), blue), writing(type, size, CGPoint(x: 224, y: 60), .black, mask: true)])
            compare(name(type), lines, much, same)
            compare(name(type) + ", turned", PKDrawing(strokes: [writing(type, size, CGPoint(x: 80, y: 62), blue, moved: true)]), much, same)
            compare(name(type), lines, dark: true, much, same)
            compare(name(type) + ", the pen turns", PKDrawing(strokes: [writing(type, size, CGPoint(x: 24, y: 60), blue, leans: 1.5)]), much, same)
        }
        // Highlighted words, as on most pages: what is under the highlighter stays as black as it was.
        for dark in [false, true] {
            let words = PKDrawing(strokes: [writing(.pen, 4.4, CGPoint(x: 24, y: 60), .black), writing(.marker, 22, CGPoint(x: 24, y: 60), Ink.color("FFD60A")), writing(.pen, 4.4, CGPoint(x: 224, y: 60), .black)])
            compare("highlighted", words, dark: dark, 0.7...1.4, 0.7)
            let part = CGRect(x: 0, y: 0, width: 420, height: 130)
            let both: [(String, UIImage)] = [("PencilKit", Export.ink(words, part, 2, dark: dark)), ("here", Nib.draw(Ink.fit(words, dark: dark), part, 2, dark: dark))]
            for (name, image) in both {
                let seen = look(image)
                // The darkest places, or on dark paper the brightest.
                var least = Int.max, most = -1
                for y in 0..<seen.high / 2 { for x in 0..<seen.wide / 2 {
                    let at: Int = (y * seen.wide + x) * 4
                    guard seen.bytes[at + 3] > 200 else { continue }
                    let red = Int(seen.bytes[at]), green = Int(seen.bytes[at + 1]), blue = Int(seen.bytes[at + 2])
                    let bright: Int = red + green + blue
                    (least, most) = (min(least, bright), max(most, bright))
                } }
                let how = dark ? ", dark" : ""
                say("  highlighted\(how), \(name): from \(least == Int.max ? -1 : least) to \(most)")
            }
        }
        // A dot, and lines that aren't any.
        let point = PKStrokePoint(location: CGPoint(x: 60, y: 60), timeOffset: 0, size: CGSize(width: 8, height: 8), opacity: 1, force: 1, azimuth: 0, altitude: 1)
        let dot = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: [point], creationDate: .now))])
        compare("a dot", dot, 0.6...1.6, 0.6)
        let nothing = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: [PKStrokePoint](), creationDate: .now))])
        check(Nib.draw(nothing, CGRect(x: 0, y: 0, width: 50, height: 50), 2, dark: false).size == CGSize(width: 50, height: 50), "a line without points")
        check(Nib.draw(dot, .null, 2, dark: false).size == .zero && Nib.draw(dot, .zero, 2, dark: false).size == .zero, "a picture of nowhere")

        // A full page.
        var many: [PKStroke] = []
        for index in 0..<2500 {
            let x = 30 + Double(index % 50) * 15, y = 30 + Double(index / 50) * 20
            var points: [PKStrokePoint] = []
            for step in 0..<14 {
                let turn = Double(step) / 2.2
                let at = CGPoint(x: x + 5 * cos(turn + Double(index)), y: y + 6 * sin(turn))
                points.append(PKStrokePoint(location: at, timeOffset: Double(step) / 60, size: CGSize(width: 3.2, height: 3.2), opacity: 1, force: 0.6, azimuth: 0, altitude: 1))
            }
            many.append(PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now)))
        }
        let page = PKDrawing(strokes: many)
        let whole = CGRect(x: 0, y: 0, width: 840, height: 1188), (once, twice, last) = await Studio.make {
            let begun = CACurrentMediaTime()
            _ = Export.ink(page, whole, 1.6)
            let half = CACurrentMediaTime()
            _ = Nib.draw(page, whole, 1.6, dark: false)
            return (half - begun, CACurrentMediaTime() - half, 0)
        }
        _ = last
        say("a full page: PencilKit \(Int(once * 1000)) ms, from here \(Int(twice * 1000)) ms")
        check(twice < 2.5, "a full page takes \(Int(twice * 1000)) ms")

        // MARK: When they are drawn from here
        Nib.listen()
        let center = NotificationCenter.default, app = UIApplication.shared, one = make(1, down: false)
        func works() -> Bool { Nib.sure { UIImage() } != nil }
        func inked() -> Double {
            guard let notebook = store[one] else { return 0 }
            let seen = look(Export.picture(notebook, notebook.pages[0], scale: 1))
            return seen.wide == 0 ? 0 : seen.sum(0..<seen.wide, 0..<seen.high)
        }
        let usual = inked()
        check(works(), "on the screen PencilKit draws")
        center.post(name: UIApplication.didEnterBackgroundNotification, object: app)
        check(!works(), "after it was left PencilKit still draws")
        let away = inked()
        check(usual > 0 && abs(away / usual - 1) < 0.25, "after it was left a page has \(two(away)) ink, and \(two(usual)) before")
        center.post(name: UIApplication.willEnterForegroundNotification, object: app)
        check(!works(), "PencilKit draws before it may")
        await wait(1.3)
        check(works(), "back on the screen PencilKit doesn't draw")
        check(Nib.sure {
            center.post(name: UIApplication.didEnterBackgroundNotification, object: app)
            return UIImage()
        } == nil, "a picture counts although the app was left meanwhile")
        center.post(name: UIApplication.willEnterForegroundNotification, object: app)
        center.post(name: UIApplication.didEnterBackgroundNotification, object: app)
        await wait(1.3)
        check(!works(), "it came back for a moment only, and PencilKit draws")
        center.post(name: UIApplication.didBecomeActiveNotification, object: app)
        check(works(), "in use again, and PencilKit doesn't draw")

        // PencilKit's on the left, and from here on the right.
        high = true
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("PencilKit, and from here", UIGraphicsImageRenderer(size: CGSize(width: 860, height: Double(pictures.count) * 150), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 860, height: Double(pictures.count) * 150))
            for (index, (name, theirs, ours)) in pictures.enumerated() {
                let y = Double(index) * 150
                if name.hasSuffix("dark") {
                    Tint.dark.ground.setFill()
                    context.fill(CGRect(x: 0, y: y + 18, width: 860, height: 130))
                }
                (name as NSString).draw(at: CGPoint(x: 4, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.systemRed])
                theirs.draw(in: CGRect(x: 0, y: y + 18, width: 420, height: 130))
                ours.draw(in: CGRect(x: 440, y: y + 18, width: 420, height: 130))
            }
        }))
        say("inks: \(wrong) things wrong")
    }
}
