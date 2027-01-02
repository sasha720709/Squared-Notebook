import CoreGraphics
import PencilKit

/// A line on its way from the touches of the pen to a stroke of the canvas: made smooth, and as wide as the hand
/// presses. While it is written it is drawn from here, and the canvas gets the very same line afterwards.
struct Line {
    /// What the pen says at one moment, on the page.
    struct Moment {
        var at: CGPoint
        var time: TimeInterval
        /// Only a guess, if it is told under the number a little later.
        var force: Double
        var number: Int?
        var azimuth = 0.0
        var altitude = 1.0
    }

    /// How the pen answers to the hand.
    struct Feel {
        var wide: Double
        /// From nothing at 0 to very much at 1.
        var much: Double
        /// How hard this hand usually presses: there the line is as wide as it was chosen.
        var usual: Double
        /// How wide the nib is for its length, where that doesn't depend on how much it feels.
        var flat: Double?

        /// A thin line changes more than a thick one.
        func wide(_ force: Double) -> Double {
            guard much > 0 else { return wide }
            let part = pow(max(force, 0.01) / usual, much * (1 + 2.4 / wide))
            return wide * min(max(part, max(1 - 1.3 * much, 0.2)), 1 + 4 * much)
        }

        /// The nib is a little longer than wide, like that of a fountain pen: along itself it writes a thin line, and
        /// across a thick one. On the whole the line stays as wide as it is. The way is 1 along the nib and -1 across.
        func nib(_ way: Double) -> Double {
            guard flat != nil || much > 0 else { return 1 }
            let flat = flat ?? max(1 - 0.8 * much, 0.28), long = 2 / (3 * (1 + flat) - ((3 + flat) * (1 + 3 * flat)).squareRoot())
            return long * ((1 + flat * flat - (1 - flat * flat) * way) / 2).squareRoot()
        }
    }

    /// One of the points that hold the curve, and how wide the line is there.
    struct Node {
        var at: CGPoint
        var time: TimeInterval
        var force: Double?
        var guess: Double
        /// The hand, without its trembling.
        var level = 0.0
        /// What the nib makes of it.
        var nib = 1.0
        var wide = 0.0
        var azimuth: Double
        var altitude: Double
    }

    private(set) var feel: Feel
    /// How large the page is on the screen: what trembles there is to be made smooth.
    let zoom: Double
    /// To which side the pen leans.
    private(set) var lean: Double
    let began = Date.now
    private(set) var nodes: [Node] = []
    /// What the pen will still say about the force, and at which point.
    private var waits: [Int: Int] = [:]
    /// Where the pen is and how fast, and the same made smooth.
    private(set) var pen = CGPoint.zero
    private var time = 0.0
    private var speed = 0.0
    private var soft = CGPoint.zero
    /// The way it goes, seen from the nib, without small turns.
    private var way: Double?

    /// It was made from points and not by a hand.
    private(set) var exact = false

    /// The lean is that of the last line. One from a pen that stands upright says nothing.
    init(_ feel: Feel, zoom: Double, lean: Double) { (self.feel, self.zoom, self.lean) = (feel, zoom, lean) }

    /// An even line through other points in place of an old one.
    init(_ points: [CGPoint], _ old: Line) {
        self.init(Feel(wide: old.feel.wide, much: 0, usual: old.feel.usual), zoom: old.zoom, lean: old.lean)
        exact = true
        nodes = points.enumerated().map { index, point in
            Node(at: point, time: 0.01 * Double(index), force: feel.usual, guess: feel.usual, level: feel.usual, wide: feel.wide, azimuth: old.lean, altitude: 1)
        }
    }

    // MARK: Taking in what the pen says

    mutating func add(_ moment: Moment) {
        defer { (pen, time) = (moment.at, moment.time) }
        guard let last = nodes.last else {
            soft = moment.at
            if moment.altitude < 1.3 { lean = moment.azimuth }
            return put(moment, at: soft)
        }
        let step = min(max(moment.time - time, 0.001), 0.05), way = hypot(moment.at.x - pen.x, moment.at.y - pen.y) * zoom / step
        speed += (way - speed) * (1 - exp(-step / 0.02))
        // A slow hand trembles, and a fast one doesn't: the faster it is, the closer the line stays to it.
        let near = 1 - exp(-step * 2 * .pi * (14 + 0.22 * speed))
        soft.x += (moment.at.x - soft.x) * near
        soft.y += (moment.at.y - soft.y) * near
        if hypot(soft.x - last.at.x, soft.y - last.at.y) * zoom >= 0.8 { return put(moment, at: soft) }
        // It stays where it is: only what is pressed there can still become more.
        if let number = moment.number { waits[number] = nodes.count - 1 } else { press(moment.force, at: nodes.count - 1) }
    }

    private mutating func put(_ moment: Moment, at place: CGPoint) {
        var node = Node(at: place, time: moment.time, force: moment.number == nil ? moment.force : nil, guess: moment.force, azimuth: moment.azimuth, altitude: moment.altitude)
        if let last = nodes.last {
            let step = CGVector(dx: place.x - last.at.x, dy: place.y - last.at.y), long = hypot(step.dx, step.dy) * zoom
            let new = cos(2 * (atan2(step.dy, step.dx) - lean))
            way = way.map { $0 + (new - $0) * (1 - exp(-long / 3)) } ?? new
            node.nib = feel.nib(way ?? 0)
            // Where the first point is going is known only now.
            if nodes.count == 1 { nodes[0].nib = node.nib }
        }
        nodes.append(node)
        if let number = moment.number { waits[number] = nodes.count - 1 }
        press(from: nodes.count == 2 ? 0 : nodes.count - 1)
    }

    /// The force of an earlier moment is known now. Returns whether it was one of this line.
    @discardableResult mutating func learn(_ force: Double, for number: Int) -> Bool {
        guard let index = waits.removeValue(forKey: number) else { return false }
        press(force, at: index)
        return true
    }

    /// What the pen doesn't say in time stays as it was guessed.
    mutating func hurry(_ now: TimeInterval) {
        for (number, index) in waits where now - nodes[index].time > 0.1 {
            waits[number] = nil
            if nodes[index].force == nil { press(nodes[index].guess, at: index) }
        }
    }

    private mutating func press(_ force: Double, at index: Int) {
        nodes[index].force = max(nodes[index].force ?? 0, force)
        press(from: index)
    }

    /// Works out how wide the line is from one point on. As long as nothing is known, the hand stays as it was.
    private mutating func press(from start: Int) {
        var level = start > 0 ? nodes[start - 1].level : nodes[0].force ?? 0.35 * feel.usual
        for index in start..<nodes.count {
            if index > 0, let force = nodes[index].force { level += (force - level) * (1 - exp((nodes[index - 1].time - nodes[index].time) / 0.012)) }
            (nodes[index].level, nodes[index].wide) = (level, max(feel.wide(level) * nodes[index].nib, 0.5))
        }
    }

    /// The pen has left: the line goes to where it was last. What didn't get anywhere is a dot, which can always be seen.
    /// How hard the pen was pressed as it was lifted says nothing.
    mutating func end(_ moment: Moment? = nil) {
        if let moment { (pen, time) = (moment.at, moment.time) }
        guard let first = nodes.first, let last = nodes.last else { return }
        if (nodes.map(\.at) + [pen]).allSatisfy({ hypot($0.x - first.at.x, $0.y - first.at.y) < 1.2 }) {
            var dot = first
            dot.wide = max(nodes.map { feel.wide($0.level) }.max() ?? 0, 1.2 * feel.wide)
            // PencilKit shows nothing of points in the very same place.
            nodes = (0..<3).map { step in
                var node = dot
                (node.at.x, node.time) = (dot.at.x + 0.05 * Double(step), dot.time + 0.01 * Double(step))
                return node
            }
            waits = [:]
        } else if hypot(pen.x - last.at.x, pen.y - last.at.y) * zoom > 0.3 {
            var end = last
            (end.at, end.time, end.force) = (pen, max(time, last.time + 0.001), nil)
            nodes.append(end)
        }
    }

    /// The same line from a pen that can't tell how hard it is pressed. A long nib still makes its difference.
    mutating func flatten() {
        feel.much = 0
        for index in nodes.indices { nodes[index].wide = feel.wide * (feel.flat == nil ? 1 : nodes[index].nib) }
    }

    /// How long it took to write.
    var long: TimeInterval { (nodes.last?.time ?? 0) - (nodes.first?.time ?? 0) }

    /// How hard the hand pressed on the whole. Its beginning and its end say little.
    var hand: Double? {
        let forces = nodes.compactMap(\.force).sorted()
        guard forces.count > 5, forces[forces.count - 1] - forces[0] > 0.03 else { return nil }
        return forces[forces.count * 6 / 10]
    }

    /// Long enough to be sure, and yet the force never changed: this pen doesn't feel it.
    var numb: Bool { nodes.count > 20 && long > 0.15 && hand == nil }

    // MARK: Drawing it

    /// How many parts of the curve will stay as they are: one part goes from each point to the next.
    var settled: Int { max(min(nodes.count - 3, (waits.values.min() ?? .max) - 1), 0) }

    /// The outline of some parts of the curve, with round ends. Beyond the last point it can go on to where the pen is
    /// now and where it will be next.
    func outline(_ parts: Range<Int>, beyond: [CGPoint] = []) -> CGPath {
        guard let last = nodes.last else { return CGMutablePath() }
        let count = nodes.count + beyond.count
        func at(_ index: Int) -> CGPoint { index < nodes.count ? nodes[index].at : beyond[index - nodes.count] }
        func wide(_ index: Int) -> Double { index < nodes.count ? nodes[index].wide : last.wide }
        /// Before the first point and after the last one the curve is held by their mirror images, as PencilKit does it.
        func hold(_ index: Int) -> CGPoint {
            if count == 1 { return at(0) }
            if index < 0 { return CGPoint(x: 2 * at(0).x - at(1).x, y: 2 * at(0).y - at(1).y) }
            if index >= count { return CGPoint(x: 2 * at(count - 1).x - at(count - 2).x, y: 2 * at(count - 1).y - at(count - 2).y) }
            return at(index)
        }
        var spots: [(at: CGPoint, half: Double)] = []
        for part in parts where part < count - 1 {
            let (a, b, c, d) = (hold(part - 1), hold(part), hold(part + 1), hold(part + 2))
            let steps = min(max(Int((hypot(c.x - b.x, c.y - b.y) * zoom / 1.6).rounded(.up)), 1), 12)
            for step in (spots.isEmpty ? 0 : 1)...steps {
                let u = Double(step) / Double(steps), v = 1 - u
                let (p, q, r, s) = (v * v * v / 6, (3 * u * u * u - 6 * u * u + 4) / 6, (3 * v * v * v - 6 * v * v + 4) / 6, u * u * u / 6)
                spots.append((CGPoint(x: p * a.x + q * b.x + r * c.x + s * d.x, y: p * a.y + q * b.y + r * c.y + s * d.y), (wide(part) * v + wide(part + 1) * u) / 2))
            }
        }
        if spots.isEmpty { spots = [(at(min(parts.lowerBound, count - 1)), wide(min(parts.lowerBound, count - 1)) / 2)] }
        return Self.outline(spots)
    }

    /// The same for any line that goes through these places and is half so thick at each of them.
    static func outline(_ spots: [(at: CGPoint, half: Double)]) -> CGPath {
        let path = CGMutablePath()
        guard !spots.isEmpty else { return path }
        func circle(_ spot: (at: CGPoint, half: Double)) {
            path.move(to: CGPoint(x: spot.at.x + spot.half, y: spot.at.y))
            path.addArc(center: spot.at, radius: spot.half, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
            path.closeSubpath()
        }
        circle(spots[0])
        var before: CGVector?
        for (a, b) in zip(spots, spots.dropFirst()) {
            let long = hypot(b.at.x - a.at.x, b.at.y - a.at.y)
            // Where it gets much wider within a short way, the wide end reaches back over the narrow one.
            if abs(b.half - a.half) > 0.15 * long { circle(a.half > b.half ? a : b) }
            guard long > 1e-4 else { continue }
            let way = CGVector(dx: (b.at.x - a.at.x) / long, dy: (b.at.y - a.at.y) / long)
            func side(_ spot: (at: CGPoint, half: Double), _ way: CGVector, _ sign: Double) -> CGPoint { CGPoint(x: spot.at.x - sign * way.dy * spot.half, y: spot.at.y + sign * way.dx * spot.half) }
            if let before {
                let turn = before.dx * way.dy - before.dy * way.dx, along = before.dx * way.dx + before.dy * way.dy
                // All pieces go around in the same direction, or they would cut holes into each other.
                if along < 0.9 { circle(a) } else if turn > 0 {
                    path.addLines(between: [a.at, side(a, before, -1), side(a, way, -1)])
                    path.closeSubpath()
                } else if turn < 0 {
                    path.addLines(between: [a.at, side(a, way, 1), side(a, before, 1)])
                    path.closeSubpath()
                }
            }
            path.addLines(between: [side(a, way, -1), side(b, way, -1), side(b, way, 1), side(a, way, 1)])
            path.closeSubpath()
            before = way
        }
        if spots.count > 1 { circle(spots[spots.count - 1]) }
        return path
    }

    // MARK: Handing it over

    /// PencilKit draws a point as wide as so many times its size, and so much more: twice and four less on macOS 26.
    @MainActor static var made = (times: 2.0, more: -4.0)

    @MainActor static func size(_ wide: Double) -> CGSize {
        let size = (wide - made.more) / made.times
        return CGSize(width: size, height: size)
    }

    /// The same line for the canvas.
    @MainActor func stroke(_ ink: PKInk) -> PKStroke {
        let first = nodes.first?.time ?? 0
        let points = nodes.map { PKStrokePoint(location: $0.at, timeOffset: $0.time - first, size: Self.size($0.wide), opacity: 1, force: $0.level, azimuth: $0.azimuth, altitude: $0.altitude) }
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: began))
    }
}
