import AppKit
import PencilKit

// How PencilKit draws lines whose points are known, and how the same line looks when it is filled as a path.
func node(_ x: Double, _ y: Double, _ w: Double, _ h: Double? = nil, az: Double = 0, force: Double = 1, opacity: Double = 1) -> PKStrokePoint {
    PKStrokePoint(location: CGPoint(x: x, y: y), timeOffset: x / 300, size: CGSize(width: w, height: h ?? w), opacity: opacity, force: force, azimuth: az, altitude: 1)
}
func stroke(_ kind: PKInkingTool.InkType, _ nodes: [PKStrokePoint]) -> PKStroke {
    PKStroke(ink: PKInk(kind, color: .black), path: PKStrokePath(controlPoints: nodes, creationDate: Date()))
}
func bitmap(_ image: NSImage, _ wide: Int, _ high: Int) -> [UInt8] {
    var bytes = [UInt8](repeating: 255, count: wide * high * 4)
    let context = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: wide, height: high))
    var box = CGRect(x: 0, y: 0, width: wide, height: high)
    if let picture = image.cgImage(forProposedRect: &box, context: nil, hints: nil) { context.draw(picture, in: box) }
    return bytes
}
let scale = 8.0
// How dark a column or a row is, in points: the thickness of a line that crosses it.
func thick(_ kind: PKInkingTool.InkType, _ size: CGSize, az: Double, way: Double, force: Double = 1) -> Double {
    let half = 30.0, dx = cos(way) * half, dy = sin(way) * half
    let nodes = (0...20).map { i -> PKStrokePoint in let t = Double(i) / 10 - 1; return node(40 + dx * t, 40 + dy * t, size.width, size.height, az: az, force: force) }
    let image = PKDrawing(strokes: [stroke(kind, nodes)]).image(from: CGRect(x: 30, y: 30, width: 20, height: 20), scale: scale)
    let bytes = bitmap(image, 160, 160)
    var dark = 0.0
    for at in stride(from: 0, to: bytes.count, by: 4) { dark += 1 - Double(bytes[at]) / 255 }
    // The length of the line inside the square.
    let long = 20 / max(abs(cos(way)), abs(sin(way)))
    return dark / (scale * scale) / long
}
for kind in [PKInkingTool.InkType.pen, .monoline, .fountainPen] {
    let range = kind.validWidthRange
    print("K", kind.rawValue, "range", range, "default", kind.defaultWidth)
    for size in [0.5, 1, 1.5, 2.4, 4, 8] { print("T", kind.rawValue, "size", size, "thick", String(format: "%.3f", thick(kind, CGSize(width: size, height: size), az: 0, way: 0))) }
    print("T", kind.rawValue, "force .2", String(format: "%.3f", thick(kind, CGSize(width: 4, height: 4), az: 0, way: 0, force: 0.2)), "force 3", String(format: "%.3f", thick(kind, CGSize(width: 4, height: 4), az: 0, way: 0, force: 3)))
    for (w, h) in [(8.0, 8.0), (8, 4), (4, 8)] {
        for az in [0, 0.785, 1.571] {
            let all = [0, 0.785, 1.571, 2.356].map { String(format: "%.2f", thick(kind, CGSize(width: w, height: h), az: az, way: $0)) }
            print("N", kind.rawValue, "size", w, h, "azimuth", az, "thick at 0 45 90 135:", all.joined(separator: " "))
        }
    }
}

// The curve through its points.
let some = [node(0, 0, 1), node(10, 0, 2), node(20, 10, 4), node(30, 10, 2), node(40, 0, 6)]
let path = PKStrokePath(controlPoints: some, creationDate: Date())
for t in stride(from: 0.0, through: 4.0, by: 0.25) {
    let p = path.interpolatedPoint(at: t)
    print("B", t, String(format: "%.4f %.4f size %.4f", p.location.x, p.location.y, p.size.width))
}

// My own way to draw the same line.
struct Dot { var at: CGPoint; var r: Double }
func spline(_ nodes: [PKStrokePoint], _ t: Double) -> Dot {
    let i = min(Int(t), nodes.count - 2), u = t - Double(i)
    func n(_ k: Int) -> PKStrokePoint { nodes[min(max(k, 0), nodes.count - 1)] }
    let b = [(1 - u) * (1 - u) * (1 - u) / 6, (3 * u * u * u - 6 * u * u + 4) / 6, (-3 * u * u * u + 3 * u * u + 3 * u + 1) / 6, u * u * u / 6]
    var x = 0.0, y = 0.0, w = 0.0
    for k in 0..<4 { let p = n(i - 1 + k); x += b[k] * p.location.x; y += b[k] * p.location.y; w += b[k] * p.size.width }
    return Dot(at: CGPoint(x: x, y: y), r: w / 2)
}
func outline(_ nodes: [PKStrokePoint]) -> CGPath {
    let path = CGMutablePath(); var last: Dot?
    var t = 0.0
    while t <= Double(nodes.count - 1) + 1e-9 {
        let dot = spline(nodes, min(t, Double(nodes.count - 1)))
        path.addEllipse(in: CGRect(x: dot.at.x - dot.r, y: dot.at.y - dot.r, width: 2 * dot.r, height: 2 * dot.r))
        if let a = last {
            let dx = dot.at.x - a.at.x, dy = dot.at.y - a.at.y, d = hypot(dx, dy)
            if d > abs(dot.r - a.r), d > 1e-6 {
                // Where the two circles have a common tangent.
                let turn = acos((a.r - dot.r) / d), way = atan2(dy, dx)
                func on(_ c: Dot, _ angle: Double) -> CGPoint { CGPoint(x: c.at.x + c.r * cos(angle), y: c.at.y + c.r * sin(angle)) }
                path.addLines(between: [on(a, way - turn), on(dot, way - turn), on(dot, way + turn), on(a, way + turn)])
                path.closeSubpath()
            }
        }
        last = dot
        t += 0.25
    }
    return path
}
func mine(_ nodes: [PKStrokePoint], _ box: CGRect, _ scale: Double) -> [UInt8] {
    let wide = Int(box.width * scale), high = Int(box.height * scale)
    var bytes = [UInt8](repeating: 255, count: wide * high * 4)
    let context = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: wide, height: high))
    context.translateBy(x: 0, y: CGFloat(high)); context.scaleBy(x: scale, y: -scale); context.translateBy(x: -box.minX, y: -box.minY)
    context.setFillColor(CGColor(gray: 0, alpha: 1)); context.addPath(outline(nodes)); context.fillPath(using: .winding)
    return bytes
}
// Handwriting of a kind: loops that get wider and thinner.
let wave = (0...90).map { i -> PKStrokePoint in
    let a = Double(i) * 0.21
    return node(14 + a * 5.2 + 7 * sin(a * 2), 22 + 11 * cos(a * 2), 2.4 * (1 + 0.8 * sin(a * 1.3)))
}
let box = CGRect(x: 0, y: 0, width: 120, height: 44)
var pictures: [[UInt8]] = []
for (name, big) in [("2x", 2.0), ("8x", 8.0)] {
    let wide = Int(box.width * big), high = Int(box.height * big), mind = mine(wave, box, big)
    for kind in [PKInkingTool.InkType.pen, .monoline, .fountainPen] {
        let theirs = bitmap(PKDrawing(strokes: [stroke(kind, wave)]).image(from: box, scale: big), wide, high)
        var off = 0.0, dark = 0.0, most = 0, sum = 0.0
        for at in stride(from: 0, to: mind.count, by: 4) { let d = Int(mind[at]) - Int(theirs[at]); off += Double(abs(d)); sum += Double(d); most = max(most, abs(d)); dark += 255 - Double(mind[at]) }
        print("D", name, kind.rawValue, "different by", String(format: "%.2f%%", 100 * off / dark), "darker by", String(format: "%.2f%%", 100 * sum / dark), "most", most)
        if big == 8 { pictures.append(theirs) }
    }
    if big == 8 { pictures.insert(mind, at: 0) }
}
// Dots: one point, two and three at the same place.
for count in 1...3 {
    let drawing = PKDrawing(strokes: [stroke(.pen, Array(repeating: node(10, 10, 4), count: count))])
    let bytes = bitmap(drawing.image(from: CGRect(x: 0, y: 0, width: 20, height: 20), scale: 8), 160, 160)
    var dark = 0.0
    for at in stride(from: 0, to: bytes.count, by: 4) { dark += 1 - Double(bytes[at]) / 255 }
    print("O", count, "points at one place: area", String(format: "%.2f", dark / 64), "of", String(format: "%.2f", Double.pi * 4), drawing.bounds)
}
// All of them below each other.
let wide = 960, high = 352
let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high * pictures.count, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: wide * 4, bitsPerPixel: 32)!
for (row, picture) in pictures.enumerated() { picture.withUnsafeBufferPointer { memcpy(map.bitmapData! + row * wide * high * 4, $0.baseAddress!, wide * high * 4) } }
let data = map.representation(using: .png, properties: [:])!.base64EncodedString()
var rest = Substring(data)
while !rest.isEmpty { print("P:" + rest.prefix(4000)); rest = rest.dropFirst(4000) }
