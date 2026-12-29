import AppKit
import PencilKit

// Tries the pen of the app on letters, beside what PencilKit makes of the same strokes.
typealias Pixels = [UInt8]
func canvas(_ wide: Int, _ high: Int, _ draw: (CGContext) -> Void) -> Pixels {
    var bytes = Pixels(repeating: 255, count: wide * high * 4)
    let context = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: wide, height: high))
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    draw(context)
    return bytes
}
func theirs(_ strokes: [PKStroke], _ box: CGRect, _ scale: Double) -> Pixels {
    let wide = Int(box.width * scale), high = Int(box.height * scale)
    let image = PKDrawing(strokes: strokes).image(from: box, scale: scale)
    return canvas(wide, high) { context in
        var place = CGRect(x: 0, y: 0, width: wide, height: high)
        if let picture = image.cgImage(forProposedRect: &place, context: nil, hints: nil) { context.draw(picture, in: place) }
    }
}
func mine(_ paths: [CGPath], _ box: CGRect, _ scale: Double) -> Pixels {
    let high = Int(box.height * scale)
    return canvas(Int(box.width * scale), high) { context in
        context.translateBy(x: 0, y: CGFloat(high)); context.scaleBy(x: scale, y: -scale); context.translateBy(x: -box.minX, y: -box.minY)
        for path in paths { context.addPath(path); context.fillPath(using: .winding) }
    }
}
func compare(_ name: String, _ a: Pixels, _ b: Pixels) {
    var off = 0.0, sum = 0.0, dark = 0.0, most = 0, many = 0
    for at in stride(from: 0, to: a.count, by: 4) { let d = Int(a[at]) - Int(b[at]); off += Double(abs(d)); sum += Double(d); most = max(most, abs(d)); if abs(d) > 100 { many += 1 }; dark += 255 - Double(a[at]) }
    print("Z D", name, "different by", String(format: "%.2f%%", 100 * off / dark), "theirs darker by", String(format: "%.2f%%", 100 * sum / dark), "most", most, "pixels off by much", many)
}

@MainActor func run() {
// How wide a line gets for a size, at several scales.
for kind in [PKInkingTool.InkType.pen, .fountainPen] {
    for scale in [1.0, 2, 4] {
        let all = [0.5, 1, 1.6, 2, 2.1, 2.2, 2.4, 2.6, 3, 3.5, 4, 5, 7, 10, 14].map { size -> String in
            let nodes = (0...20).map { PKStrokePoint(location: CGPoint(x: 20 + Double($0) * 2, y: 40), timeOffset: 0, size: CGSize(width: size, height: size), opacity: 1, force: 1, azimuth: .pi / 2, altitude: 1) }
            let bytes = theirs([PKStroke(ink: PKInk(kind, color: .black), path: PKStrokePath(controlPoints: nodes, creationDate: .now))], CGRect(x: 30, y: 20, width: 20, height: 40), scale)
            var dark = 0.0
            for at in stride(from: 0, to: bytes.count, by: 4) { dark += 1 - Double(bytes[at]) / 255 }
            return String(format: "%.1f→%.2f", size, dark / scale / scale / 20)
        }
        print("Z W", kind.rawValue, "scale", scale, all.joined(separator: " "))
    }
}
for (count, apart) in [(1, 0.0), (2, 0.01), (2, 0.1), (3, 0.1), (2, 0.5), (3, 0.3)] {
    let nodes = (0..<count).map { PKStrokePoint(location: CGPoint(x: 10 + Double($0) * apart, y: 10), timeOffset: Double($0) * 0.01, size: Line.size(4), opacity: 1, force: 1, azimuth: 0, altitude: 1) }
    let bytes = theirs([PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: nodes, creationDate: .now))], CGRect(x: 0, y: 0, width: 20, height: 20), 8)
    var dark = 0.0
    for at in stride(from: 0, to: bytes.count, by: 4) { dark += 1 - Double(bytes[at]) / 255 }
    print("Z O", count, "points,", apart, "apart: area", String(format: "%.2f", dark / 64), "of 12.57")
}

let sheets = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(filePath: "strokes.json"))) as! [[[[Double]]]]
var pictures: [(Pixels, Int, Int)] = []
let box = CGRect(x: 0, y: -24, width: 340, height: 34), look = 4.0
for (name, sheet) in zip(["light", "usual", "hard"], sheets) {
    for much in name == "usual" ? [0.6, 0, 1] : [0.6] {
        let feel = Line.Feel(wide: 2.4, much: much, usual: 0.75)
        var lean = 0.8
        var lines: [Line] = [], pieces: [CGPath] = [], slowest = 0.0, all = 0.0, turns = 0, thin = 99.0, thick = 0.0
        for touches in sheet {
            var line = Line(feel, zoom: 1.2, lean: lean), known = 0, done = 0
            // Two at a time, as on a screen that is drawn 120 times a second. The force comes five moments later.
            for first in stride(from: 0, to: touches.count, by: 2) {
                let start = Date.now
                for index in first..<min(first + 2, touches.count) {
                    line.add(Line.Moment(at: CGPoint(x: touches[index][0], y: touches[index][1]), time: touches[index][2], force: 0.3, number: index, azimuth: 0.8, altitude: 1))
                }
                while known < first - 5 { line.learn(touches[known][3], for: known); known += 1 }
                let settled = line.settled
                if settled >= done + 32 { pieces.append(line.outline(done..<settled)); done = settled }
                _ = line.outline(done..<line.nodes.count + 1, beyond: [CGPoint(x: touches[min(first + 1, touches.count - 1)][0], y: touches[min(first + 1, touches.count - 1)][1])])
                let took = Date.now.timeIntervalSince(start) * 1000
                slowest = max(slowest, took); all += took; turns += 1
            }
            line.end(); lean = line.lean
            while known < touches.count { line.learn(touches[known][3], for: known); known += 1 }
            pieces.append(line.outline(done..<max(line.nodes.count - 1, 1)))
            lines.append(line)
            thin = min(thin, line.nodes.map(\.wide).min()!); thick = max(thick, line.nodes.map(\.wide).max()!)
        }
        let whole = lines.map { $0.outline(0..<max($0.nodes.count - 1, 1)) }, strokes = lines.map { $0.stroke(PKInk(.pen, color: .black)) }
        print("Z L", name, "much", much, "touches", sheet.map(\.count).reduce(0, +), "points", lines.map(\.nodes.count).reduce(0, +), String(format: "%.3f ms each, slowest %.3f, wide %.2f to %.2f", all / Double(turns), slowest, thin, thick), "hand", String(format: "%.2f", lines.compactMap(\.hand).reduce(0, +) / Double(max(lines.compactMap(\.hand).count, 1))))
        for scale in [2.0, look] {
            let a = mine(whole, box, scale), b = theirs(strokes, box, scale)
            compare("\(name) \(much) \(scale)x whole against PencilKit", a, b)
            compare("\(name) \(much) \(scale)x whole against its pieces", a, mine(pieces, box, scale))
            if scale == look {
                pictures.append((a, Int(box.width * scale), Int(box.height * scale)))
                if much == 0.6 { pictures.append((b, Int(box.width * scale), Int(box.height * scale))) }
            }
        }
    }
}
let wide = pictures[0].1, high = pictures[0].2
let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high * pictures.count, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: wide * 4, bitsPerPixel: 32)!
for (row, picture) in pictures.enumerated() { picture.0.withUnsafeBufferPointer { _ = memcpy(map.bitmapData! + row * wide * high * 4, $0.baseAddress!, wide * high * 4) } }
let data = map.representation(using: .png, properties: [:])!.base64EncodedString()
var rest = Substring(data)
while !rest.isEmpty { print("P:" + rest.prefix(4000)); rest = rest.dropFirst(4000) }

// What is held at its end becomes exact.
struct Drawn: Decodable { var name: String; var points: [[Double]] }
let drawn = try! JSONDecoder().decode([Drawn].self, from: Data(contentsOf: URL(filePath: "shapes.json")))
var counts: [String: [String: Int]] = [:], slow = 0.0, shown: [(Drawn, Figure)] = []
for one in drawn {
    let points = one.points.map { CGPoint(x: $0[0], y: $0[1]) }, begin = Date.now, form = Figure(points, zoom: 1)
    slow = max(slow, Date.now.timeIntervalSince(begin) * 1000)
    let kind = form.map { form in String(describing: Mirror(reflecting: form).children.first { $0.label == "kind" }!.value).prefix { $0 != "(" }.description } ?? "none"
    counts[one.name, default: [:]][kind, default: 0] += 1
    if let form, points.map(\.x).max()! - points.map(\.x).min()! > 60 { shown.append((one, form)) }
}
for (name, all) in counts.sorted(by: { $0.key < $1.key }) { print("Z F", name, all.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")) }
print("Z F slowest", String(format: "%.2f ms", slow))
do {
    let wide = 1500, high = 1000
    var bytes = Pixels(repeating: 255, count: wide * high * 4)
    let context = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(high)); context.scaleBy(x: 1, y: -1)
    let like = Line(Line.Feel(wide: 3, much: 0.6, usual: 0.7), zoom: 1, lean: 0)
    var picks: [(Drawn, Figure)] = []
    for name in ["straight", "round", "box", "triangle"] { picks += shown.filter { $0.0.name == name && $0.0.points.map { $0[0] }.max()! < 60 }.prefix(12) }
    for (index, (one, form)) in picks.enumerated() {
        context.saveGState()
        context.translateBy(x: Double(index % 12) * 124 + 62, y: Double(index / 12) * 240 + 110)
        let points = one.points.map { CGPoint(x: $0[0], y: $0[1]) }
        context.addLines(between: points); context.setStrokeColor(CGColor(gray: 0.6, alpha: 1)); context.setLineWidth(1); context.strokePath()
        let exact = form.line(like)
        context.addPath(exact.outline(0..<exact.nodes.count)); context.setFillColor(CGColor(gray: 0, alpha: 1)); context.fillPath(using: .winding)
        let last = points[points.count - 1], moved = form.moved(to: CGPoint(x: last.x + 14, y: last.y + 22)).line(like)
        context.addPath(moved.outline(0..<moved.nodes.count)); context.setFillColor(CGColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 0.6)); context.fillPath(using: .winding)
        context.restoreGState()
    }
    let map = NSBitmapImageRep(cgImage: context.makeImage()!)
    var rest = Substring(map.representation(using: .png, properties: [:])!.base64EncodedString())
    while !rest.isEmpty { print("Q:" + rest.prefix(4000)); rest = rest.dropFirst(4000) }
}

// The signs of the tools beside Apple's, as large as in the bar and four times as large.
do {
    typealias Way = (Double, Double) -> CGPoint
    /// Along the pen from its tip, and across it.
    func pen(_ context: CGContext, _ size: Double, _ ink: CGColor, _ dark: CGColor, half: Double, tip: Double, long: Double, line: Double, round: Double, kind: String) {
        let part = size / 108, r = 0.5.squareRoot(), from = CGPoint(x: 64 - long / 2 * r, y: 64 + long / 2 * r)
        let at: Way = { CGPoint(x: (from.x + $0 * r + $1 * r) * part, y: (from.y - $0 * r + $1 * r) * part) }
        context.setLineCap(.round); context.setLineJoin(.round); context.setLineWidth(line * part)
        let point = CGMutablePath(); point.addLines(between: [at(tip, -half), at(0, 0), at(tip, half)]); point.closeSubpath()
        let body = CGMutablePath()
        body.move(to: at(tip, -half))
        if kind == "open" { body.addLine(to: at(long, -half)); body.move(to: at(tip, half)); body.addLine(to: at(long, half)) } else {
            body.addArc(tangent1End: at(long, -half), tangent2End: at(long, half), radius: round * part)
            body.addArc(tangent1End: at(long, half), tangent2End: at(tip, half), radius: round * part)
            body.addLine(to: at(tip, half))
        }
        context.addPath(point); context.setFillColor(ink); context.fillPath()
        context.setStrokeColor(dark)
        if kind != "bare" { context.addPath(point); context.strokePath() } else {
            context.addPath(point); context.setStrokeColor(ink); context.strokePath(); context.setStrokeColor(dark)
            context.move(to: at(tip, -half)); context.addLine(to: at(tip, half)); context.strokePath()
        }
        context.addPath(body); context.strokePath()
    }
    func felt(_ context: CGContext, _ size: Double, _ ink: CGColor, _ dark: CGColor) {
        let part = size / 108
        func lines(_ all: [(Double, Double)]) { context.addLines(between: all.map { CGPoint(x: $0.0 * part, y: $0.1 * part) }) }
        let tip = [(21.0, 84.0), (1, 105), (31, 124), (47, 108.5)]
        lines(tip); context.setFillColor(ink); context.fillPath()
        context.setLineCap(.round); context.setLineJoin(.round); context.setLineWidth(8.4 * part); context.setStrokeColor(dark)
        lines([(72, 6), (34.5, 43.5), (21, 84), (47, 108.5), (87, 96.5), (124, 59)]); context.strokePath()
        lines([(34.5, 43.5), (87, 96.5)]); context.strokePath(); lines(tip); context.strokePath()
    }
    let wide = 1600, high = 640
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!, context = graphics.cgContext
    NSGraphicsContext.current = graphics
    context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: wide, height: high))
    let dark = CGColor(gray: 0.15, alpha: 1), blue = CGColor(red: 0.1, green: 0.25, blue: 0.8, alpha: 1), yellow = CGColor(red: 1, green: 0.85, blue: 0.2, alpha: 1), black = CGColor(gray: 0, alpha: 1)
    for (row, scale) in [(0, 6.0), (1, 2.0)] {
        var x = 20.0
        let base = row == 0 ? 340.0 : 160.0, cell = 24.0 * scale + (row == 0 ? 10 : 20)
        for name in ["eraser", "pencil", "lasso", "rectangle.dashed", "square.on.circle"] {
            let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: 17 * scale, weight: .medium))!
            if row == 0 { print("Z S", name, symbol.size.width / scale, symbol.size.height / scale, "inside", symbol.alignmentRect.width / scale, symbol.alignmentRect.height / scale) }
            symbol.draw(in: CGRect(x: x + (cell - symbol.size.width) / 2, y: base + (24 * scale - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height))
            x += cell
        }
        func own(_ draw: (CGContext) -> Void) {
            context.saveGState()
            // The same middle as the others, and downwards.
            let box = 128.0 / 108 * 17 * scale
            context.translateBy(x: x + (cell - box) / 2, y: base + 12 * scale + box / 2); context.scaleBy(x: 1, y: -1)
            draw(context); context.restoreGState(); x += cell
        }
        own { felt($0, 17 * scale, yellow, dark) }
        own { pen($0, 17 * scale, blue, dark, half: 18, tip: 34, long: 150, line: 8.4, round: 9, kind: "all") }
        own { pen($0, 17 * scale, black, dark, half: 18, tip: 34, long: 150, line: 8.4, round: 9, kind: "all") }
        own { pen($0, 17 * scale, blue, dark, half: 18, tip: 34, long: 150, line: 8.4, round: 9, kind: "bare") }
        own { pen($0, 17 * scale, blue, dark, half: 21, tip: 40, long: 146, line: 8.4, round: 10, kind: "all") }
        own { pen($0, 17 * scale, blue, dark, half: 21, tip: 40, long: 140, line: 8.4, round: 9, kind: "open") }
    }
    var rest = Substring(bitmap.representation(using: .png, properties: [:])!.base64EncodedString())
    while !rest.isEmpty { print("S:" + rest.prefix(4000)); rest = rest.dropFirst(4000) }
}
}
MainActor.assumeIsolated { run() }
