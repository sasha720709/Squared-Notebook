import SwiftUI

/// The laser pointer: a dot where the pen points, with a tail that goes out by itself. Nothing of it stays on the page.
final class Laser: UIView {
    /// As hex.
    nonisolated static let colors = ["FF2A2A", "18C74A", "2B7BFF", "B14CFF"]
    /// How long the tail can be seen.
    private static let stays = 1.4
    private static let size = 11.0

    private struct Spot {
        let at: CGPoint
        let time: TimeInterval
        /// The pen has touched down here, and nothing goes on from the last one.
        let first: Bool
    }

    private var way: [Spot] = []
    /// All of them end at the dot, and each begins a little closer to it than the one before. Where they lie over each
    /// other, the tail is brighter and wider.
    private let tail = (0..<8).map { _ in CAShapeLayer() }
    private let dot = CALayer(), glow = CAGradientLayer(), core = CALayer()
    private var link: CADisplayLink?
    private var touches = false

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        for (index, part) in tail.enumerated() {
            let near = Double(index) / Double(tail.count - 1)
            (part.fillColor, part.lineCap, part.lineJoin) = (nil, .round, .round)
            (part.lineWidth, part.opacity) = (1.5 + 5 * near, 0.35)
            layer.addSublayer(part)
        }
        glow.type = .radial
        (glow.startPoint, glow.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1))
        glow.frame = CGRect(x: -20, y: -20, width: 40, height: 40)
        core.frame = CGRect(x: -Self.size / 2, y: -Self.size / 2, width: Self.size, height: Self.size)
        core.cornerRadius = Self.size / 2
        for part in [glow, core] { dot.addSublayer(part) }
        dot.opacity = 0
        layer.addSublayer(dot)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// The pen has touched the page.
    func begin(_ touch: Touched, _ hex: String) {
        touches = true
        show(at: touch.at, hex)
        add([touch], first: true)
    }

    func go(_ touches: [Touched]) {
        guard self.touches else { return }
        add(touches, first: false)
    }

    /// The dot goes with the pen, and the tail a moment later.
    func end() {
        guard touches else { return }
        touches = false
        hide()
    }

    /// The pen points without touching: there is only the dot. Nil once it is gone.
    func hover(at point: CGPoint?, _ hex: String) {
        guard !touches else { return }
        if let point { show(at: point, hex) } else { hide() }
    }

    private func show(at point: CGPoint, _ hex: String) {
        let color = Ink.color(hex)
        still {
            for part in tail { part.strokeColor = color.cgColor }
            glow.colors = [color.withAlphaComponent(0.55), color.withAlphaComponent(0.2), color.withAlphaComponent(0)].map(\.cgColor)
            core.backgroundColor = color.cgColor
            dot.removeAllAnimations()
            (dot.position, dot.opacity) = (convert(point, from: nil), 1)
        }
    }

    private func hide() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        dot.opacity = 0
        CATransaction.commit()
    }

    private func add(_ touches: [Touched], first: Bool) {
        guard let last = touches.last else { return }
        for touch in touches {
            let here = convert(touch.at, from: nil)
            // Points right beside each other would only take time.
            if !first, let old = way.last, hypot(here.x - old.at.x, here.y - old.at.y) < 1.5 { continue }
            way.append(Spot(at: here, time: touch.time, first: first || way.isEmpty))
        }
        still { dot.position = convert(last.at, from: nil) }
        guard link == nil else { return }
        let new = CADisplayLink(target: self, selector: #selector(tick))
        new.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        new.add(to: .main, forMode: .common)
        link = new
    }

    /// The tail gets shorter from its end. What is written next to it begins anew.
    @objc private func tick() {
        let now = CACurrentMediaTime()
        way.removeSubrange(..<(way.firstIndex { now - $0.time < Self.stays } ?? way.count))
        still {
            for (index, part) in tail.enumerated() {
                let old = Self.stays * (1 - Double(index) / Double(tail.count))
                part.path = path(from: way.firstIndex { now - $0.time < old } ?? way.count)
            }
        }
        guard way.isEmpty else { return }
        link?.invalidate()
        link = nil
    }

    private func path(from start: Int) -> CGPath? {
        guard start < way.count else { return nil }
        let path = CGMutablePath()
        var last: CGPoint?
        for spot in way[start...] {
            if let last, !spot.first {
                path.addQuadCurve(to: CGPoint(x: (last.x + spot.at.x) / 2, y: (last.y + spot.at.y) / 2), control: last)
            } else {
                // Lifted there, the line before it goes to its very end.
                if let last { path.addLine(to: last) }
                path.move(to: spot.at)
                path.addLine(to: spot.at)
            }
            last = spot.at
        }
        if let last { path.addLine(to: touches ? dot.position : last) }
        return path
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

/// The laser pointer, over everything else.
struct LaserCanvas: UIViewRepresentable {
    let desk: Desk
    func makeUIView(context: Context) -> Laser { desk.laser }
    func updateUIView(_ view: Laser, context: Context) {}
}
