import CoreGraphics
import Foundation

/// The outline of a shape, worked out from the formulas that describe it. Office has one such
/// description for each of its 187 shapes, and files can bring their own.
struct Outline {
    struct Part {
        let path: CGPath
        let tone: String?
        let filled: Bool
        let stroked: Bool
    }
    var parts: [Part] = []
    /// Where the text goes.
    var room: CGRect

    private static let presets: Node? = Bundle.main.url(forResource: "outlines", withExtension: "xml").flatMap { try? Data(contentsOf: $0) }.flatMap(Node.parse)
    private static let known: [String: Node] = Dictionary((presets?.kids ?? []).map { ($0.name, $0) }) { first, _ in first }

    /// - Parameter shape: “prstGeom” or “custGeom”; nil is a rectangle.
    init(_ shape: Node?, size: CGSize) {
        room = CGRect(origin: .zero, size: size)
        let preset = shape?.name == "prstGeom", body = preset ? Self.known[shape?.string("prst") ?? ""] : shape
        guard let shape, let body, body["pathLst"] != nil else {
            parts = [Part(path: CGPath(rect: room, transform: nil), tone: nil, filled: true, stroked: true)]
            return
        }
        // In the unit of the file, 12700 to a point.
        let w = size.width * 12_700, h = size.height * 12_700
        var values = Self.basics(w, h)
        func value(_ text: String?) -> Double {
            guard let text else { return 0 }
            return values[text] ?? Double(text).flatMap { $0.isFinite && abs($0) < 1e12 ? $0 : nil } ?? 0
        }
        var guides = body["avLst"]?.all("gd") ?? []
        if preset {
            let own = shape["avLst"]?.all("gd") ?? []
            guides = guides.map { old in own.first { $0.string("name") == old.string("name") } ?? old }
        }
        for guide in guides + (body["gdLst"]?.all("gd") ?? []) {
            guard let name = guide.string("name"), let formula = guide.string("fmla") else { continue }
            let words = formula.split(separator: " ").map(String.init)
            let a = words.count > 1 ? value(words[1]) : 0, b = words.count > 2 ? value(words[2]) : 0, c = words.count > 3 ? value(words[3]) : 0
            let new = Self.work(words.first ?? "", a, b, c)
            values[name] = new.isFinite ? new : 0
        }
        for path in body["pathLst"]?.all("path") ?? [] {
            let wide = path.number("w") ?? 0, high = path.number("h") ?? 0
            let x = (wide > 0 ? w / wide : 1) / 12_700, y = (high > 0 ? h / high : 1) / 12_700
            let line = CGMutablePath()
            func point(_ node: Node?) -> CGPoint { CGPoint(x: value(node?.string("x")) * x, y: value(node?.string("y")) * y) }
            for step in path.kids {
                let points = step.all("pt").map(point)
                if step.name != "moveTo", step.name != "close", line.isEmpty { line.move(to: .zero) }
                switch step.name {
                case "moveTo": if let to = points.first { line.move(to: to) }
                case "lnTo": if let to = points.first { line.addLine(to: to) }
                case "quadBezTo": if points.count > 1 { line.addQuadCurve(to: points[1], control: points[0]) }
                case "cubicBezTo": if points.count > 2 { line.addCurve(to: points[2], control1: points[0], control2: points[1]) }
                case "arcTo": Self.arc(line, value(step.string("wR")) * x, value(step.string("hR")) * y, value(step.string("stAng")), value(step.string("swAng")))
                case "close": line.closeSubpath()
                default: break
                }
            }
            let fill = path.string("fill")
            parts.append(Part(path: line, tone: fill, filled: fill != "none", stroked: path.flag("stroke") ?? true))
        }
        if let rect = body["rect"] {
            let l = value(rect.string("l")) / 12_700, t = value(rect.string("t")) / 12_700, r = value(rect.string("r")) / 12_700, b = value(rect.string("b")) / 12_700
            if r > l, b > t { room = CGRect(x: l, y: t, width: r - l, height: b - t) }
        }
    }

    private static func basics(_ w: Double, _ h: Double) -> [String: Double] {
        let s = min(w, h)
        var all: [String: Double] = ["w": w, "h": h, "l": 0, "t": 0, "r": w, "b": h, "hc": w / 2, "vc": h / 2, "ss": s, "ls": max(w, h),
                                     "cd2": 10_800_000, "cd4": 5_400_000, "cd8": 2_700_000, "3cd4": 16_200_000, "3cd8": 8_100_000, "5cd8": 13_500_000, "7cd8": 18_900_000]
        for part in [2, 3, 4, 5, 6, 8, 10, 12, 16, 32] {
            all["wd\(part)"] = w / Double(part)
            all["hd\(part)"] = h / Double(part)
            all["ssd\(part)"] = s / Double(part)
        }
        return all
    }

    private static func work(_ sign: String, _ a: Double, _ b: Double, _ c: Double) -> Double {
        func turn(_ angle: Double) -> Double { angle / 60_000 * .pi / 180 }
        switch sign {
        case "val": return a
        case "*/": return c == 0 ? 0 : a * b / c
        case "+-": return a + b - c
        case "+/": return c == 0 ? 0 : (a + b) / c
        case "?:": return a > 0 ? b : c
        case "abs": return abs(a)
        case "at2": return atan2(b, a) * 180 / .pi * 60_000
        case "cat2": return a * cos(atan2(c, b))
        case "sat2": return a * sin(atan2(c, b))
        case "cos": return a * cos(turn(b))
        case "sin": return a * sin(turn(b))
        case "tan": return a * tan(turn(b))
        case "max": return max(a, b)
        case "min": return min(a, b)
        case "mod": return (a * a + b * b + c * c).squareRoot()
        case "pin": return b < a ? a : b > c ? c : b
        case "sqrt": return max(a, 0).squareRoot()
        default: return 0
        }
    }

    /// An arc of an ellipse from where the path is. Its angles are those that are seen.
    static func arc(_ path: CGMutablePath, _ wide: Double, _ high: Double, _ start: Double, _ sweep: Double) {
        guard wide > 0 || high > 0, abs(sweep) > 0 else { return }
        func inner(_ angle: Double) -> Double {
            let seen = angle / 60_000 * .pi / 180, bent = atan2(wide * sin(seen), high * cos(seen))
            return bent + 2 * .pi * ((seen - bent) / (2 * .pi)).rounded()
        }
        let from = inner(start), to = inner(start + min(max(sweep, -21_600_000), 21_600_000)), here = path.currentPoint
        // Angles without end, from a damaged file, aren't an arc.
        guard abs(to - from) < 20 else { return }
        let middle = CGPoint(x: here.x - wide * cos(from), y: here.y - high * sin(from))
        let count = max(Int((abs(to - from) / (.pi / 2)).rounded(.up)), 1), step = (to - from) / Double(count), k = 4 / 3 * tan(step / 4)
        for index in 0..<count {
            let a = from + step * Double(index), b = a + step
            let first = CGPoint(x: middle.x + wide * (cos(a) - k * sin(a)), y: middle.y + high * (sin(a) + k * cos(a)))
            let second = CGPoint(x: middle.x + wide * (cos(b) + k * sin(b)), y: middle.y + high * (sin(b) - k * cos(b)))
            path.addCurve(to: CGPoint(x: middle.x + wide * cos(b), y: middle.y + high * sin(b)), control1: first, control2: second)
        }
    }
}
