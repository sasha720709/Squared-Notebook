import CoreGraphics
import CoreText
import Foundation

/// The text of a shape or a cell, broken into lines the way PowerPoint does it.
final class Words {
    /// How a letter looks.
    private struct Letter {
        var size = 18.0, bold = false, italic = false, hue = Hue.black, latin = "+mn-lt", cs = "+mn-cs", sign: String?
        var under: String?, struck = false, lift = 0.0, caps: String?, apart = 0.0, behind: Hue?
    }

    private enum Gap {
        case part(Double), points(Double)
        init?(_ node: Node?) {
            if let part = node?["spcPct"]?.number("val") { self = .part(part / 100_000) } else if let points = node?["spcPts"]?.number("val") { self = .points(points / 100) } else { return nil }
        }
        func points(_ size: Double) -> Double { switch self { case .part(let part): part * size; case .points(let points): points } }
    }

    private enum Dot { case none, sign(String), number(String, Int) }

    /// How a paragraph lies.
    private struct Block {
        var left = 0.0, first = 0.0, right = 0.0, place: String?, back = false
        var line = Gap.part(1), before = Gap.points(0), after = Gap.points(0)
        var dot = Dot.none, dotFont: String?, dotHue: Hue?, dotSize: Gap?
        var tabs: [(Double, String)] = [], tab = 72.0
    }

    fileprivate struct Line {
        let ctLine: CTLine?
        let box: Box?
        let x: Double, y: Double, high: Double
        let dot: (CTLine, Double)?
    }

    struct Laid {
        fileprivate var lines: [Line] = []
        var high = 0.0
        /// As wide as the longest line.
        var wide = 0.0
    }

    private let body: Node, styles: [Node], own: Node?, scope: Scope, tint: Hue?, bold: Bool?

    /// - Parameters:
    ///   - styles: from the most general to the closest.
    ///   - own: what the shape itself says, which comes after everything else.
    ///   - tint: the colour that a shape's style gives to its text.
    init(_ body: Node, styles: [Node], own: Node?, scope: Scope, tint: Hue? = nil, bold: Bool? = nil) {
        (self.body, self.styles, self.own, self.scope, self.tint, self.bold) = (body, styles, own, scope, tint, bold)
    }

    var isEmpty: Bool { !body.all("p").contains { $0.kids.contains { ["r", "fld", "m", "oMathPara", "oMath"].contains($0.name) } } }

    /// Where the first paragraph lies.
    var place: String { body["p"].map { start($0).0 }.map { $0.place ?? ($0.back ? "r" : "l") } ?? "l" }

    // MARK: What applies

    private func apply(_ node: Node?, to block: inout Block, _ letter: inout Letter) {
        guard let node else { return }
        if let v = node.number("marL") { block.left = v / 12_700 }
        if let v = node.number("indent") { block.first = v / 12_700 }
        if let v = node.number("marR") { block.right = v / 12_700 }
        if let v = node.string("algn") { block.place = v }
        if let v = node.flag("rtl") { block.back = v }
        if let v = node.number("defTabSz"), v > 0 { block.tab = v / 12_700 }
        if let v = Gap(node["lnSpc"]) { block.line = v }
        if let v = Gap(node["spcBef"]) { block.before = v }
        if let v = Gap(node["spcAft"]) { block.after = v }
        if let tabs = node["tabLst"] { block.tabs = tabs.all("tab").map { (($0.number("pos") ?? 0) / 12_700, $0.string("algn") ?? "l") } }
        for kid in node.kids {
            switch kid.name {
            case "buNone": block.dot = .none
            case "buChar": block.dot = .sign(kid.string("char") ?? "•")
            case "buAutoNum": block.dot = .number(kid.string("type") ?? "arabicPeriod", kid.whole("startAt") ?? 1)
            case "buBlip": block.dot = .sign("•")
            case "buFont": block.dotFont = kid.string("typeface")
            case "buFontTx": block.dotFont = nil
            case "buClr": block.dotHue = scope.hue(kid)
            case "buClrTx": block.dotHue = nil
            case "buSzPct": block.dotSize = kid.number("val").map { .part($0 / 100_000) }
            case "buSzPts": block.dotSize = kid.number("val").map { .points($0 / 100) }
            case "buSzTx": block.dotSize = nil
            case "defRPr": apply(kid, to: &letter)
            default: break
            }
        }
    }

    private func apply(_ node: Node?, to letter: inout Letter) {
        guard let node else { return }
        if let v = node.number("sz"), v >= 100 { letter.size = v / 100 }
        if let v = node.flag("b") { letter.bold = v }
        if let v = node.flag("i") { letter.italic = v }
        if let v = node.string("u") { letter.under = v == "none" ? nil : v }
        if let v = node.string("strike") { letter.struck = v != "noStrike" }
        if let v = node.number("baseline") { letter.lift = v / 100_000 }
        if let v = node.string("cap") { letter.caps = v == "none" ? nil : v }
        if let v = node.number("spc") { letter.apart = v / 100 }
        if let paint = scope.paint(in: node) { letter.hue = paint.hue ?? (node["noFill"] != nil ? .clear : letter.hue) }
        if let v = node["highlight"] { letter.behind = scope.hue(v) }
        if let v = node["latin"]?.string("typeface"), !v.isEmpty { (letter.latin, letter.sign) = (v, nil) }
        if let v = node["cs"]?.string("typeface"), !v.isEmpty { letter.cs = v }
        if let v = node["sym"]?.string("typeface"), !v.isEmpty { letter.sign = v }
        if let link = node["hlinkClick"], link.link("id")?.isEmpty == false {
            if node.first(["solidFill"]) == nil || link.deep("hlinkClr") == nil { letter.hue = scope.scheme("hlink") }
            letter.under = "sng"
        }
    }

    private func face(_ name: String, back: Bool) -> String {
        let face = name.hasPrefix("+mj") ? scope.theme.major : name.hasPrefix("+mn") ? scope.theme.minor : nil
        guard let face else { return name }
        if !back { return face.latin }
        return face.cs.isEmpty ? face.scripts["Hebr"] ?? "Arial" : face.cs
    }

    private func start(_ paragraph: Node) -> (Block, Letter) {
        var block = Block(), letter = Letter()
        let about = paragraph["pPr"], level = min(max(about?.whole("lvl") ?? 0, 0), 8)
        for style in styles {
            apply(style["defPPr"], to: &block, &letter)
            apply(style["lvl\(level + 1)pPr"], to: &block, &letter)
        }
        if let tint { letter.hue = tint }
        if let bold { letter.bold = bold }
        apply(own?["defPPr"], to: &block, &letter)
        apply(own?["lvl\(level + 1)pPr"], to: &block, &letter)
        apply(about, to: &block, &letter)
        return (block, letter)
    }

    // MARK: Letters to lines

    private static let boxKey = NSAttributedString.Key("box"), behindKey = NSAttributedString.Key("behind"), struckKey = NSAttributedString.Key("struck")
    private static func key(_ key: CFString) -> NSAttributedString.Key { NSAttributedString.Key(key as String) }

    private func write(_ text: String, _ letter: Letter, _ scale: Double, into out: NSMutableAttributedString) {
        var size = letter.size * scale
        if letter.lift != 0 { size *= 0.66 }
        var text = text.replacingOccurrences(of: "\u{B}", with: " ").replacingOccurrences(of: "\n", with: " ")
        let latin = face(letter.latin, back: false)
        for font in [letter.sign, latin].compactMap({ $0 }) { text = Letters.plain(text, in: font) }
        if letter.caps == "all" { text = text.uppercased() }
        func add(_ part: String, back: Bool, size: Double) {
            var marks: [NSAttributedString.Key: Any] = [
                Self.key(kCTFontAttributeName): Letters.font(back ? face(letter.cs, back: true) : latin, size, bold: letter.bold, italic: letter.italic),
                Self.key(kCTForegroundColorAttributeName): letter.hue.cg,
            ]
            if letter.apart != 0 { marks[Self.key(kCTKernAttributeName)] = letter.apart * scale }
            if letter.lift != 0 { marks[Self.key(kCTBaselineOffsetAttributeName)] = -letter.lift * letter.size * scale }
            if let under = letter.under { marks[Self.key(kCTUnderlineStyleAttributeName)] = under == "dbl" ? CTUnderlineStyle.double.rawValue : under == "heavy" ? CTUnderlineStyle.thick.rawValue : CTUnderlineStyle.single.rawValue }
            if let behind = letter.behind { marks[Self.behindKey] = behind.cg }
            if letter.struck { marks[Self.struckKey] = letter.hue.cg }
            out.append(NSAttributedString(string: part, attributes: marks))
        }
        // Hebrew has a font of its own. What lies between goes with what comes before it.
        var part = String.UnicodeScalarView(), back = false, small = false
        func end() {
            if !part.isEmpty { add(small ? String(part).uppercased() : String(part), back: back, size: small ? size * 0.8 : size) }
            part = String.UnicodeScalarView()
        }
        for scalar in text.unicodeScalars {
            let now = Letters.backwards(scalar) ? true : scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) ? false : back
            let low = letter.caps == "small" && scalar.properties.isLowercase
            if now != back || low != small { end() }
            (back, small) = (now, low)
            part.append(scalar)
        }
        end()
    }

    private static let hold: CTRunDelegateCallbacks = CTRunDelegateCallbacks(version: kCTRunDelegateVersion1, dealloc: { Unmanaged<Box>.fromOpaque($0).release() },
        getAscent: { CGFloat(Unmanaged<Box>.fromOpaque($0).takeUnretainedValue().up) }, getDescent: { CGFloat(Unmanaged<Box>.fromOpaque($0).takeUnretainedValue().down) },
        getWidth: { CGFloat(Unmanaged<Box>.fromOpaque($0).takeUnretainedValue().width) })

    private func write(_ box: Box, into out: NSMutableAttributedString) {
        var hold = Self.hold
        guard let delegate = CTRunDelegateCreate(&hold, Unmanaged.passRetained(box).toOpaque()) else { return }
        out.append(NSAttributedString(string: "\u{FFFC}", attributes: [Self.key(kCTRunDelegateAttributeName): delegate, Self.boxKey: box]))
    }

    private static func count(_ kind: String, _ number: Int) -> String {
        func letters(_ n: Int) -> String { String(repeating: String(Unicode.Scalar(UInt8(97 + (n - 1) % 26))), count: min((n - 1) / 26 + 1, 8)) }
        func roman(_ n: Int) -> String {
            var rest = min(n, 3999), out = ""
            for (value, sign) in [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"), (90, "xc"), (50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")] {
                while rest >= value { (out, rest) = (out + sign, rest - value) }
            }
            return out
        }
        let n = max(number, 1), hebrew = ["א", "ב", "ג", "ד", "ה", "ו", "ז", "ח", "ט", "י", "יא", "יב", "יג", "יד", "טו", "טז", "יז", "יח", "יט", "כ"]
        let sign = kind.hasPrefix("alphaLc") ? letters(n) : kind.hasPrefix("alphaUc") ? letters(n).uppercased() : kind.hasPrefix("romanLc") ? roman(n) : kind.hasPrefix("romanUc") ? roman(n).uppercased()
            : kind.hasPrefix("hebrew") && n <= hebrew.count ? hebrew[n - 1] : kind.hasPrefix("circle") && n <= 20 ? String(Unicode.Scalar(0x2460 + UInt32(n) - 1)!) : String(n)
        return kind.hasSuffix("ParenBoth") ? "(\(sign))" : kind.hasSuffix("ParenR") ? sign + ")" : kind.hasSuffix("Period") ? sign + "." : kind.hasSuffix("Minus") ? sign + "-" : sign
    }

    /// Breaks the text into lines.
    /// - Parameters:
    ///   - width: nil if a line may be as long as it likes.
    ///   - cut: by how much the lines come closer.
    func lay(_ width: Double?, scale: Double = 1, cut: Double = 0) -> Laid {
        let laid = lines(width, nil, scale, cut)
        // Lines of any length lie to the left, in the middle or to the right of the longest.
        return width == nil && laid.lines.count > 1 ? lines(nil, laid.wide, scale, cut) : laid
    }

    private func lines(_ width: Double?, _ span: Double?, _ scale: Double, _ cut: Double) -> Laid {
        var laid = Laid(), numbers: [Int: (kind: String, next: Int)] = [:]
        let paragraphs = body.all("p"), room = width ?? 0
        for (index, paragraph) in paragraphs.enumerated() {
            let (block, base) = start(paragraph), level = paragraph["pPr"]?.whole("lvl") ?? 0
            var parts = [NSMutableAttributedString()], alone: [Box] = [], first: Letter?
            /// Where a formula on a line of its own stands.
            var middle: String?
            var last = base
            if let end = paragraph["endParaRPr"] { apply(end, to: &last) }
            for kid in paragraph.kids {
                var letter = base
                switch kid.name {
                case "r", "fld":
                    apply(kid["rPr"], to: &letter)
                    let slide = kid.name == "fld" && kid.string("type") == "slidenum"
                    let text = slide ? String(scope.number) : kid.all("t").map(\.text).joined()
                    if !text.isEmpty, first == nil { first = letter }
                    write(text, letter, scale, into: parts[parts.count - 1])
                case "br":
                    parts.append(NSMutableAttributedString())
                    apply(kid["rPr"], to: &last)
                case "m", "oMath", "oMathPara":
                    let own = kid.deep("rPr").flatMap { $0.number("sz") == nil ? nil : $0 } ?? deepSize(kid)
                    apply(own, to: &letter)
                    if own?.first(["solidFill"]) == nil { letter.hue = base.hue }
                    if first == nil { first = letter }
                    let boxes = Formula(hue: letter.hue).lines(kid, size: letter.size * scale)
                    if Formula.alone(kid), paragraph.kids.filter({ ["r", "m"].contains($0.name) }).count == 1 {
                        alone += boxes
                        middle = kid.deep("oMathParaPr")?["jc"]?.value ?? "center"
                    } else { for box in boxes { write(box, into: parts[parts.count - 1]) } }
                default: break
                }
            }
            let empty = first == nil, main = first ?? last, size = main.size * scale
            // The space above the first paragraph is left out.
            if index > 0 { laid.high += block.before.points(size * 1.2) * (1 - cut) }

            // The sign before it.
            var dot: CTLine?, dotWide = 0.0, sign: String?
            switch block.dot {
            case .none: numbers[level] = nil
            case .sign(let text): if !empty { sign = text }
                numbers[level] = nil
            case .number(let kind, let from):
                if !empty {
                    let next = numbers[level].flatMap { $0.kind == kind ? $0.next : nil } ?? from
                    sign = Self.count(kind, next)
                    numbers[level] = (kind, next + 1)
                }
            }
            for deeper in numbers.keys where deeper > level { numbers[deeper] = nil }
            if let sign {
                var letter = main
                (letter.under, letter.struck, letter.lift, letter.caps, letter.behind, letter.sign) = (nil, false, 0, nil, nil, nil)
                if let hue = block.dotHue { letter.hue = hue }
                if let font = block.dotFont { letter.latin = font }
                switch block.dotSize {
                case .part(let part): letter.size *= part
                case .points(let points): letter.size = points
                case nil: break
                }
                let text = NSMutableAttributedString()
                write(sign, letter, scale, into: text)
                let line = CTLineCreateWithAttributedString(text)
                (dot, dotWide) = (line, CTLineGetTypographicBounds(line, nil, nil, nil))
            }

            // In a paragraph from right to left everything begins on the right.
            let back = block.back, place = block.place ?? (back ? "r" : "l")
            let lead = back && block.left == 0 && block.right > 0 ? block.right : block.left, far = back && block.left == 0 ? 0 : block.right
            func add(_ line: CTLine?, _ box: Box?, wide: Double, spare: Double, up: Double, down: Double, gap: Double, from: Double, dotted: Bool) {
                let natural = up + down + gap
                let high: Double = switch block.line {
                case .part(let part): natural * max(part - cut, 0.3)
                case .points(let points): points * scale
                }
                let y = laid.high + high - down * min(high / max(natural, 0.1), 1)
                let area = width == nil ? span ?? wide - spare + from + far : room, open = area - from - far
                let seen = wide - spare
                // The space at the end of a line hangs out and doesn't count.
                var x = switch place {
                case "ctr": (open - seen) / 2
                case "r": open - seen
                default: 0.0
                }
                x += back ? far : from
                if let middle { x = middle == "left" ? from : middle == "right" ? area - far - seen : (area - seen) / 2 }
                let mark = dotted ? dot.map { sign in (sign, back ? x + seen + max(from - (lead + block.first) - dotWide, dotWide * 0.2) : x - max(from - (lead + block.first), dotWide * 1.2)) } : nil
                laid.lines.append(Line(ctLine: line, box: box, x: x, y: y, high: high, dot: mark))
                laid.high += high
                laid.wide = max(laid.wide, from + seen + far)
            }

            if !alone.isEmpty {
                for box in alone { add(nil, box, wide: box.width, spare: 0, up: max(box.up + size * 0.2, size * 0.95), down: max(box.down + size * 0.2, size * 0.25), gap: 0, from: lead, dotted: false) }
                parts = []
            }
            for (number, part) in parts.enumerated() {
                // The sign and the text behind it: the text begins at the margin, or after a long sign.
                let hang = lead + block.first
                func from(_ first: Bool) -> Double { first ? (dot != nil ? max(lead, hang + dotWide * 1.1) : max(hang, 0)) : lead }
                guard part.length > 0 else {
                    let font = Letters.font(face(last.latin, back: false), (empty ? last.size : main.size) * scale)
                    add(nil, nil, wide: 0, spare: 0, up: CTFontGetAscent(font), down: CTFontGetDescent(font), gap: CTFontGetLeading(font), from: from(number == 0), dotted: false)
                    continue
                }
                part.addAttribute(Self.key(kCTParagraphStyleAttributeName), value: style(block), range: NSRange(location: 0, length: part.length))
                let setter = CTTypesetterCreateWithAttributedString(part)
                var spot = 0
                while spot < part.length {
                    let begins = number == 0 && spot == 0, from = from(begins), open = max(room - from - far, 4)
                    let count = width == nil ? part.length - spot : max(CTTypesetterSuggestLineBreakWithOffset(setter, spot, open, from), 1)
                    var line = CTTypesetterCreateLineWithOffset(setter, CFRange(location: spot, length: count), from)
                    spot += count
                    if width != nil, place == "just" || place == "dist", spot < part.length || place == "dist", let full = CTLineCreateJustifiedLine(line, 1, open) { line = full }
                    var up: CGFloat = 0, down: CGFloat = 0, gap: CGFloat = 0
                    let wide = CTLineGetTypographicBounds(line, &up, &down, &gap)
                    add(line, nil, wide: wide, spare: CTLineGetTrailingWhitespaceWidth(line), up: up, down: down, gap: gap, from: from, dotted: begins)
                }
            }
            if index < paragraphs.count - 1 { laid.high += block.after.points(size * 1.2) * (1 - cut) }
        }
        return laid
    }

    /// The size of a formula stands with one of its letters.
    private func deepSize(_ node: Node) -> Node? {
        for kid in node.kids {
            if kid.name == "rPr", kid.number("sz") != nil { return kid }
            if let found = deepSize(kid) { return found }
        }
        return nil
    }

    private func style(_ block: Block) -> CTParagraphStyle {
        var way: CTWritingDirection = block.back ? .rightToLeft : .leftToRight, tab = CGFloat(block.tab), wrap = CTLineBreakMode.byWordWrapping
        var tabs = block.tabs.map { CTTextTabCreate($0.1 == "ctr" ? .center : $0.1 == "r" ? .right : .left, $0.0, nil) } as CFArray
        return withUnsafeBytes(of: &way) { way in withUnsafeBytes(of: &tab) { tab in withUnsafeBytes(of: &wrap) { wrap in withUnsafeBytes(of: &tabs) { tabs in
            CTParagraphStyleCreate([
                CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: way.baseAddress!),
                CTParagraphStyleSetting(spec: .defaultTabInterval, valueSize: MemoryLayout<CGFloat>.size, value: tab.baseAddress!),
                CTParagraphStyleSetting(spec: .lineBreakMode, valueSize: MemoryLayout<CTLineBreakMode>.size, value: wrap.baseAddress!),
                CTParagraphStyleSetting(spec: .tabStops, valueSize: MemoryLayout<CFArray>.size, value: tabs.baseAddress!),
            ], 4)
        } } } }
    }

    // MARK: Drawing

    /// - Parameter columns: how many, and the space between them.
    static func draw(_ laid: Laid, at origin: CGPoint, columns: (count: Int, step: Double, high: Double)? = nil, in context: CGContext) {
        var shift = CGPoint.zero, column = 0
        for line in laid.lines {
            if let (count, step, high) = columns, column < count - 1, line.y + shift.y > high {
                column += 1
                shift = CGPoint(x: step * Double(column), y: line.high - line.y - line.high * 0.22)
            }
            let at = CGPoint(x: origin.x + line.x + shift.x, y: origin.y + line.y + shift.y)
            if let (sign, x) = line.dot { Box.line(sign, context, CGPoint(x: origin.x + x + shift.x, y: at.y)) }
            line.box?.draw(context, at)
            guard let ctLine = line.ctLine else { continue }
            let runs = (CTLineGetGlyphRuns(ctLine) as? [CTRun] ?? []).map { run -> (CTRun, [NSAttributedString.Key: Any], Double, Double) in
                var spot = CGPoint.zero
                if CTRunGetGlyphCount(run) > 0 { CTRunGetPositions(run, CFRange(location: 0, length: 1), &spot) }
                return (run, CTRunGetAttributes(run) as? [NSAttributedString.Key: Any] ?? [:], spot.x, CTRunGetTypographicBounds(run, CFRange(location: 0, length: 0), nil, nil, nil))
            }
            for (_, marks, x, wide) in runs {
                if let behind = marks[behindKey] {
                    context.setFillColor(behind as! CGColor)
                    context.fill(CGRect(x: at.x + x, y: at.y - line.high * 0.78, width: wide, height: line.high))
                }
            }
            Box.line(ctLine, context, at)
            for (_, marks, x, wide) in runs {
                (marks[boxKey] as? Box)?.draw(context, CGPoint(x: at.x + x, y: at.y))
                if let struck = marks[struckKey], let font = marks[key(kCTFontAttributeName)] {
                    let size = CTFontGetSize(font as! CTFont)
                    context.setFillColor(struck as! CGColor)
                    context.fill(CGRect(x: at.x + x, y: at.y - size * 0.29, width: wide, height: max(size * 0.05, 0.5)))
                }
            }
        }
    }
}
