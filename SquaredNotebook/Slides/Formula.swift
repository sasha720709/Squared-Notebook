import CoreGraphics
import CoreText
import Foundation

/// Something with a size that stands on the line of the text.
final class Box {
    let width: Double, up: Double, down: Double
    /// How far above the baseline its lowest ink is, if all of it is above.
    var foot = 0.0
    /// Draws it with the left end of its baseline at a point; y goes down.
    let draw: (CGContext, CGPoint) -> Void

    init(_ width: Double, _ up: Double, _ down: Double, _ draw: @escaping (CGContext, CGPoint) -> Void) { (self.width, self.up, self.down, self.draw) = (width, up, down, draw) }

    static let nothing = Box(0, 0, 0) { _, _ in }
    var high: Double { up + down }

    func raised(_ by: Double) -> Box { Box(width, max(up + by, 0), max(down - by, 0)) { self.draw($0, CGPoint(x: $1.x, y: $1.y - by)) } }

    static func row(_ boxes: [Box]) -> Box {
        if boxes.count == 1 { return boxes[0] }
        return Box(boxes.reduce(0) { $0 + $1.width }, boxes.map(\.up).max() ?? 0, boxes.map(\.down).max() ?? 0) { context, at in
            var x = at.x
            for box in boxes {
                box.draw(context, CGPoint(x: x, y: at.y))
                x += box.width
            }
        }
    }

    static func line(_ line: CTLine, _ context: CGContext, _ at: CGPoint) {
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = at
        CTLineDraw(line, context)
    }
}

/// Formulas the way PowerPoint keeps them, set in a mathematical font.
struct Formula {
    let hue: Hue

    private static let known: Set<String> = [
        "oMath", "oMathPara", "r", "t", "f", "num", "den", "sSup", "sSub", "sSubSup", "sPre", "sup", "sub", "e", "rad", "deg", "nary", "d", "m", "mr", "eqArr", "func", "fName",
        "limLow", "limUpp", "lim", "acc", "bar", "box", "borderBox", "groupChr", "phant",
    ]

    /// Whether everything in it can be set.
    static func fits(_ node: Node) -> Bool {
        node.kids.allSatisfy { $0.name.hasSuffix("Pr") || $0.name == "br" || (known.contains($0.name) && ($0.name == "r" || fits($0))) }
    }

    /// The lines of what stands in the text.
    func lines(_ node: Node, size: Double) -> [Box] {
        let all = node.name == "oMath" ? [node] : node.deep("oMathPara")?.all("oMath") ?? node.all("oMath")
        return all.map { row($0, size, true) }
    }

    /// Whether it has a line of its own.
    static func alone(_ node: Node) -> Bool { node.name == "oMathPara" || node["oMathPara"] != nil }

    // MARK: Letters

    private static let face: String? = ["STIXTwoMath-Regular", "STIXTwoMath", "STIXGeneral-Regular"].first { Letters.exists($0) }

    private func font(_ size: Double, plain: Bool = false) -> CTFont { CTFontCreateWithName((plain ? "TimesNewRomanPSMT" : Self.face ?? "TimesNewRomanPSMT") as CFString, size, nil) }

    private func write(_ text: String, _ size: Double, plain: Bool = false) -> Box {
        guard !text.isEmpty else { return .nothing }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size, plain: plain), NSAttributedString.Key(kCTForegroundColorAttributeName as String): hue.cg,
        ]))
        let width = CTLineGetTypographicBounds(line, nil, nil, nil), ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let seen = !ink.isNull && ink.height.isFinite && ink.height > 0
        let box = Box(width, seen ? ink.maxY : 0, seen ? max(-ink.minY, 0) : 0) { Box.line(line, $0, $1) }
        box.foot = seen ? max(ink.minY, 0) : 0
        return box
    }

    /// Letters are slanted unless the file says otherwise.
    private static func slanted(_ text: String, bold: Bool, italic: Bool) -> String {
        guard bold || italic else { return text }
        var out = String.UnicodeScalarView()
        for letter in text.unicodeScalars {
            let v = letter.value, capital: UInt32 = bold ? (italic ? 0x1D468 : 0x1D400) : 0x1D434, greek: UInt32 = bold ? (italic ? 0x1D71C : 0x1D6A8) : 0x1D6E2
            let new: UInt32 = switch v {
            case 0x68 where !bold: 0x210E
            case 0x41...0x5A: capital + v - 0x41
            case 0x61...0x7A: capital + 26 + v - 0x61
            case 0x391...0x3A9 where italic || bold: bold ? greek + v - 0x391 : v
            case 0x3B1...0x3C9: greek + 26 + v - 0x3B1
            case 0x30...0x39 where bold: 0x1D7CE + v - 0x30
            default: v
            }
            out.append(Unicode.Scalar(new) ?? letter)
        }
        return String(out)
    }

    private static let relations = Set("=<>≤≥≠≈≡∈∉⊂⊆⊃⊇∼≅→←↔⇒⇐⇔↦∣∥≪≫∝⊢⊨≔≜")
    private static let signs = Set("+−±∓×÷∩∪∧∨⋅∘⊕⊗∖∗")

    private func run(_ node: Node, _ size: Double, first: Bool) -> Box {
        let about = node["rPr"], style = about?["sty"]?.value, plain = about?["nor"] != nil
        let own = node.kids.last { $0.name == "rPr" }
        let bold = style == "b" || style == "bi" || (style == nil && own?.flag("b") == true), italic = !plain && style != "p" && style != "b"
        var text = node.all("t").map(\.text).joined()
        if plain { return write(text, size, plain: true) }
        text = text.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "*", with: "∗")
        var parts: [Box] = [], word = ""
        func end() {
            if !word.isEmpty { parts.append(write(Self.slanted(word, bold: bold, italic: italic), size)) }
            word = ""
        }
        func gap(_ part: Double) -> Box { Box(size * part, 0, 0) { _, _ in } }
        /// A sign with nothing before it belongs to what follows, as in −x.
        var alone = first
        for letter in text {
            if alone, Self.signs.contains(letter) {
                word.append(letter)
                alone = false
                continue
            }
            if letter != " " { alone = Self.relations.contains(letter) || Self.signs.contains(letter) || "([{,".contains(letter) }
            let space = Self.relations.contains(letter) ? 0.26 : Self.signs.contains(letter) ? 0.2 : letter == "," || letter == ";" ? -0.16 : 0
            if space == 0 {
                word.append(letter)
                continue
            }
            end()
            if space > 0 { parts.append(gap(space)) }
            parts.append(write(String(letter), size))
            parts.append(gap(abs(space)))
        }
        end()
        return parts.isEmpty ? .nothing : Box.row(parts)
    }

    // MARK: Building

    private func row(_ node: Node?, _ size: Double, _ large: Bool) -> Box {
        var first = true
        let boxes = (node?.kids ?? []).compactMap { kid -> Box? in
            guard let box = build(kid, size, large, first: first) else { return nil }
            first = false
            return box
        }
        return boxes.isEmpty ? Box(0, size * 0.45, 0) { _, _ in } : Box.row(boxes)
    }

    private func build(_ node: Node, _ size: Double, _ large: Bool, first: Bool = false) -> Box? {
        let about = node.kids.first { $0.name.hasSuffix("Pr") && $0.name != "rPr" }
        /// A setting that is on when it is there, unless it says off.
        func on(_ name: String) -> Bool { about?[name].map { !["0", "off", "false"].contains($0.value ?? "1") } ?? false }
        let axis = size * 0.26, small = max(size * 0.7, 4), thin = max(size * 0.045, 0.4)
        switch node.name {
        case "r": return run(node, size, first: first)
        case "oMath", "e", "box", "fName", "num", "den", "lim", "phant":
            let inner = node.name == "box" || node.name == "phant" ? node["e"] : node
            let box = row(inner, size, large)
            if node.name == "phant", about?["show"]?.value == "0" || about?["show"]?.value == "off" { return Box(box.width, box.up, box.down) { _, _ in } }
            return box
        case "f":
            let kind = about?["type"]?.value
            if kind == "lin" || kind == "skw" { return .row([row(node["num"], size, false), write("/", size), row(node["den"], size, false)]) }
            let s = large ? size : max(size * 0.75, 4)
            let top = row(node["num"], s, false), low = row(node["den"], s, false), width = max(top.width, low.width) + size * 0.2, gap = s * 0.2
            let up = axis + gap + top.down, down = low.up + gap - axis
            return Box(width + size * 0.12, up + top.up, down + low.down) { context, at in
                let x = at.x + size * 0.06
                top.draw(context, CGPoint(x: x + (width - top.width) / 2, y: at.y - up))
                low.draw(context, CGPoint(x: x + (width - low.width) / 2, y: at.y + down))
                if kind != "noBar" { rule(context, x, at.y - axis, width, thin) }
            }
        case "sSup", "sSub", "sSubSup":
            return scripts(row(node["e"], size, large), node["sub"].map { row($0, small, false) }, node["sup"].map { row($0, small, false) }, size)
        case "sPre":
            return .row([scripts(Box(0, size * 0.5, 0) { _, _ in }, node["sub"].map { row($0, small, false) }, node["sup"].map { row($0, small, false) }, size), row(node["e"], size, large)])
        case "rad":
            let inner = row(node["e"], size, large), degree = on("degHide") || node["deg"]?.kids.isEmpty != false ? nil : row(node["deg"], size * 0.55, false)
            let gap = size * 0.12, up = max(inner.up, size * 0.55) + gap, down = max(inner.down, size * 0.08), hook = size * 0.5, lead = max((degree?.width ?? 0) - hook * 0.45, 0)
            return Box(lead + hook + inner.width + size * 0.1, up + thin, down) { context, at in
                let x = at.x + lead, high = up + down
                let sign = CGMutablePath()
                sign.move(to: CGPoint(x: x + hook * 0.05, y: at.y + down - high * 0.42))
                sign.addLine(to: CGPoint(x: x + hook * 0.25, y: at.y + down - high * 0.5))
                sign.addLine(to: CGPoint(x: x + hook * 0.52, y: at.y + down))
                sign.addLine(to: CGPoint(x: x + hook * 0.95, y: at.y - up))
                sign.addLine(to: CGPoint(x: x + hook + inner.width + size * 0.06, y: at.y - up))
                stroke(context, sign, thin * 1.2)
                inner.draw(context, CGPoint(x: x + hook, y: at.y))
                degree?.draw(context, CGPoint(x: at.x, y: at.y + down - high * 0.56))
            }
        case "nary":
            let sign = about?["chr"].map { $0.value ?? "" } ?? "∫", integral = "∫∬∭∮∯∰".contains(sign)
            let raw = write(sign, size * (large ? (integral ? 1.9 : 1.55) : 1.15)), glyph = raw.raised(axis - (raw.up - raw.down) / 2)
            let low = on("subHide") ? nil : node["sub"].map { row($0, small, false) }, top = on("supHide") ? nil : node["sup"].map { row($0, small, false) }
            let sides = (about?["limLoc"]?.value ?? (integral ? "subSup" : "undOvr")) == "subSup" || !large
            let head = sides ? scripts(glyph, low, top, size, tall: true) : stacked(glyph, low, top, size)
            return .row([head, Box(size * 0.12, 0, 0) { _, _ in }, row(node["e"], size, large)])
        case "limLow": return stacked(row(node["e"], size, large), row(node["lim"], small, false), nil, size)
        case "limUpp": return stacked(row(node["e"], size, large), nil, row(node["lim"], small, false), size)
        case "func": return .row([row(node["fName"], size, large), Box(size * 0.16, 0, 0) { _, _ in }, row(node["e"], size, large)])
        case "d":
            let open = about?["begChr"].map { $0.value ?? "" } ?? "(", close = about?["endChr"].map { $0.value ?? "" } ?? ")", between = about?["sepChr"].map { $0.value ?? "" } ?? "|"
            let inner = node.all("e").map { row($0, size, large) }
            let reach = max((inner.map(\.up).max() ?? 0) - axis, (inner.map(\.down).max() ?? 0) + axis, size * 0.42) + size * 0.05
            var all = [fence(open, reach, axis, size)]
            for (index, box) in inner.enumerated() {
                if index > 0 { all.append(fence(between, reach, axis, size)) }
                all.append(box)
            }
            return .row(all + [fence(close, reach, axis, size)])
        case "m": return grid(node.all("mr").map { $0.all("e").map { row($0, size, false) } }, size, gap: size * 0.8, places: (about?["mcs"]?.all("mc") ?? []).map { $0["mcPr"]?["mcJc"]?.value ?? "center" })
        case "eqArr": return grid(node.all("e").map { [row($0, size, large)] }, size, gap: 0, places: ["left"])
        case "acc":
            let inner = row(node["e"], size, large), sign = about?["chr"].map { $0.value ?? "" } ?? "\u{302}"
            if ["\u{305}", "¯", "\u{304}", "‾"].contains(sign) { return barred(inner, true, size, thin) }
            let spare = ["\u{302}": "ˆ", "\u{303}": "˜", "\u{307}": "˙", "\u{308}": "¨", "\u{30C}": "ˇ", "\u{306}": "˘", "\u{301}": "´", "\u{300}": "`", "\u{20D7}": "→", "\u{20D6}": "←"][sign] ?? sign
            let arrow = spare == "→" || spare == "←", mark = write(spare, arrow ? size * 0.6 : size), top = inner.up + size * 0.06
            return Box(max(inner.width, mark.width * 0.8), top + mark.up - mark.foot, inner.down) { context, at in
                inner.draw(context, at)
                mark.draw(context, CGPoint(x: at.x + (inner.width - mark.width) / 2 + size * 0.04, y: at.y - top + mark.foot - mark.down))
            }
        case "bar": return barred(row(node["e"], size, large), about?["pos"]?.value == "top", size, thin)
        case "groupChr":
            let inner = row(node["e"], size, large), sign = about?["chr"]?.value ?? "⏟", above = about?["pos"]?.value == "top", mark = write(sign, size)
            let gap = size * 0.08, wide = max(inner.width, 1) / max(mark.width, 1)
            return Box(inner.width, inner.up + (above ? gap + mark.high : 0), inner.down + (above ? 0 : gap + mark.high)) { context, at in
                inner.draw(context, at)
                context.saveGState()
                context.translateBy(x: at.x, y: above ? at.y - inner.up - gap - mark.down : at.y + inner.down + gap + mark.up)
                context.scaleBy(x: wide, y: 1)
                mark.draw(context, .zero)
                context.restoreGState()
            }
        case "borderBox":
            let inner = row(node["e"], size, large), gap = size * 0.18
            return Box(inner.width + 2 * gap, inner.up + gap, inner.down + gap) { context, at in
                inner.draw(context, CGPoint(x: at.x + gap, y: at.y))
                stroke(context, CGPath(rect: CGRect(x: at.x, y: at.y - inner.up - gap, width: inner.width + 2 * gap, height: inner.high + 2 * gap), transform: nil), thin)
            }
        case "sub", "sup", "deg": return row(node, size, false)
        default: return nil
        }
    }

    // MARK: The parts

    private func rule(_ context: CGContext, _ x: Double, _ y: Double, _ width: Double, _ thick: Double) {
        context.setFillColor(hue.cg)
        context.fill(CGRect(x: x, y: y - thick / 2, width: width, height: thick))
    }

    private func stroke(_ context: CGContext, _ path: CGPath, _ thick: Double) {
        context.saveGState()
        context.setStrokeColor(hue.cg)
        context.setLineWidth(thick)
        context.setLineJoin(.miter)
        context.addPath(path)
        context.strokePath()
        context.restoreGState()
    }

    private func scripts(_ base: Box, _ low: Box?, _ top: Box?, _ size: Double, tall: Bool = false) -> Box {
        var rise = max(base.up - size * (tall ? 0.3 : 0.28), size * 0.36), drop = max(base.down + size * (tall ? -0.02 : 0.05), size * 0.18)
        if let low { drop = max(drop, low.up - size * 0.36) }
        if let top { rise = max(rise, top.down + size * 0.24) }
        if let low, let top {
            let short = size * 0.14 - ((rise - top.down) - (low.up - drop))
            if short > 0 { (rise, drop) = (rise + short / 2, drop + short / 2) }
        }
        let gap = size * 0.05
        return Box(base.width + gap + max(low?.width ?? 0, top?.width ?? 0) + gap, max(base.up, top.map { rise + $0.up } ?? 0), max(base.down, low.map { drop + $0.down } ?? 0)) { context, at in
            base.draw(context, at)
            low?.draw(context, CGPoint(x: at.x + base.width + gap * (tall ? 0 : 1), y: at.y + drop))
            top?.draw(context, CGPoint(x: at.x + base.width + gap, y: at.y - rise))
        }
    }

    private func stacked(_ base: Box, _ low: Box?, _ top: Box?, _ size: Double) -> Box {
        let width = max(base.width, low?.width ?? 0, top?.width ?? 0), gap = size * 0.12
        let rise = base.up + gap + (top?.down ?? 0), drop = base.down + gap + (low?.up ?? 0)
        return Box(width, top.map { rise + $0.up } ?? base.up, low.map { drop + $0.down } ?? base.down) { context, at in
            base.draw(context, CGPoint(x: at.x + (width - base.width) / 2, y: at.y))
            if let low { low.draw(context, CGPoint(x: at.x + (width - low.width) / 2, y: at.y + drop)) }
            if let top { top.draw(context, CGPoint(x: at.x + (width - top.width) / 2, y: at.y - rise)) }
        }
    }

    private func barred(_ inner: Box, _ above: Bool, _ size: Double, _ thin: Double) -> Box {
        let gap = size * 0.1
        return Box(inner.width, inner.up + (above ? gap + thin : 0), inner.down + (above ? 0 : gap + thin)) { context, at in
            inner.draw(context, at)
            rule(context, at.x + size * 0.03, above ? at.y - inner.up - gap : at.y + inner.down + gap, max(inner.width - size * 0.04, 1), thin)
        }
    }

    /// A bracket as high as what it holds.
    private func fence(_ sign: String, _ reach: Double, _ axis: Double, _ size: Double) -> Box {
        guard !sign.isEmpty, sign != " " else { return Box(size * 0.06, 0, 0) { _, _ in } }
        let glyph = write(sign, size)
        guard glyph.high > 0 else { return glyph }
        let high = max(2 * reach, glyph.high), tall = high / glyph.high, wide = min(1 + (tall - 1) * 0.12, 1.5), middle = (glyph.up - glyph.down) / 2
        return Box(glyph.width * wide, axis + high / 2, high / 2 - axis) { context, at in
            context.saveGState()
            context.translateBy(x: at.x, y: at.y - axis)
            context.scaleBy(x: wide, y: tall)
            glyph.draw(context, CGPoint(x: 0, y: middle))
            context.restoreGState()
        }
    }

    private func grid(_ rows: [[Box]], _ size: Double, gap: Double, places: [String]) -> Box {
        let count = rows.map(\.count).max() ?? 0
        guard count > 0 else { return .nothing }
        let widths = (0..<count).map { column in rows.compactMap { $0.indices.contains(column) ? $0[column].width : nil }.max() ?? 0 }
        let ups = rows.map { max($0.map(\.up).max() ?? 0, size * 0.55) }, downs = rows.map { max($0.map(\.down).max() ?? 0, size * 0.16) }, space = size * 0.28
        let high = zip(ups, downs).reduce(0) { $0 + $1.0 + $1.1 } + space * Double(rows.count - 1), top = high / 2 + size * 0.26
        return Box(widths.reduce(0, +) + gap * Double(count - 1), top, high - top) { context, at in
            var y = at.y - top
            for (index, row) in rows.enumerated() {
                var x = at.x
                y += ups[index]
                for (column, box) in row.enumerated() {
                    let place = places.isEmpty ? "center" : places[min(column, places.count - 1)], spare = widths[column] - box.width
                    box.draw(context, CGPoint(x: x + (place == "left" ? 0 : place == "right" ? spare : spare / 2), y: y))
                    x += widths[column] + gap
                }
                y += downs[index] + space
            }
        }
    }
}

