import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// One moment of a touch, in the window.
struct Touched {
    let at: CGPoint
    let time: TimeInterval
    let force: CGFloat
    /// Under this number the force is told once more, when it is known for sure.
    let number: Int?
    let azimuth: CGFloat
    let altitude: CGFloat

    init(_ touch: UITouch) {
        at = touch.preciseLocation(in: nil)
        time = touch.timestamp
        force = touch.force
        number = touch.estimatedPropertiesExpectingUpdates.contains(.force) ? touch.estimationUpdateIndex?.intValue : nil
        azimuth = touch.azimuthAngle(in: nil)
        altitude = touch.altitudeAngle
    }
}

/// Goes along with the touch that writes, and takes nothing from anyone else.
final class Follower: UIGestureRecognizer {
    /// Whether it goes along with this one.
    var begins: (UITouch) -> Bool = { _ in false }
    var goes: ([Touched]) -> Void = { _ in }
    /// Told whether the touch came to its end by itself.
    var ends: (Bool) -> Void = { _ in }
    private var touch: UITouch?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if touch == nil, let one = touches.first, begins(one) {
            touch = one
            goes([Touched(one)])
        }
        for other in touches where other !== touch { ignore(other, for: event) }
        if touch == nil { state = .failed }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch, touches.contains(touch) { goes((event.coalescedTouches(for: touch) ?? [touch]).map(Touched.init)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { if let touch, touches.contains(touch) { finish(true) } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { if let touch, touches.contains(touch) { finish(false) } }

    private func finish(_ whole: Bool) {
        touch = nil
        ends(whole)
        state = .failed
    }

    override func reset() {
        super.reset()
        guard touch != nil else { return }
        touch = nil
        ends(false)
    }
}

/// What is written where something covers the page goes onto the page below it, out of sight. So the pen leaves a
/// trace over whatever is there, which fades.
final class Trace: UIView {
    private var lines: [CAShapeLayer] = []
    private var path = CGMutablePath()
    private var last: CGPoint?
    /// Makes the lines, once one of these places is reached: most of what is written is far from them.
    private var wait: (places: [CGRect], begin: () -> Void)?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// Begins a line. It is seen over these places, and everywhere if the page doesn't show it yet.
    func begin(_ color: UIColor, _ width: Double, over places: [CGRect], everywhere: Bool) {
        end()
        let places = places.map { convert($0, from: nil) }
        (path, last) = (CGMutablePath(), nil)
        wait = (places, { [weak self] in
            guard let self else { return }
            let over = CAShapeLayer(), mask = CAShapeLayer(), holes = CGMutablePath()
            holes.addRects(places)
            mask.path = holes
            over.mask = mask
            over.strokeColor = self.seen(color).cgColor
            self.lines = [over]
            if everywhere {
                let under = CAShapeLayer()
                under.strokeColor = color.cgColor
                self.lines.insert(under, at: 0)
            }
            for line in self.lines {
                (line.fillColor, line.lineWidth, line.lineCap, line.lineJoin) = (nil, width, .round, .round)
                self.layer.addSublayer(line)
            }
        })
    }

    /// Dark ink would be lost on a dark window.
    private func seen(_ color: UIColor) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard traitCollection.userInterfaceStyle == .dark, color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return color }
        return 0.3 * red + 0.59 * green + 0.11 * blue < 0.4 ? UIColor(red: red * 0.4 + 0.6, green: green * 0.4 + 0.6, blue: blue * 0.4 + 0.6, alpha: alpha) : color
    }

    func go(_ touches: [Touched]) {
        guard wait != nil || !lines.isEmpty else { return }
        for touch in touches {
            let here = convert(touch.at, from: nil)
            if let last { path.addQuadCurve(to: CGPoint(x: (last.x + here.x) / 2, y: (last.y + here.y) / 2), control: last) } else {
                path.move(to: here)
                path.addLine(to: here)
            }
            last = here
            if let ready = wait, ready.places.contains(where: { $0.contains(here) }) {
                wait = nil
                ready.begin()
            }
        }
        guard !lines.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for line in lines { line.path = path.copy() }
        CATransaction.commit()
    }

    /// The pen has left: the line stays for a moment, then it fades.
    func end() {
        let old = lines
        (lines, wait) = ([], nil)
        guard !old.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setCompletionBlock { for line in old { line.removeFromSuperlayer() } }
        for line in old {
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            (fade.values, fade.keyTimes, fade.duration) = ([1, 1, 0], [0, 0.35, 1], 1.4)
            line.opacity = 0
            line.add(fade, forKey: "fade")
        }
        CATransaction.commit()
    }
}

/// The trace, over everything else.
struct TraceCanvas: UIViewRepresentable {
    let desk: Desk
    func makeUIView(context: Context) -> Trace { desk.trace }
    func updateUIView(_ view: Trace, context: Context) {}
}

extension View {
    /// Says where this covers the page, for the trace of the pen.
    func covers(_ desk: Desk, _ name: String) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { desk.covers[name] = $0 }
            .onDisappear { desk.covers[name] = nil }
    }
}
