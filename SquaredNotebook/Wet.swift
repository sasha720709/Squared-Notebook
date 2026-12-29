import PencilKit
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Follows the Pencil from touch to lift, with all it says about each moment, and with what it says a little later.
final class PenGesture: UIGestureRecognizer {
    var begins: (Touched) -> Void = { _ in }
    /// Where it went, and where it will probably be once that is seen.
    var goes: ([Touched], [CGPoint]) -> Void = { _, _ in }
    /// How hard it was pressed at an earlier moment.
    var learns: (Double, Int) -> Void = { _, _ in }
    /// Where it was lifted; nil if the touch was taken away.
    var ends: (Touched?) -> Void = { _ in }
    var accepts: (UITouch) -> Bool = { _ in true }
    private var touch: UITouch?
    /// It only looks on while another one writes: it never takes the touch for itself.
    private let quiet: Bool

    init(quiet: Bool = false) {
        self.quiet = quiet
        super.init(target: nil, action: nil)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        if quiet { (cancelsTouchesInView, delaysTouchesEnded) = (false, false) }
    }

    /// A hand that already moves the page doesn't keep the pen from writing.
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { !quiet && super.canPrevent(other) }

    private func say(_ new: UIGestureRecognizer.State) {
        if !quiet { state = new } else if new == .ended || new == .cancelled { state = .failed }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for new in touches {
            guard touch == nil, accepts(new) else {
                ignore(new, for: event)
                // Two fingers move the page.
                if quiet, touch != nil { stop() }
                continue
            }
            touch = new
            say(.began)
            begins(Touched(new))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        // About as far ahead as it takes until the line is on the screen. Further on, it is only guessing.
        let ahead = 1.5 / Double(view?.window?.screen.maximumFramesPerSecond ?? 60)
        let next = (event.predictedTouches(for: touch) ?? []).filter { $0.timestamp - touch.timestamp <= ahead }.map { $0.preciseLocation(in: nil) }
        goes((event.coalescedTouches(for: touch) ?? [touch]).map(Touched.init), next)
        say(.changed)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        let last = (event.coalescedTouches(for: touch) ?? [touch]).map(Touched.init)
        self.touch = nil
        goes(last.dropLast(), [])
        ends(last.last)
        say(.ended)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch, touches.contains(touch) { stop() }
    }

    private func stop() {
        touch = nil
        ends(nil)
        say(.cancelled)
    }

    override func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {
        for touch in touches {
            if let number = touch.estimationUpdateIndex?.intValue, !touch.estimatedPropertiesExpectingUpdates.contains(.force) { learns(touch.force, number) }
        }
    }

    override func reset() {
        super.reset()
        guard touch != nil else { return }
        touch = nil
        ends(nil)
    }
}

extension Line {
    /// Looks at two lines that PencilKit draws, once for every version of the system, so that a line is as wide on the
    /// canvas as it was under the pen.
    @MainActor static func measure() {
        let key = "pen.made", system = ProcessInfo.processInfo.operatingSystemVersionString
        if let kept = UserDefaults.standard.dictionary(forKey: key), kept["system"] as? String == system, let times = kept["times"] as? Double, let more = kept["more"] as? Double {
            return made = (times, more)
        }
        Task {
            let wide = await Studio.make { (thick(4), thick(8)) }
            let times = ((wide.1 - wide.0) / 4 * 50).rounded() / 50, more = ((wide.0 - 4 * times) * 20).rounded() / 20
            // Further away than this, nothing was drawn at all.
            guard (0.5...4).contains(times), abs(more) < 10 else { return }
            made = (times, more)
            UserDefaults.standard.set(["system": system, "times": times, "more": more], forKey: key)
        }
    }

    /// How thick a line of points of this size is.
    private static func thick(_ size: Double) -> Double {
        let points = (0...20).map { PKStrokePoint(location: CGPoint(x: 20 + 2 * Double($0), y: 40), timeOffset: 0, size: CGSize(width: size, height: size), opacity: 1, force: 1, azimuth: 0, altitude: 1) }
        let line = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
        guard let picture = PKDrawing(strokes: [line]).image(from: CGRect(x: 30, y: 20, width: 20, height: 40), scale: 4).cgImage else { return 0 }
        let wide = picture.width, high = picture.height
        let context = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
        guard let bytes = context?.data?.assumingMemoryBound(to: UInt8.self) else { return 0 }
        return stride(from: 3, to: wide * high * 4, by: 4).reduce(0.0) { $0 + Double(bytes[$1]) } / 255 / Double(wide * wide) * 20
    }
}

/// What the points of a line are like that the canvas has written: the lines that the app lays beside them are the same.
struct Tip {
    private let kept: [Double]
    private static func key(_ type: PKInkingTool.InkType) -> String { "tip." + type.rawValue }
    private static var known: [String: [Double]] = [:]

    /// Looks at a line that was just written with this tool.
    static func learn(_ stroke: PKStroke, _ tool: PKInkingTool) {
        let path = stroke.path, key = key(tool.inkType)
        guard stroke.ink.inkType == tool.inkType, path.count > 4, tool.width > 0 else { return }
        let point = path[path.count / 2], new = [tool.width, point.size.width, point.size.height, point.opacity, point.force, point.azimuth, point.altitude].map { Double($0) }
        if known[key] == nil { UserDefaults.standard.set(new, forKey: key) }
        known[key] = new
    }

    init(_ tool: PKInkingTool, _ touch: Touched) {
        let key = Self.key(tool.inkType), wide = Double(tool.width)
        if let old = Self.known[key] ?? UserDefaults.standard.array(forKey: key) as? [Double], old.count == 7, old[0] > 0 {
            kept = [wide, old[1] * wide / old[0], old[2] * wide / old[0]] + old[3...]
        } else {
            kept = [wide, wide, wide, 1, 1, touch.azimuth, touch.altitude]
        }
    }

    func point(at place: CGPoint, _ time: TimeInterval) -> PKStrokePoint {
        PKStrokePoint(location: place, timeOffset: time, size: CGSize(width: kept[1], height: kept[2]), opacity: kept[3], force: kept[4], azimuth: kept[5], altitude: kept[6])
    }

    func stroke(_ points: [CGPoint], _ ink: PKInk) -> PKStroke {
        PKStroke(ink: ink, path: PKStrokePath(controlPoints: points.enumerated().map { point(at: $1, Double($0) / 100) }, creationDate: .now))
    }
}

/// A line that the app draws itself, from its first moment on just as the canvas will show it.
final class Wet {
    let layer = CALayer()
    let ink: PKInk
    private(set) var line: Line
    private let tip = CAShapeLayer()
    /// Where the pen will probably be next. Once it has left, the line ends where it ends.
    private var next: [CGPoint] = []
    private var over = false
    /// How many parts of the line are drawn for good. Only what comes after them is drawn again and again.
    private var done = 0
    private var whole = false
    private static let piece = 32

    init(_ line: Line, _ ink: PKInk) {
        (self.line, self.ink) = (line, ink)
        tip.fillColor = ink.color.cgColor
        layer.addSublayer(tip)
    }

    /// The same for the canvas.
    @MainActor var stroke: PKStroke { line.stroke(ink) }

    func add(_ moments: [Line.Moment], next: [CGPoint] = []) {
        for moment in moments { line.add(moment) }
        if let last = moments.last { line.hurry(last.time) }
        self.next = next
        draw()
    }

    /// Returns whether it was a moment of this line.
    func learn(_ force: Double, _ number: Int) -> Bool {
        guard line.learn(force, for: number) else { return false }
        draw()
        return true
    }

    /// The pen has left.
    func end(_ last: Line.Moment? = nil) {
        line.end(last)
        (over, next) = (true, [])
        if line.nodes.count < done { again() } else { draw() }
    }

    /// Another line in its place, all in one piece, because it goes on changing.
    func become(_ line: Line) {
        self.line = line
        (over, whole) = (true, true)
        again()
    }

    /// Nothing more is waited for, and a pen that doesn't feel the hand leaves an even line.
    func settle() {
        line.hurry(.infinity)
        if line.numb { line.flatten() }
    }

    private func again() {
        (next, done) = ([], 0)
        for old in layer.sublayers ?? [] where old !== tip { old.removeFromSuperlayer() }
        draw()
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while !whole, line.settled - done >= Self.piece {
            let piece = CAShapeLayer()
            piece.fillColor = tip.fillColor
            piece.path = line.outline(done..<done + Self.piece)
            layer.insertSublayer(piece, below: tip)
            done += Self.piece
        }
        let on = over ? [] : [line.pen] + next
        tip.path = line.outline(done..<line.nodes.count + on.count, beyond: on)
        CATransaction.commit()
    }
}

/// While the pen writes, the screen is drawn as often and as soon as it can be. Each window has one link for that, made
/// once. It is only changed between touches: with one on, touches can come in the middle of an update of the screen, and
/// a second one that was made there, for the next page, stopped the app (seen on iPadOS 27.2).
@MainActor enum Rush {
    private struct Link {
        weak var scene: UIWindowScene?
        let link: UIUpdateLink
    }

    private static var links: [Link] = []
    /// The page that is written on.
    private static weak var page: UIView?

    static func on(_ view: UIView) {
        guard let scene = view.window?.windowScene else { return }
        page = view
        DispatchQueue.main.async { if page === view { set(true, scene) } }
    }

    static func off(_ view: UIView) {
        guard page === view else { return }
        page = nil
        let scene = view.window?.windowScene
        DispatchQueue.main.async { if page == nil { set(false, scene) } }
    }

    private static func set(_ on: Bool, _ scene: UIWindowScene?) {
        links.removeAll { $0.scene == nil }
        // Without its window a page can't say which one it was in: then all of them rest.
        guard on, let scene else { return links.forEach { if $0.link.isEnabled { $0.link.isEnabled = false } } }
        let link = links.first { $0.scene === scene }?.link ?? {
            let new = UIUpdateLink(windowScene: scene)
            new.requiresContinuousUpdates = true
            new.wantsLowLatencyEventDispatch = true
            new.wantsImmediatePresentation = true
            new.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            links.append(Link(scene: scene, link: new))
            return new
        }()
        if !link.isEnabled { link.isEnabled = true }
    }
}
