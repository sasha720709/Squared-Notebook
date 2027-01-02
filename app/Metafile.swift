import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// The two old picture formats of Windows, WMF and EMF, which iOS can't show. Formulas from
/// the old equation editor and many drawings in slides are in them: a list of drawing steps,
/// done here one after the other.
final class Metafile {
    private enum Thing {
        case pen(Hue?, Double, [CGFloat]), brush(Hue?), font(Font), other
    }
    private struct Font { var high = 12.0, turn = 0.0, bold = false, italic = false, under = false, name = "Arial", set = 0 }

    private struct State {
        var windowX = 0.0, windowY = 0.0, windowW = 1.0, windowH = 1.0, viewX = 0.0, viewY = 0.0, viewW = 1.0, viewH = 1.0
        var world = CGAffineTransform.identity
        var pen: (Hue?, Double, [CGFloat]) = (.black, 0, []), brush: Hue? = .white, font = Font(), text = Hue.black, behind = Hue.white, filled = true
        var align = 0, winding = false, at = CGPoint.zero, clip: CGPath?
    }

    private let data: Data, context: CGContext, place: CGRect
    private var state = State(), saved: [State] = [], things: [Int: Thing] = [:]
    private var path: CGMutablePath?, done: CGPath?
    /// The part of the device that is the picture.
    private var frame = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func draw(_ data: Data, in place: CGRect, _ context: CGContext) {
        let one = Metafile(Data(data), place, context)
        context.saveGState()
        context.setLineDash(phase: 0, lengths: [])
        if one.u32(0) == 1, one.u32(40) == 0x464D_4520 { one.playNew() } else if one.u32(0) == 0x9AC6_CDD7 || (one.u16(0) == 1 && one.u16(2) == 9) { one.playOld() }
        context.restoreGState()
    }

    private init(_ data: Data, _ place: CGRect, _ context: CGContext) { (self.data, self.place, self.context) = (data, place, context) }

    // MARK: Numbers

    private func u16(_ at: Int) -> Int { at >= 0 && at + 2 <= data.count ? Int(data[at]) | Int(data[at + 1]) << 8 : 0 }
    private func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
    private func i16(_ at: Int) -> Double { Double(Int16(truncatingIfNeeded: u16(at))) }
    private func i32(_ at: Int) -> Double { Double(Int32(truncatingIfNeeded: u32(at))) }
    private func f32(_ at: Int) -> Double { let v = Double(Float(bitPattern: UInt32(truncatingIfNeeded: u32(at)))); return v.isFinite ? v : 0 }
    private func hue(_ at: Int) -> Hue { Hue(red: Double(u16(at) & 255) / 255, green: Double(u16(at) >> 8) / 255, blue: Double(u16(at + 2) & 255) / 255) }

    // MARK: From the picture to the slide

    private func spot(_ x: Double, _ y: Double) -> CGPoint {
        let p = CGPoint(x: x, y: y).applying(state.world)
        let dx = (p.x - state.windowX) * state.viewW / state.windowW + state.viewX, dy = (p.y - state.windowY) * state.viewH / state.windowH + state.viewY
        return CGPoint(x: place.minX + (dx - frame.minX) / frame.width * place.width, y: place.minY + (dy - frame.minY) / frame.height * place.height)
    }

    /// How long something of the length 1 is on the slide.
    private var unit: (x: Double, y: Double) {
        let o = spot(0, 0), a = spot(1, 0), b = spot(0, 1)
        return (hypot(a.x - o.x, a.y - o.y), hypot(b.x - o.x, b.y - o.y))
    }

    // MARK: Drawing

    private func clipped(_ work: () -> Void) {
        context.saveGState()
        if let clip = state.clip {
            context.addPath(clip)
            context.clip()
        }
        work()
        context.restoreGState()
    }

    private func show(_ line: CGPath, fill: Bool, stroke: Bool) {
        if let path {
            path.addPath(line)
            return
        }
        guard !line.isEmpty else { return }
        clipped {
            if fill, let brush = state.brush {
                context.setFillColor(brush.cg)
                context.addPath(line)
                context.fillPath(using: state.winding ? .winding : .evenOdd)
            }
            if stroke, let pen = state.pen.0 {
                context.setStrokeColor(pen.cg)
                context.setLineWidth(max(state.pen.1 * (unit.x + unit.y) / 2, 0.35))
                context.setLineCap(.round)
                context.setLineJoin(.round)
                if !state.pen.2.isEmpty { context.setLineDash(phase: 0, lengths: state.pen.2) }
                context.addPath(line)
                context.strokePath()
            }
        }
    }

    private func line(_ points: [CGPoint], closed: Bool) -> CGPath {
        let path = CGMutablePath()
        if points.count > 1 { path.addLines(between: points) }
        if closed { path.closeSubpath() }
        return path
    }

    private func curve(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        for index in stride(from: 1, to: points.count - 2, by: 3) { path.addCurve(to: points[index + 2], control1: points[index], control2: points[index + 1]) }
        return path
    }

    private func rect(_ l: Double, _ t: Double, _ r: Double, _ b: Double) -> CGRect {
        let a = spot(l, t), c = spot(r, b)
        return CGRect(x: min(a.x, c.x), y: min(a.y, c.y), width: abs(c.x - a.x), height: abs(c.y - a.y))
    }

    private func arc(_ box: CGRect, _ from: CGPoint, _ to: CGPoint, closed: Int) {
        guard box.width > 0, box.height > 0 else { return }
        func angle(_ p: CGPoint) -> Double { atan2((p.y - box.midY) / box.height, (p.x - box.midX) / box.width) }
        let start = angle(from)
        var sweep = angle(to) - start
        // Against the clock, as it is seen.
        if sweep >= 0 { sweep -= 2 * .pi }
        let path = CGMutablePath(), k = CGAffineTransform(translationX: box.midX, y: box.midY).scaledBy(x: box.width / 2, y: box.height / 2)
        path.addRelativeArc(center: .zero, radius: 1, startAngle: start, delta: sweep, transform: k)
        if closed == 2 { path.addLine(to: CGPoint(x: box.midX, y: box.midY)) }
        if closed > 0 { path.closeSubpath() }
        show(path, fill: closed > 0, stroke: true)
    }

    private func write(_ text: String, _ x: Double, _ y: Double, _ steps: [Double]) {
        guard !text.isEmpty else { return }
        let font = state.font, at = state.align & 1 != 0 ? spot(state.at.x, state.at.y) : spot(x, y), unit = unit
        let size = max((font.high < 0 ? -font.high : font.high * 0.87) * unit.y, 0.5), symbol = font.set == 2 || font.name == "Symbol"
        let own = Self.extra(font.name), letters = text.unicodeScalars.map { letter -> String in
            if let new = own?[letter.value & 0xFF] { return new }
            return Letters.plain(String(letter), in: symbol ? (font.name.hasPrefix("Wingdings") ? font.name : "Symbol") : font.name)
        }
        let face = Letters.font(symbol ? "Times New Roman" : own != nil ? "STIX Two Math" : font.name, size, bold: font.bold, italic: font.italic)
        let lines = letters.map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): face, NSAttributedString.Key(kCTForegroundColorAttributeName as String): state.text.cg])) }
        // Hebrew only comes out right as a whole.
        let whole = text.unicodeScalars.contains(where: Letters.backwards) || steps.count < lines.count
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: letters.joined(), attributes: [NSAttributedString.Key(kCTFontAttributeName as String): face, NSAttributedString.Key(kCTForegroundColorAttributeName as String): state.text.cg]))
        let wide = whole ? CTLineGetTypographicBounds(line, nil, nil, nil) : steps.prefix(lines.count).reduce(0, +) * unit.x
        let left = state.align & 6 == 6 ? -wide / 2 : state.align & 2 != 0 ? -wide : 0
        let down = state.align & 24 == 24 ? 0 : state.align & 8 != 0 ? -CTFontGetDescent(face) : CTFontGetAscent(face)
        clipped {
            context.translateBy(x: at.x, y: at.y)
            context.rotate(by: -font.turn / 10 * .pi / 180)
            if whole { Box.line(line, context, CGPoint(x: left, y: down)) } else {
                var x = left
                for (index, letter) in lines.enumerated() {
                    Box.line(letter, context, CGPoint(x: x, y: down))
                    x += steps[index] * unit.x
                }
            }
            if font.under {
                context.setFillColor(state.text.cg)
                context.fill(CGRect(x: left, y: down + size * 0.1, width: wide, height: max(size * 0.05, 0.4)))
            }
        }
        if state.align & 1 != 0 { state.at.x += wide / max(unit.x, 1e-9) }
    }

    /// The signs of the old equation editor.
    private static func extra(_ name: String) -> [UInt32: String]? {
        guard name.hasPrefix("MT Extra") else { return nil }
        return [0x4B: "…", 0x4C: "⋯", 0x4D: "⋮", 0x4E: "⋰", 0x4F: "⋱", 0x68: "ℏ", 0x6C: "ℓ", 0x72: "→", 0x73: "←", 0x74: "↔", 0x6D: "∓", 0x6F: "∘", 0x3A: "∶", 0x25: "˜", 0x24: "ˆ", 0x43: "∐", 0x49: "∩", 0x55: "∪"]
    }

    private static func text(_ bytes: Data, _ set: Int) -> String {
        let code: CFStringEncodings = switch set { case 177: .windowsHebrew; case 204: .windowsCyrillic; case 161: .windowsGreek; case 178: .windowsArabic; case 238: .windowsLatin2; default: .macVT100 }
        // The signs of Symbol keep their numbers.
        if set == 2 || code == .macVT100 { return set == 2 ? String(String.UnicodeScalarView(bytes.map { Unicode.Scalar($0) })) : String(data: bytes, encoding: .windowsCP1252) ?? String(decoding: bytes, as: UTF8.self) }
        return String(data: bytes, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(code.rawValue)))) ?? ""
    }

    /// A bitmap without its file around it.
    private func bitmap(_ head: Int, _ headSize: Int, _ bits: Int, _ bitsSize: Int, _ to: CGRect, from: CGRect?, way: Int = 0xCC_0020) {
        guard headSize >= 12, bitsSize > 0, head > 0, bits >= head, head + headSize <= data.count, bits + bitsSize <= data.count else { return }
        var file = Data([0x42, 0x4D])
        func add(_ value: Int) { for shift in [0, 8, 16, 24] { file.append(UInt8(value >> shift & 255)) } }
        add(14 + headSize + bitsSize)
        add(0)
        add(14 + headSize)
        file += data[head..<(head + headSize)] + data[bits..<(bits + bitsSize)]
        let packed = u32(head + 16) == 4 || u32(head + 16) == 5 ? Data(data[bits..<(bits + bitsSize)]) : file
        guard let source = CGImageSourceCreateWithData(packed as CFData, nil), var image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        if let from, from.width > 0, from.height > 0, from.size != CGSize(width: image.width, height: image.height), let part = image.cropping(to: from) { image = part }
        clipped {
            context.translateBy(x: to.minX, y: to.maxY)
            context.scaleBy(x: 1, y: -1)
            // Icons come as a black shape and then their colours on black.
            switch way {
            case 0x88_00C6: context.setBlendMode(.multiply)
            case 0xEE_0086, 0x66_0046: context.setBlendMode(.screen)
            default: break
            }
            context.draw(image, in: CGRect(origin: .zero, size: to.size))
        }
    }

    /// How long the head of a bitmap is, with its colours.
    private func head(_ at: Int) -> Int {
        let size = u32(at), depth = u16(at + (size == 12 ? 10 : 14)), used = size == 12 ? 0 : u32(at + 32)
        let colours = depth <= 8 ? (used > 0 && used <= 256 ? used : 1 << depth) : 0
        return size + colours * (size == 12 ? 3 : 4) + (size == 40 && u32(at + 16) == 3 ? 12 : 0)
    }

    private func pick(_ thing: Thing?) {
        switch thing {
        case .pen(let hue, let width, let dash): state.pen = (hue, width, dash)
        case .brush(let hue): state.brush = hue
        case .font(let font): state.font = font
        default: break
        }
    }

    private static func dash(_ style: Int) -> [CGFloat] { switch style & 15 { case 1: [6, 3]; case 2: [1.5, 1.5]; case 3: [6, 2, 1.5, 2]; case 4: [6, 2, 1.5, 2, 1.5, 2]; default: [] } }

    // MARK: WMF

    private func playOld() {
        var at = u32(0) == 0x9AC6_CDD7 ? 22 : 0
        let framed = at == 22 ? CGRect(x: i16(6), y: i16(8), width: i16(10) - i16(6), height: i16(12) - i16(8)) : nil
        if let framed, framed.width != 0, framed.height != 0 { (state.windowX, state.windowY, state.windowW, state.windowH) = (framed.minX, framed.minY, i16(10) - i16(6), i16(12) - i16(8)) }
        at += u16(at + 2) * 2
        func add(_ thing: Thing) { things[(0...).first { things[$0] == nil } ?? 0] = thing }
        while at + 6 <= data.count {
            let size = u32(at) * 2, kind = u16(at + 4), p = at + 6
            guard size >= 6, kind != 0 else { break }
            func n(_ index: Int) -> Double { i16(p + index * 2) }
            switch kind {
            case 0x020B: (state.windowY, state.windowX) = (n(0), n(1))
            case 0x020C: if n(0) != 0, n(1) != 0 { (state.windowH, state.windowW) = (n(0), n(1)) }
            case 0x0106: state.winding = n(0) == 2
            case 0x012E: state.align = u16(p)
            case 0x0209: state.text = hue(p)
            case 0x02FA: add(.pen(u16(p) & 15 == 5 ? nil : hue(p + 6), n(1), Self.dash(u16(p))))
            case 0x02FC: add(.brush(u16(p) == 1 ? nil : hue(p + 2)))
            case 0x02FB:
                let from = min(p + 18, data.count), name = data[from..<max(from, min(at + size, data.count))].prefix { $0 != 0 }
                add(.font(Font(high: n(0), turn: n(2), bold: u16(p + 8) >= 600, italic: u16(p + 10) & 255 != 0, under: u16(p + 10) >> 8 != 0, name: String(data: Data(name), encoding: .windowsCP1252) ?? "Arial", set: u16(p + 12) >> 8)))
            case 0x00F7, 0x06FF, 0x0142, 0x01F9, 0x02FD: add(.other)
            case 0x012D: pick(things[u16(p)])
            case 0x01F0: things[u16(p)] = nil
            case 0x001E: saved.append(state)
            case 0x0127: if let old = saved.popLast() { state = old }
            case 0x0214: state.at = CGPoint(x: n(1), y: n(0))
            case 0x0213:
                show(line([spot(state.at.x, state.at.y), spot(n(1), n(0))], closed: false), fill: false, stroke: true)
                state.at = CGPoint(x: n(1), y: n(0))
            case 0x0324, 0x0325:
                let count = min(u16(p), size / 4)
                show(line((0..<count).map { spot(n(1 + $0 * 2), n(2 + $0 * 2)) }, closed: kind == 0x0324), fill: kind == 0x0324, stroke: true)
            case 0x0538:
                // Only as many points as there are in the file, whatever it says: a damaged one may ask for billions.
                let room = max(min(at + size, data.count) - p, 0) / 2, count = min(u16(p), room), all = CGMutablePath()
                var next = 1 + count
                for part in 0..<count {
                    let points = min(u16(p + 2 + part * 2), max(room - next, 0) / 2)
                    all.addPath(line((0..<points).map { spot(n(next + $0 * 2), n(next + 1 + $0 * 2)) }, closed: true))
                    next += points * 2
                }
                show(all, fill: true, stroke: true)
            case 0x041B: show(CGPath(rect: rect(n(3), n(2), n(1), n(0)), transform: nil), fill: true, stroke: true)
            case 0x0418: show(CGPath(ellipseIn: rect(n(3), n(2), n(1), n(0)), transform: nil), fill: true, stroke: true)
            case 0x061C: show(CGPath(rect: rect(n(5), n(4), n(3), n(2)), transform: nil), fill: true, stroke: true)
            case 0x061D:
                let way = u32(p), old = state.brush
                guard [0xF0_0021, 0xFF_0062, 0x42].contains(way) else { break }
                if way != 0xF0_0021 { state.brush = way == 0x42 ? .black : .white }
                show(CGPath(rect: rect(n(5), n(4), n(5) + n(3), n(4) + n(2)), transform: nil), fill: true, stroke: false)
                state.brush = old
            case 0x0817, 0x081A, 0x0830: arc(rect(n(7), n(6), n(5), n(4)), spot(n(3), n(2)), spot(n(1), n(0)), closed: kind == 0x0817 ? 0 : kind == 0x081A ? 2 : 1)
            case 0x0521:
                let count = min(u16(p), size), room = (count + 1) / 2
                if p + 2 + count <= data.count { write(Self.text(Data(data[(p + 2)..<(p + 2 + count)]), state.font.set), n(2 + room), n(1 + room), []) }
            case 0x0A32:
                let count = u16(p + 4), start = p + 8 + (u16(p + 6) & 6 != 0 ? 8 : 0), end = start + count
                guard end <= min(at + size, data.count) else { break }
                let steps = end + count % 2
                write(Self.text(Data(data[start..<end]), state.font.set), n(1), n(0), steps + count * 2 <= at + size ? (0..<count).map { i16(steps + $0 * 2) } : [])
            case 0x0F43, 0x0B41:
                let skip = kind == 0x0F43 ? 3 : 2, bits = p + (skip + 8) * 2
                guard at + size > bits + 40 else { break }
                let long = head(bits)
                bitmap(bits, long, bits + long, at + size - bits - long, rect(n(skip + 7), n(skip + 6), n(skip + 7) + n(skip + 5), n(skip + 6) + n(skip + 4)), from: nil, way: u32(p))
            case 0x0940:
                let bits = p + 16
                guard at + size > bits + 40 else { break }
                let long = head(bits)
                bitmap(bits, long, bits + long, at + size - bits - long, rect(n(7), n(6), n(7) + n(5), n(6) + n(4)), from: nil, way: u32(p))
            default: break
            }
            at += size
        }
    }

    // MARK: EMF

    private func playNew() {
        let wide = i32(72) / max(i32(80), 1) / 100, high = i32(76) / max(i32(84), 1) / 100
        frame = CGRect(x: i32(24) * wide, y: i32(28) * high, width: (i32(32) - i32(24)) * wide, height: (i32(36) - i32(28)) * high)
        if frame.width <= 0 || frame.height <= 0 { frame = CGRect(x: i32(8), y: i32(12), width: max(i32(16) - i32(8), 1), height: max(i32(20) - i32(12), 1)) }
        var at = 0
        while at + 8 <= data.count {
            let kind = u32(at), size = u32(at + 4), p = at + 8
            guard size >= 8, at + size <= data.count, kind != 14 else { break }
            func n(_ index: Int) -> Double { i32(p + index * 4) }
            /// The points of a record: `short` ones take two bytes each.
            func points(_ start: Int, _ count: Int, _ short: Bool) -> [CGPoint] {
                let count = min(count, max((at + size - start) / (short ? 4 : 8), 0))
                return (0..<max(count, 0)).map { short ? CGPoint(x: i16(start + $0 * 4), y: i16(start + 2 + $0 * 4)) : CGPoint(x: i32(start + $0 * 8), y: i32(start + 4 + $0 * 8)) }
            }
            func spots(_ points: [CGPoint]) -> [CGPoint] { points.map { spot($0.x, $0.y) } }
            switch kind {
            case 9: if n(0) != 0, n(1) != 0 { (state.windowW, state.windowH) = (n(0), n(1)) }
            case 10: (state.windowX, state.windowY) = (n(0), n(1))
            case 11: if n(0) != 0, n(1) != 0 { (state.viewW, state.viewH) = (n(0), n(1)) }
            case 12: (state.viewX, state.viewY) = (n(0), n(1))
            case 19: state.winding = n(0) == 2
            case 22: state.align = u32(p)
            case 24: state.text = hue(p)
            case 27:
                state.at = CGPoint(x: n(0), y: n(1))
                path?.move(to: spot(n(0), n(1)))
            case 30: state.clip = CGPath(rect: state.clip.map { $0.boundingBox.intersection(rect(n(0), n(1), n(2), n(3))) }.flatMap { $0.isNull ? nil : $0 } ?? rect(n(0), n(1), n(2), n(3)), transform: nil)
            case 33: saved.append(state)
            case 34:
                for _ in 0..<min(max(Int(-n(0)), 1), max(saved.count, 1)) { if let old = saved.popLast() { state = old } }
            case 35, 36:
                let new = CGAffineTransform(a: f32(p), b: f32(p + 4), c: f32(p + 8), d: f32(p + 12), tx: f32(p + 16), ty: f32(p + 20)), way = u32(p + 24)
                if kind == 35 || way == 4 { state.world = new } else if way == 1 { state.world = .identity } else { state.world = way == 2 ? new.concatenating(state.world) : state.world.concatenating(new) }
            case 37:
                let id = u32(p)
                guard id & 0x8000_0000 != 0 else { pick(things[id]); break }
                switch id & 0xFF {
                case 0: state.brush = .white
                case 1: state.brush = Hue(red: 0.75, green: 0.75, blue: 0.75)
                case 2: state.brush = Hue(red: 0.5, green: 0.5, blue: 0.5)
                case 3: state.brush = Hue(red: 0.25, green: 0.25, blue: 0.25)
                case 4: state.brush = .black
                case 5: state.brush = nil
                case 6: state.pen = (.white, 0, [])
                case 7: state.pen = (.black, 0, [])
                case 8: state.pen = (nil, 0, [])
                default: break
                }
            case 38: things[u32(p)] = .pen(u32(p + 4) & 15 == 5 ? nil : hue(p + 16), n(2), Self.dash(u32(p + 4)))
            case 95: things[u32(p)] = .pen(u32(p + 20) & 15 == 5 ? nil : hue(p + 32), i32(p + 24), Self.dash(u32(p + 20)))
            case 39: things[u32(p)] = .brush(u32(p + 4) == 1 ? nil : hue(p + 8))
            case 40: things[u32(p)] = nil
            case 82:
                let name = String(utf16CodeUnits: (0..<32).map { unichar(u16(p + 32 + $0 * 2)) }.prefix { $0 != 0 }.map { $0 }, count: (0..<32).prefix { u16(p + 32 + $0 * 2) != 0 }.count)
                things[u32(p)] = .font(Font(high: n(1), turn: n(3), bold: n(5) >= 600, italic: u16(p + 24) & 255 != 0, under: u16(p + 24) >> 8 != 0, name: name, set: u16(p + 26) >> 8))
            case 42: show(CGPath(ellipseIn: rect(n(0), n(1), n(2), n(3)), transform: nil), fill: true, stroke: true)
            case 43, 44: show(CGPath(rect: rect(n(0), n(1), n(2), n(3)), transform: nil), fill: true, stroke: true)
            case 45, 46, 47: arc(rect(n(0), n(1), n(2), n(3)), spot(n(4), n(5)), spot(n(6), n(7)), closed: kind - 45)
            case 54:
                let to = spot(n(0), n(1))
                if let path { path.isEmpty ? path.move(to: to) : path.addLine(to: to) } else { show(line([spot(state.at.x, state.at.y), to], closed: false), fill: false, stroke: true) }
                state.at = CGPoint(x: n(0), y: n(1))
            case 2, 85: show(curve(spots(points(p + 20, u32(p + 16), kind == 85))), fill: false, stroke: true)
            case 3, 86: show(line(spots(points(p + 20, u32(p + 16), kind == 86)), closed: true), fill: true, stroke: true)
            case 4, 87: show(line(spots(points(p + 20, u32(p + 16), kind == 87)), closed: false), fill: false, stroke: true)
            case 5, 88, 6, 89:
                let all = points(p + 20, u32(p + 16), kind > 80), curved = kind == 5 || kind == 88, seen = spots(all)
                if let path {
                    if path.isEmpty { path.move(to: spot(state.at.x, state.at.y)) }
                    if curved { for index in stride(from: 0, to: seen.count - 2, by: 3) { path.addCurve(to: seen[index + 2], control1: seen[index], control2: seen[index + 1]) } } else { for to in seen { path.addLine(to: to) } }
                } else {
                    let from = [spot(state.at.x, state.at.y)] + seen
                    show(curved ? curve(from) : line(from, closed: false), fill: false, stroke: true)
                }
                if let last = all.last { state.at = last }
            case 7, 8, 90, 91:
                let count = min(u32(p + 16), size / 4), short = kind > 80, closed = kind == 8 || kind == 91, all = CGMutablePath()
                var start = p + 24 + count * 4
                for part in 0..<count {
                    let some = min(u32(p + 24 + part * 4), size)
                    all.addPath(line(spots(points(start, some, short)), closed: closed))
                    start += some * (short ? 4 : 8)
                }
                show(all, fill: closed, stroke: true)
            case 59: path = CGMutablePath()
            case 60: (done, path) = (path, nil)
            case 61: if let path, !path.isEmpty { path.closeSubpath() }
            case 62, 63, 64:
                if let done { show(done, fill: kind != 64, stroke: kind != 62) }
                done = nil
            case 67:
                state.clip = done ?? state.clip
                done = nil
            case 75:
                if u32(p) == 0 { state.clip = nil } else if u32(p) >= 32, u32(p + 4) == 5 {
                    let box = CGRect(x: i32(p + 24), y: i32(p + 28), width: i32(p + 32) - i32(p + 24), height: i32(p + 36) - i32(p + 28))
                    // It is in the unit of the device.
                    state.clip = CGPath(rect: CGRect(x: place.minX + (box.minX - frame.minX) / frame.width * place.width, y: place.minY + (box.minY - frame.minY) / frame.height * place.height,
                                                     width: box.width / frame.width * place.width, height: box.height / frame.height * place.height), transform: nil)
                }
            case 76, 77, 114:
                let to = rect(n(4), n(5), n(4) + n(6), n(5) + n(7))
                if u32(p + 76) > 0 {
                    bitmap(at + u32(p + 76), u32(p + 80), at + u32(p + 84), u32(p + 88), to, from: kind == 76 ? nil : CGRect(x: n(9), y: n(10), width: i32(p + 92), height: i32(p + 96)), way: kind == 114 ? 0xCC_0020 : u32(p + 32))
                } else if kind == 76, [0xF0_0021, 0xFF_0062, 0x42].contains(u32(p + 32)) {
                    let old = state.brush
                    if u32(p + 32) != 0xF0_0021 { state.brush = u32(p + 32) == 0x42 ? .black : .white }
                    show(CGPath(rect: to, transform: nil), fill: true, stroke: false)
                    state.brush = old
                }
            case 81:
                bitmap(at + u32(p + 40), u32(p + 44), at + u32(p + 48), u32(p + 52), rect(n(4), n(5), n(4) + i32(p + 64), n(5) + i32(p + 68)), from: nil, way: u32(p + 60))
            case 83, 84:
                let count = min(u32(p + 36), size), start = at + u32(p + 40), steps = at + u32(p + 64)
                guard count > 0, start + count * (kind == 84 ? 2 : 1) <= data.count else { break }
                let text = kind == 84 ? String(utf16CodeUnits: (0..<count).map { unichar(u16(start + $0 * 2)) }, count: count) : Self.text(Data(data[start..<(start + count)]), state.font.set)
                // Numbers of signs instead of letters can't be read here.
                if u32(p + 44) & 0x10 == 0 { write(text, n(7), n(8), u32(p + 64) > 0 && steps + count * 4 <= at + size ? (0..<count).map { i32(steps + $0 * 4) } : []) }
            default: break
            }
            at += size
        }
    }
}
