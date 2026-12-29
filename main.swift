import AppKit
import PDFKit
import PencilKit

// Does a finger find the printed word that is under it? And how thick is a highlighter that the app lays itself?

func say(_ text: String) { print("Z W " + text) }

func pdf(_ media: CGRect, crop: CGRect?, turned: Int, _ texts: [(String, CGRect, Bool)]) -> URL {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".pdf")
    var box = media
    let context = CGContext(file as CFURL, mediaBox: &box, nil)!
    context.beginPDFPage(nil)
    for (text, place, right) in texts {
        let style = NSMutableParagraphStyle()
        style.alignment = right ? .right : .left
        style.baseWritingDirection = right ? .rightToLeft : .leftToRight
        let string = NSAttributedString(string: text, attributes: [.font: NSFont(name: right ? "Arial Hebrew" : "Helvetica", size: 13) ?? NSFont.systemFont(ofSize: 13), .paragraphStyle: style])
        let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(string), CFRange(), CGPath(rect: place, transform: nil), nil)
        CTFrameDraw(frame, context)
    }
    context.endPDFPage()
    context.closePDF()
    guard crop != nil || turned != 0 else { return file }
    let document = PDFDocument(url: file)!, page = document.page(at: 0)!
    if let crop { page.setBounds(crop, for: .cropBox) }
    page.rotation = turned
    let other = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".pdf")
    document.write(to: other)
    return other
}

let english = "Pascal's law says that a pressure applied to an enclosed fluid is passed on undiminished to every point of the fluid. The pressure p at a depth h is p = ρgh, so 10 m of water add about 1 bar."
let hebrew = "חוק פסקל קובע כי לחץ המופעל על נוזל כלוא עובר במלואו לכל נקודה בנוזל. הלחץ בעומק h הוא 1 bar לכל 10 מטרים של מים, ולכן הכוח גדל עם השטח."
let media = CGRect(x: 0, y: 0, width: 595, height: 842)
let texts = [(english, CGRect(x: 60, y: 560, width: 220, height: 200), false), (english, CGRect(x: 320, y: 560, width: 220, height: 200), false), (hebrew, CGRect(x: 120, y: 330, width: 380, height: 160), true)]
let size = CGSize(width: 1000, height: 1414)

struct Shot {
    let bytes: [UInt8]
    let wide: Int, high: Int
    func dark(_ box: CGRect) -> Int {
        var sum = 0
        for y in max(0, Int(box.minY.rounded(.down)))..<min(high, Int(box.maxY.rounded(.up))) { for x in max(0, Int(box.minX.rounded(.down)))..<min(wide, Int(box.maxX.rounded(.up))) where bytes[(y * wide + x) * 4] < 128 { sum += 1 } }
        return sum
    }
}

func drawn(_ size: CGSize, _ draw: (CGContext) -> Void) -> (Shot, CGImage) {
    let wide = Int(size.width), high = Int(size.height)
    var bytes = [UInt8](repeating: 255, count: wide * high * 4)
    let image = bytes.withUnsafeMutableBytes { raw -> CGImage in
        let context = CGContext(data: raw.baseAddress, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // With the origin at the top left, as on the iPad.
        context.translateBy(x: 0, y: CGFloat(high))
        context.scaleBy(x: 1, y: -1)
        draw(context)
        return context.makeImage()!
    }
    return (Shot(bytes: bytes, wide: wide, high: high), image)
}

var pictures: [CGImage] = []
for (name, crop, turned) in [("plain", nil, 0), ("cropped", CGRect(x: 40, y: 200, width: 520, height: 600), 0), ("turned", nil, 90), ("both", CGRect(x: 40, y: 200, width: 520, height: 600), 270)] as [(String, CGRect?, Int)] {
    let file = pdf(media, crop: crop, turned: turned, texts)
    let paper = CGPDFDocument(file as CFURL)!.page(at: 1)!
    let shown = turned % 180 == 0 ? (crop ?? media).size : CGSize(width: (crop ?? media).height, height: (crop ?? media).width)
    let size = CGSize(width: 1000, height: (1000 * shown.height / shown.width).rounded())
    let began = Date()
    guard let words = Words(file, 0, filling: size) else { say("\(name): no text"); continue }
    let opened = Date().timeIntervalSince(began) * 1000
    let (shot, _) = drawn(size) { Papers.draw(paper, filling: size, in: $0) }
    let text = PDFDocument(url: file)!.page(at: 0)!.string! as NSString
    var ranges: [NSRange] = []
    text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byWords) { _, range, _, _ in ranges.append(range) }
    var right = 0, inked = 0, slow = 0.0, wrong: [String] = []
    for range in ranges {
        guard let box = words.boxes(range).first else { continue }
        if shot.dark(box) > 4 { inked += 1 }
        let start = Date(), hit = words.word(at: CGPoint(x: box.midX, y: box.midY), within: 10)
        slow = max(slow, Date().timeIntervalSince(start) * 1000)
        if hit == range { right += 1 } else { wrong.append(text.substring(with: range) + ">" + (hit.map { text.substring(with: $0) } ?? "-")) }
    }
    let all = words.boxes(NSRange(location: 0, length: text.length)), inside = all.reduce(0) { $0 + shot.dark($1.insetBy(dx: -1, dy: -1)) }, whole = shot.dark(CGRect(origin: .zero, size: size))
    say("\(name): \(right) of \(ranges.count) words found, \(inked) with ink, ink in the lines \(inside) of \(whole), \(all.count) lines, opened in \(String(format: "%.1f", opened)) ms, slowest \(String(format: "%.2f", slow)) ms \(wrong.prefix(8))")
    say("\(name): white margin \(words.word(at: CGPoint(x: 5, y: size.height - 5), within: 12) == nil ? "gives nothing" : "gives a word")")
    let a = words.word(near: CGPoint(x: 260, y: 200)) ?? NSRange(), b = words.word(near: CGPoint(x: 500, y: 760)) ?? NSRange(), some = NSUnionRange(a, b)
    let (_, picture) = drawn(size) { context in
        Papers.draw(paper, filling: size, in: context)
        context.setFillColor(CGColor(red: 0, green: 0.48, blue: 1, alpha: 0.25))
        for box in words.boxes(some) { context.fill(box) }
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        if let ends = words.ends(some) { for end in [ends.0, ends.1] { context.fill(end.insetBy(dx: -2, dy: 0)) } }
    }
    pictures.append(picture)
    let start = Date()
    for step in 0..<200 { _ = words.letter(near: CGPoint(x: Double(step * 5), y: Double(step) * size.height / 200)) }
    say("\(name): a letter in \(String(format: "%.2f", Date().timeIntervalSince(start) * 5)) ms, selected: \(words.string(some).prefix(70).replacingOccurrences(of: "\n", with: "|"))")
}
let sheet = drawn(CGSize(width: 1200, height: 900)) { context in
    for (index, picture) in pictures.enumerated() {
        let high = 420.0, wide = high * Double(picture.width) / Double(picture.height)
        context.saveGState()
        context.translateBy(x: Double(index % 2) * 600, y: Double(index / 2) * 450 + high)
        context.scaleBy(x: 1, y: -1)
        context.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
        context.restoreGState()
    }
}.1
let data = NSBitmapImageRep(cgImage: sheet).representation(using: .png, properties: [:])!.base64EncodedString()
for start in stride(from: 0, to: data.count, by: 4000) { print("P:" + data.dropFirst(start).prefix(4000)) }

// The highlighter: a straight line of points of one size.
@MainActor func marker() {
    for (w, h) in [(10, 10), (20, 20), (30, 30), (40, 40), (10, 30), (30, 10)] as [(Double, Double)] {
        for upright in [false, true] {
            let points = (0...20).map { step in PKStrokePoint(location: upright ? CGPoint(x: 100, y: 40 + 6 * Double(step)) : CGPoint(x: 40 + 6 * Double(step), y: 100), timeOffset: Double(step) / 100, size: CGSize(width: w, height: h), opacity: 1, force: 1, azimuth: 0, altitude: 1) }
            let stroke = PKStroke(ink: PKInk(.marker, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
            guard let image = PKDrawing(strokes: [stroke]).image(from: CGRect(x: 0, y: 0, width: 200, height: 200), scale: 2).cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            var bytes = [UInt8](repeating: 0, count: 400 * 400 * 4)
            bytes.withUnsafeMutableBytes { raw in
                CGContext(data: raw.baseAddress, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 1600, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(image, in: CGRect(x: 0, y: 0, width: 400, height: 400))
            }
            func alpha(_ x: Int, _ y: Int) -> Int { Int(bytes[(y * 400 + x) * 4 + 3]) }
            let across = (0..<400).map { upright ? alpha($0, 200) : alpha(200, $0) }, along = (0..<400).map { upright ? alpha(200, $0) : alpha($0, 200) }, top = across.max() ?? 0
            func span(_ row: [Int]) -> String { (row.firstIndex { $0 * 2 > top }).map { "\(Double($0) / 2)…\(Double(row.lastIndex { $0 * 2 > top }!) / 2 + 0.5)" } ?? "none" }
            say("marker \(w)×\(h) \(upright ? "down" : "across"): thick from \(span(across)), long from \(span(along)), as strong as \(top), box \(stroke.renderBounds)")
        }
    }
    // What the highlighter of the canvas would write by itself.
    let tool = PKInkingTool(.marker, color: .yellow, width: 20)
    say("the tool: width \(tool.width), usual \(PKInkingTool.InkType.marker.defaultWidth), from \(PKInkingTool.InkType.marker.validWidthRange)")
}
MainActor.assumeIsolated { marker() }
