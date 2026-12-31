import PencilKit
import UIKit

/// The ink of a page in a form that anybody can read. PencilKit's own data is for Apple's devices only, so in our cloud
/// this lies beside it: for Android and the browser one day, and so that nobody's notes ever depend on one company.
///
/// JSON. A stroke is a line through points, a uniform cubic B-spline as PencilKit has it. Each thing about its points is
/// a list of whole numbers of its own: the first as it is, and then how much each one differs from the one before.
/// A list with one number means that it is the same for all.
struct Strokes: Codable {
    struct Line: Codable {
        /// pen, marker, pencil, monoline, fountainPen, watercolor, crayon or a later one.
        var ink: String
        /// RRGGBBAA
        var color: String
        /// When it was written, in seconds since 1970.
        var at: Double
        /// Where, in hundredths of a point of the page.
        var x: [Int], y: [Int]
        /// Milliseconds since the beginning.
        var t: [Int]
        /// How wide and how high the tip is, in hundredths of a point.
        var w: [Int], h: [Int]
        /// How much it covers, how hard it was pressed, and where the Pencil leaned to and how much: in thousandths, the
        /// last two of a radian.
        var o: [Int], f: [Int], az: [Int], al: [Int]
        /// Thousandths by which some inks are narrower.
        var s: [Int]
        /// Where the whole line was moved, turned or stretched to: a, b, c, d, x, y.
        var move: [Double]?
        /// Only what is inside of this can be seen, because the rest was erased: a path as in SVG.
        var mask: String?
        /// For the grain of a pencil.
        var seed: UInt32
    }

    var v = 1
    var strokes: [Line]

    // MARK: Out of PencilKit

    init(_ drawing: PKDrawing) { strokes = drawing.strokes.map(Self.line) }

    private static func line(_ stroke: PKStroke) -> Line {
        let points = Array(stroke.path), name = stroke.ink.inkType.rawValue
        func list(_ scale: Double, _ value: (PKStrokePoint) -> Double) -> [Int] { packed(points.map { whole(value($0) * scale) }) }
        return Line(
            ink: name.hasPrefix(known) ? String(name.dropFirst(known.count)) : name, color: hex(stroke.ink.color), at: stroke.path.creationDate.timeIntervalSince1970,
            x: list(100) { Double($0.location.x) }, y: list(100) { Double($0.location.y) }, t: list(1000) { Double($0.timeOffset) },
            w: list(100) { Double($0.size.width) }, h: list(100) { Double($0.size.height) }, o: list(1000) { Double($0.opacity) }, f: list(1000) { Double($0.force) },
            az: list(1000) { Double($0.azimuth) }, al: list(1000) { Double($0.altitude) }, s: list(1000) { Double($0.secondaryScale) },
            move: stroke.transform.isIdentity ? nil : [stroke.transform.a, stroke.transform.b, stroke.transform.c, stroke.transform.d, stroke.transform.tx, stroke.transform.ty].map { $0.isFinite ? Double($0) : 0 },
            mask: stroke.mask.map { path($0.cgPath) }, seed: stroke.randomSeed)
    }

    private static let known = "com.apple.ink."
    private static func whole(_ value: Double) -> Int { value.isFinite ? Int(min(max(value, -1e12), 1e12).rounded()) : 0 }

    private static func packed(_ all: [Int]) -> [Int] {
        guard let first = all.first, all.contains(where: { $0 != first }) else { return Array(all.prefix(1)) }
        return [first] + zip(all.dropFirst(), all).map { $0 - $1 }
    }

    private static func hex(_ color: UIColor) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha].map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }

    private static func path(_ path: CGPath) -> String {
        var all: [String] = []
        path.applyWithBlock { part in
            let (sign, count): (String, Int) = switch part.pointee.type {
            case .moveToPoint: ("M", 1)
            case .addLineToPoint: ("L", 1)
            case .addQuadCurveToPoint: ("Q", 2)
            case .addCurveToPoint: ("C", 3)
            default: ("Z", 0)
            }
            all.append(([sign] + (0..<count).flatMap { [part.pointee.points[$0].x, part.pointee.points[$0].y] }.map { String(Double(whole(Double($0) * 100)) / 100) }).joined(separator: " "))
        }
        return all.joined(separator: " ")
    }

    // MARK: Back

    var drawing: PKDrawing { PKDrawing(strokes: strokes.map(Self.stroke)) }

    private static func stroke(_ line: Line) -> PKStroke {
        let count = line.x.count == 1 || line.y.count == 1 ? [line.x, line.y, line.t, line.w, line.h, line.o, line.f, line.az, line.al, line.s].map(\.count).max() ?? 0 : min(line.x.count, line.y.count)
        func list(_ all: [Int], _ scale: Double, _ usual: Double) -> [Double] {
            var now = 0
            let values = all.map { now += $0; return Double(now) / scale }
            return (0..<count).map { values.isEmpty ? usual : values.count == 1 ? values[0] : values[min($0, values.count - 1)] }
        }
        let x = list(line.x, 100, 0), y = list(line.y, 100, 0), t = list(line.t, 1000, 0), w = list(line.w, 100, 3), h = list(line.h, 100, 3)
        let o = list(line.o, 1000, 1), f = list(line.f, 1000, 1), az = list(line.az, 1000, 0), al = list(line.al, 1000, 1), s = list(line.s, 1000, 1)
        let points = (0..<count).map { PKStrokePoint(location: CGPoint(x: x[$0], y: y[$0]), timeOffset: t[$0], size: CGSize(width: w[$0], height: h[$0]), opacity: o[$0], force: f[$0], azimuth: az[$0], altitude: al[$0], secondaryScale: s[$0]) }
        // An ink that this version doesn't have is written with the pen.
        let ink = PKInk(PKInk.InkType(rawValue: known + line.ink) ?? PKInk.InkType(rawValue: line.ink) ?? .pen, color: color(line.color))
        let move = line.move.flatMap { $0.count == 6 ? CGAffineTransform(a: $0[0], b: $0[1], c: $0[2], d: $0[3], tx: $0[4], ty: $0[5]) : nil } ?? .identity
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: line.at)), transform: move, mask: line.mask.map(bezier), randomSeed: line.seed)
    }

    private static func color(_ hex: String) -> UIColor {
        let value = UInt32(hex, radix: 16) ?? 255
        return UIColor(red: CGFloat(value >> 24 & 255) / 255, green: CGFloat(value >> 16 & 255) / 255, blue: CGFloat(value >> 8 & 255) / 255, alpha: CGFloat(value & 255) / 255)
    }

    private static func bezier(_ text: String) -> UIBezierPath {
        let path = UIBezierPath(), parts = text.split(separator: " ")
        var at = 0
        func point() -> CGPoint {
            defer { at += 2 }
            return at + 1 < parts.count ? CGPoint(x: Double(parts[at]) ?? 0, y: Double(parts[at + 1]) ?? 0) : .zero
        }
        while at < parts.count {
            let sign = parts[at]
            at += 1
            switch sign {
            case "M": path.move(to: point())
            case "L": path.addLine(to: point())
            case "Q": let by = point(); path.addQuadCurve(to: point(), controlPoint: by)
            case "C": let one = point(), two = point(); path.addCurve(to: point(), controlPoint1: one, controlPoint2: two)
            case "Z": path.close()
            default: break
            }
        }
        return path
    }
}
