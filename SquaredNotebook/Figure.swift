import CoreGraphics
import Foundation

/// What a line by hand was meant to be: straight, round, or with three or four corners. The pen that was held still at
/// its end goes on changing it.
struct Figure {
    static let key = "pen.forms"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private enum Kind {
        case straight(from: CGPoint, to: CGPoint)
        /// Half as wide and as high as it is, and turned.
        case round(middle: CGPoint, half: CGSize, turn: Double)
        /// Its corners one after the other, and how it is turned.
        case box([CGPoint], turn: Double)
        case triangle([CGPoint])
    }

    private var kind: Kind
    /// Where the pen was when it was held.
    private let start: CGPoint

    // MARK: Finding out what it is

    /// Nil if it is none of these. The points are the way of the pen.
    init?(_ way: [CGPoint], zoom: Double) {
        let box = way.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }, size = hypot(box.width, box.height)
        guard way.count > 2, let last = way.last, size * zoom > 40 else { return nil }
        start = last
        let rough = Self.even(way, 24), from = rough[0], length = zip(rough, rough.dropFirst()).reduce(0) { $0 + Self.far($1.0, $1.1) }
        let across = Self.far(from, last)
        if across > 0.86 * length {
            guard rough.allSatisfy({ Self.far($0, from, last) < 0.1 * across }) else { return nil }
            kind = .straight(from: from, to: Self.level(last, from: from, 0.06))
            return
        }
        guard let ring = Self.closed(way, size, length), let mass = Mass(ring) else { return nil }
        let wide = mass.area.squareRoot(), count = Double(ring.count)
        guard mass.area > 0.05 * size * size else { return nil }

        // Each of them as it would lie over what was drawn, and how far that is from it on the whole.
        let round = mass.round
        let outOfRound = ring.reduce(0.0) { sum, point in
            let x = point.x - mass.middle.x, y = point.y - mass.middle.y, (c, s) = (cos(round.turn), sin(round.turn))
            let part = hypot((x * c + y * s) / round.half.width, (y * c - x * s) / round.half.height)
            return sum + abs(part - 1) * hypot(x, y) / max(part, 1e-6)
        } / count / wide
        var square = (off: Double.infinity, corners: [CGPoint](), turn: 0.0)
        for turn in stride(from: 0, to: 90.0, by: 2).map({ $0 * .pi / 180 }) {
            let corners = mass.box(turn), off = ring.reduce(0) { $0 + Self.far($1, corners) } / count / wide
            if off < square.off { square = (off, corners, turn) }
        }
        let three = Self.corners(ring), outOfThree = three.map { corners in ring.reduce(0) { $0 + Self.far($1, corners) } / count / wide * 1.1 } ?? .infinity

        guard min(outOfRound, square.off, outOfThree) < 0.075 else { return nil }
        if outOfRound <= min(square.off, outOfThree) {
            let half = round.half
            if half.height > 0.8 * half.width {
                let radius = (half.width * half.height).squareRoot()
                kind = .round(middle: mass.middle, half: CGSize(width: radius, height: radius), turn: 0)
            } else { kind = .round(middle: mass.middle, half: half, turn: Self.upright(round.turn, 0.2)) }
        } else if square.off <= outOfThree {
            let turn = Self.upright(square.turn, 0.2)
            kind = .box(Self.even(sides: mass.box(turn), 0.1), turn: turn)
        } else { kind = .triangle(Self.flat(three ?? [])) }
    }

    /// The way in so many equal steps.
    private static func even(_ way: [CGPoint], _ count: Int) -> [CGPoint] {
        var sums = [0.0]
        for (a, b) in zip(way, way.dropFirst()) { sums.append(sums[sums.count - 1] + far(a, b)) }
        let all = sums[sums.count - 1]
        guard all > 0 else { return Array(repeating: way[0], count: count) }
        var at = 0
        return (0..<count).map { step in
            let here = all * Double(step) / Double(count - 1)
            while at < way.count - 2, sums[at + 1] < here { at += 1 }
            let long = sums[at + 1] - sums[at], part = long > 0 ? min(max((here - sums[at]) / long, 0), 1) : 0
            return CGPoint(x: way[at].x + (way[at + 1].x - way[at].x) * part, y: way[at].y + (way[at + 1].y - way[at].y) * part)
        }
    }

    /// All around, without what is before the place where the line meets itself again and after it. Nil if it stays open.
    private static func closed(_ way: [CGPoint], _ size: Double, _ length: Double) -> [CGPoint]? {
        let points = even(way, 96), last = points.count - 1
        var best = (cost: Double.infinity, first: 0, last: last)
        for first in 0..<points.count / 5 {
            for end in last - points.count / 4...last {
                let cost = far(points[first], points[end]) + 0.12 * length * Double(first + last - end) / Double(points.count)
                if cost < best.cost { best = (cost, first, end) }
            }
        }
        guard far(points[best.first], points[best.last]) < 0.28 * size else { return nil }
        return even(Array(points[best.first...best.last]), points.count)
    }

    /// What is inside of an outline, as if it were cut out of a sheet.
    private struct Mass {
        let area: Double
        let middle: CGPoint
        private let xx: Double, yy: Double, xy: Double

        init?(_ ring: [CGPoint]) {
            func around(_ points: [CGPoint], _ act: (CGPoint, CGPoint, Double) -> Void) {
                for (index, a) in points.enumerated() {
                    let b = points[(index + 1) % points.count]
                    act(a, b, a.x * b.y - b.x * a.y)
                }
            }
            var area = 0.0, x = 0.0, y = 0.0
            around(ring) { a, b, cross in
                area += cross / 2
                x += (a.x + b.x) * cross / 6
                y += (a.y + b.y) * cross / 6
            }
            guard abs(area) > 1 else { return nil }
            let middle = CGPoint(x: x / area, y: y / area)
            var xx = 0.0, yy = 0.0, xy = 0.0
            around(ring.map { CGPoint(x: $0.x - middle.x, y: $0.y - middle.y) }) { a, b, cross in
                xx += (a.x * a.x + a.x * b.x + b.x * b.x) * cross / 12
                yy += (a.y * a.y + a.y * b.y + b.y * b.y) * cross / 12
                xy += (a.x * b.y + 2 * a.x * a.y + 2 * b.x * b.y + b.x * a.y) * cross / 24
            }
            (self.area, self.middle, self.xx, self.yy, self.xy) = (abs(area), middle, xx / area, yy / area, xy / area)
        }

        /// The ellipse with the same weight on every side.
        var round: (half: CGSize, turn: Double) {
            let apart = hypot((xx - yy) / 2, xy), mean = (xx + yy) / 2
            return (CGSize(width: 2 * (mean + apart).squareRoot(), height: 2 * max(mean - apart, 1e-6).squareRoot()), 0.5 * atan2(2 * xy, xx - yy))
        }

        /// The same as a box that is turned by so much.
        func box(_ turn: Double) -> [CGPoint] {
            let (c, s) = (cos(turn), sin(turn))
            let u = (3 * max(xx * c * c + yy * s * s + 2 * xy * c * s, 1e-6)).squareRoot(), v = (3 * max(xx * s * s + yy * c * c - 2 * xy * c * s, 1e-6)).squareRoot()
            return [(-u, -v), (u, -v), (u, v), (-u, v)].map { CGPoint(x: middle.x + $0 * c - $1 * s, y: middle.y + $0 * s + $1 * c) }
        }
    }

    /// The corners of a triangle: the three points with the most room between them, then where the lines along its sides
    /// meet, because by hand the corners get round.
    private static func corners(_ ring: [CGPoint]) -> [CGPoint]? {
        var best = (area: 0.0, at: [0, 0, 0])
        let some = Array(stride(from: 0, to: ring.count, by: 3))
        for (first, i) in some.enumerated() {
            for (second, j) in some.enumerated().dropFirst(first + 1) {
                for k in some.dropFirst(second + 1) {
                    let area = abs((ring[j].x - ring[i].x) * (ring[k].y - ring[i].y) - (ring[j].y - ring[i].y) * (ring[k].x - ring[i].x))
                    if area > best.area { best = (area, [i, j, k]) }
                }
            }
        }
        var sides: [(at: CGPoint, way: CGVector)] = []
        for side in 0..<3 {
            let from = best.at[side], count = (best.at[(side + 1) % 3] - from + ring.count) % ring.count, cut = max(count * 3 / 20, 1)
            guard count - 2 * cut > 0 else { return nil }
            let points = (cut...count - cut).map { ring[(from + $0) % ring.count] }, all = Double(points.count)
            let middle = CGPoint(x: points.reduce(0) { $0 + $1.x } / all, y: points.reduce(0) { $0 + $1.y } / all)
            var xx = 0.0, yy = 0.0, xy = 0.0
            for point in points {
                let x = point.x - middle.x, y = point.y - middle.y
                (xx, yy, xy) = (xx + x * x, yy + y * y, xy + x * y)
            }
            let turn = 0.5 * atan2(2 * xy, xx - yy)
            sides.append((middle, CGVector(dx: cos(turn), dy: sin(turn))))
        }
        var corners: [CGPoint] = []
        for side in 0..<3 {
            let a = sides[(side + 2) % 3], b = sides[side], det = a.way.dx * b.way.dy - a.way.dy * b.way.dx
            guard abs(det) > 0.12 else { return nil }
            let far = ((b.at.x - a.at.x) * b.way.dy - (b.at.y - a.at.y) * b.way.dx) / det
            corners.append(CGPoint(x: a.at.x + far * a.way.dx, y: a.at.y + far * a.way.dy))
        }
        return corners
    }

    // MARK: Made exact

    /// The end of a line that is almost level or upright is put so that it is.
    private static func level(_ end: CGPoint, from: CGPoint, _ near: Double) -> CGPoint {
        let x = abs(end.x - from.x), y = abs(end.y - from.y)
        if y < near * x { return CGPoint(x: end.x, y: from.y) }
        return x < near * y ? CGPoint(x: from.x, y: end.y) : end
    }

    /// An angle that is almost that of the paper becomes it.
    private static func upright(_ turn: Double, _ near: Double) -> Double {
        let whole = (turn / (.pi / 2)).rounded() * .pi / 2
        return abs(turn - whole) < near ? whole : turn
    }

    /// A box that is almost a square becomes one.
    private static func even(sides corners: [CGPoint], _ near: Double) -> [CGPoint] {
        let (a, b, d) = (corners[0], corners[1], corners[3]), wide = far(a, b), high = far(a, d), side = (wide + high) / 2
        guard abs(wide - high) < near * max(wide, high), min(wide, high) > 0 else { return corners }
        let middle = CGPoint(x: (corners[0].x + corners[2].x) / 2, y: (corners[0].y + corners[2].y) / 2)
        let u = CGVector(dx: (b.x - a.x) / wide * side / 2, dy: (b.y - a.y) / wide * side / 2), v = CGVector(dx: (d.x - a.x) / high * side / 2, dy: (d.y - a.y) / high * side / 2)
        return [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { CGPoint(x: middle.x + $0 * u.dx + $1 * v.dx, y: middle.y + $0 * u.dy + $1 * v.dy) }
    }

    /// The side of a triangle that is almost level lies level, or stands upright.
    private static func flat(_ corners: [CGPoint]) -> [CGPoint] {
        var corners = corners
        for side in corners.indices {
            let next = (side + 1) % corners.count, a = corners[side], b = corners[next], x = abs(b.x - a.x), y = abs(b.y - a.y)
            if y < 0.12 * x {
                (corners[side].y, corners[next].y) = ((a.y + b.y) / 2, (a.y + b.y) / 2)
                break
            } else if x < 0.12 * y {
                (corners[side].x, corners[next].x) = ((a.x + b.x) / 2, (a.x + b.x) / 2)
                break
            }
        }
        return corners
    }

    // MARK: Changing it

    /// The same after the pen has gone on to another place: the end of a line and the nearest corner go along, and what
    /// is round grows with it.
    func moved(to pen: CGPoint) -> Figure {
        var new = self
        let shift = CGVector(dx: pen.x - start.x, dy: pen.y - start.y)
        switch kind {
        case .straight(let from, _): new.kind = .straight(from: from, to: Self.level(pen, from: from, 0.035))
        case .round(let middle, let half, let turn):
            let old = max(Self.far(start, middle), 1), part = max(old + Self.far(pen, middle) - old, 3) / old
            new.kind = .round(middle: middle, half: CGSize(width: half.width * part, height: half.height * part), turn: turn)
        case .box(var corners, let turn):
            let near = Self.nearest(start, corners), across = corners[(near + 2) % 4], corner = CGPoint(x: corners[near].x + shift.dx, y: corners[near].y + shift.dy)
            let (c, s) = (cos(turn), sin(turn)), x = corner.x - across.x, y = corner.y - across.y
            var u = x * c + y * s, v = y * c - x * s
            if abs(abs(u) - abs(v)) < 0.04 * max(abs(u), abs(v)) {
                let side = (abs(u) + abs(v)) / 2
                (u, v) = (u < 0 ? -side : side, v < 0 ? -side : side)
            }
            // The two beside it stay beside it.
            let along = CGPoint(x: across.x + u * c, y: across.y + u * s), up = CGPoint(x: across.x - v * s, y: across.y + v * c)
            corners[near] = CGPoint(x: across.x + u * c - v * s, y: across.y + u * s + v * c)
            (corners[(near + 1) % 4], corners[(near + 3) % 4]) = near % 2 == 0 ? (up, along) : (along, up)
            new.kind = .box(corners, turn: turn)
        case .triangle(var corners):
            let near = Self.nearest(start, corners)
            corners[near] = CGPoint(x: corners[near].x + shift.dx, y: corners[near].y + shift.dy)
            for other in 1...2 {
                let end = Self.level(corners[near], from: corners[(near + other) % 3], 0.035)
                if end != corners[near] {
                    corners[near] = end
                    break
                }
            }
            new.kind = .triangle(corners)
        }
        return new
    }

    private static func nearest(_ point: CGPoint, _ corners: [CGPoint]) -> Int { corners.indices.min { far(corners[$0], point) < far(corners[$1], point) } ?? 0 }

    // MARK: Drawing it

    /// As an even line, as wide as the pen that drew it.
    func line(_ old: Line) -> Line { Line(points, old) }

    /// The points that hold the curve.
    private var points: [CGPoint] {
        switch kind {
        case .straight(let from, let to): return Self.side(from, to) + [to]
        case .round(let middle, let half, let turn):
            // The curve runs a little inside of its points, and a little beyond its beginning.
            let count = 72, step = 2 * .pi / Double(count), out = 6 / (4 + 2 * cos(step)), (c, s) = (cos(turn), sin(turn))
            let first = atan2(start.y - middle.y, start.x - middle.x) - turn
            return (0...count + 2).map { index in
                let angle = first + Double(index) * step, x = half.width * out * cos(angle), y = half.height * out * sin(angle)
                return CGPoint(x: middle.x + x * c - y * s, y: middle.y + x * s + y * c)
            }
        case .box(let corners, _), .triangle(let corners):
            var points: [CGPoint] = []
            for (index, corner) in corners.enumerated() {
                let next = corners[(index + 1) % corners.count]
                points += Self.side(corner, next)
                // With three points in one place the curve has a corner there.
                if index < corners.count - 1 { points += [Self.part(corner, next, 0.05), next] }
            }
            return points + [corners[0]]
        }
    }

    /// The points of a side without its end.
    private static func side(_ a: CGPoint, _ b: CGPoint) -> [CGPoint] {
        let count = max(Int(far(a, b) / 10), 1)
        return (0..<count).map { CGPoint(x: a.x + (b.x - a.x) * Double($0) / Double(count), y: a.y + (b.y - a.y) * Double($0) / Double(count)) }
    }

    /// Just before the end.
    private static func part(_ a: CGPoint, _ b: CGPoint, _ before: Double) -> CGPoint {
        let long = max(far(a, b), 1e-3)
        return CGPoint(x: b.x - (b.x - a.x) / long * before, y: b.y - (b.y - a.y) / long * before)
    }

    // MARK: How far

    private static func far(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(b.x - a.x, b.y - a.y) }

    /// From a point to the line between two others.
    private static func far(_ point: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let x = b.x - a.x, y = b.y - a.y, long = x * x + y * y, part = long == 0 ? 0 : min(max(((point.x - a.x) * x + (point.y - a.y) * y) / long, 0), 1)
        return hypot(point.x - a.x - part * x, point.y - a.y - part * y)
    }

    /// From a point to an outline.
    private static func far(_ point: CGPoint, _ corners: [CGPoint]) -> Double { corners.indices.map { far(point, corners[$0], corners[($0 + 1) % corners.count]) }.min() ?? 0 }
}
