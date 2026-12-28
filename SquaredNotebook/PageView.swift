import PencilKit
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A canvas with its own undo, so undo never reaches into another page.
final class Canvas: PKCanvasView {
    let undo = UndoManager()
    override var undoManager: UndoManager? { undo }
}

/// One squared page under a PencilKit canvas, with a lasso.
final class PageView: UIView, PKCanvasViewDelegate, UIEditMenuInteractionDelegate {
    weak var strip: StripView?
    private(set) var id = UUID()
    let canvas = Canvas()

    private let paper = UIView()
    private let squares = CAShapeLayer()
    private let line = CAShapeLayer()
    private let loop = LoopGesture()
    private lazy var menu = UIEditMenuInteraction(delegate: self)
    private var fitted = CGSize.zero
    private var fit = 1.0
    private var quiet = false

    /// The circled strokes, by their place in the drawing.
    private struct Picked {
        var path: UIBezierPath
        var strokes: [Int]
    }

    /// The circled strokes while they are carried.
    private struct Lifted {
        let before: PKDrawing
        let image: UIImageView
        let box: CGRect
        var shift = CGPoint.zero
    }

    private var picked: Picked?
    private var lifted: Lifted?
    private var carrying = false
    private var hadPicked = false
    private var pastePoint = CGPoint.zero

    /// The whole drawing, also while a part of it is in the air.
    var drawing: PKDrawing { lifted?.before ?? canvas.drawing }

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        let lines = CGMutablePath(), page = Paper.size
        for x in stride(from: 20.0, to: page.width, by: 20) {
            lines.move(to: CGPoint(x: x, y: 0))
            lines.addLine(to: CGPoint(x: x, y: page.height))
        }
        for y in stride(from: 20.0, to: page.height, by: 20) {
            lines.move(to: CGPoint(x: 0, y: y))
            lines.addLine(to: CGPoint(x: page.width, y: y))
        }
        squares.path = lines
        squares.strokeColor = UIColor(red: 0.79, green: 0.85, blue: 0.93, alpha: 1).cgColor
        paper.backgroundColor = .white
        paper.isUserInteractionEnabled = false
        paper.layer.addSublayer(squares)

        line.fillColor = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 0.06).cgColor
        line.strokeColor = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1).cgColor
        line.lineCap = .round
        line.lineJoin = .round
        line.zPosition = 10

        canvas.delegate = self
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.alwaysBounceVertical = true
        canvas.alwaysBounceHorizontal = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.accessibilityIdentifier = "page"
        canvas.insertSubview(paper, at: 0)
        canvas.layer.addSublayer(line)
        addSubview(canvas)

        loop.isEnabled = false
        loop.accepts = { [weak self] touch in
            guard let self else { return false }
            // A finger may carry or tap what is circled; otherwise it scrolls.
            return touch.type == .pencil || self.strip?.fingers == true || self.holds(self.spot(touch.location(in: self.canvas)))
        }
        loop.addTarget(self, action: #selector(looped))
        canvas.addGestureRecognizer(loop)
        addInteraction(menu)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    func load(_ id: UUID, _ drawing: PKDrawing) {
        self.id = id
        set(drawing)
        canvas.undo.removeAllActions()
        canvas.zoomScale = fit
        settle()
        canvas.contentOffset = CGPoint(x: -canvas.contentInset.left, y: -canvas.contentInset.top)
    }

    /// Without a tool the page is only read.
    func use(_ tool: Tool?, color: UIColor) {
        let policy: PKCanvasViewDrawingPolicy = strip?.fingers == true ? .anyInput : .pencilOnly
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        switch tool {
        case .pen: canvas.tool = PKInkingTool(.pen, color: color)
        case .eraser: canvas.tool = PKEraserTool(.bitmap)
        case .lasso, nil: break
        }
        loop.isEnabled = tool == .lasso
        canvas.drawingGestureRecognizer.isEnabled = tool == .pen || tool == .eraser
        if tool != .lasso { deselect() }
    }

    /// Changes the ink without taking it for writing.
    private func set(_ drawing: PKDrawing) {
        quiet = true
        canvas.drawing = drawing
        DispatchQueue.main.async { self.quiet = false }
    }

    /// Changes the ink so that undo brings the old one back.
    private func put(_ new: PKDrawing, over old: PKDrawing) {
        canvas.undo.registerUndo(withTarget: self) { page in
            page.deselect()
            page.put(old, over: new)
        }
        set(new)
        strip?.desk?.changed(self)
    }

    // MARK: Size and zoom

    override func layoutSubviews() {
        super.layoutSubviews()
        canvas.frame = bounds
        guard bounds.size != fitted, bounds.width > 0, bounds.height > 0 else { return }
        let wasFit = fitted == .zero || abs(canvas.zoomScale - fit) < 0.01
        fitted = bounds.size
        fit = min(bounds.width / Paper.size.width, 1.5)
        canvas.minimumZoomScale = min(fit, (bounds.height - 24) / Paper.size.height)
        canvas.maximumZoomScale = 6
        if wasFit { canvas.zoomScale = fit }
        settle()
        if wasFit { canvas.contentOffset.x = -canvas.contentInset.left }
    }

    private func settle() {
        let zoom = canvas.zoomScale
        var size = CGSize(width: Paper.size.width * zoom, height: Paper.size.height * zoom)
        // Exactly as wide as the screen, or the page would catch the sideways swipe.
        if abs(size.width - bounds.width) < 1 { size.width = bounds.width }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        paper.frame = CGRect(origin: .zero, size: size)
        for layer in [squares, line] { layer.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom)) }
        squares.lineWidth = 0.8 / zoom
        line.lineWidth = 1.8 / zoom
        line.lineDashPattern = [NSNumber(value: 7 / zoom), NSNumber(value: 6 / zoom)]
        CATransaction.commit()
        canvas.contentSize = size
        let side = max(0, (bounds.width - size.width) / 2)
        canvas.contentInset = UIEdgeInsets(top: 12, left: side, bottom: 84, right: side)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { settle() }

    // MARK: Writing

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !quiet else { return }
        deselect()
        strip?.desk?.changed(self)
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        strip?.hold(true)
        window?.endEditing(true)
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) { strip?.hold(false) }

    // MARK: The lasso

    private func spot(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x / canvas.zoomScale, y: point.y / canvas.zoomScale)
    }

    private func holds(_ point: CGPoint) -> Bool { picked?.path.contains(point) ?? false }

    func deselect() {
        if let lifted {
            set(lifted.before)
            lifted.image.removeFromSuperview()
            self.lifted = nil
        }
        picked = nil
        line.removeAllAnimations()
        line.path = nil
        menu.dismissMenu()
    }

    @objc private func looped() {
        guard let first = loop.points.first, let last = loop.points.last else { return }
        let start = spot(first), end = spot(last)
        let still = loop.points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < 8 }
        switch loop.state {
        case .began:
            strip?.hold(true)
            window?.endEditing(true)
            hadPicked = picked != nil
            carrying = holds(start)
            if !carrying { deselect() }
        case .changed:
            if carrying {
                if lifted != nil || !still { carry(by: CGPoint(x: end.x - start.x, y: end.y - start.y)) }
            } else {
                line.path = trace().cgPath
            }
        case .ended:
            strip?.hold(false)
            if carrying {
                if lifted == nil { present("picked", at: end) } else { drop() }
            } else if still {
                line.path = nil
                if !hadPicked, !Desk.clip.isEmpty {
                    pastePoint = end
                    present("paste", at: end)
                }
            } else {
                let path = trace()
                path.close()
                select(path)
            }
        default:
            strip?.hold(false)
            deselect()
        }
    }

    private func trace() -> UIBezierPath {
        let path = UIBezierPath()
        for (index, point) in loop.points.map(spot).enumerated() {
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    /// Takes the strokes that are mostly inside, or, if there are none, those the loop touches.
    private func select(_ path: UIBezierPath) {
        let shape = path.cgPath, area = path.bounds
        let shares: [(Int, Double)] = canvas.drawing.strokes.enumerated().compactMap { index, stroke in
            guard stroke.renderBounds.intersects(area) else { return nil }
            let points: [CGPoint] = stroke.mask == nil
                ? stroke.path.map(\.location)
                : stroke.maskedPathRanges.flatMap { stroke.path.interpolatedPoints(in: $0, by: .distance(6)).map(\.location) }
            let inside = points.filter { shape.contains($0.applying(stroke.transform)) }.count
            return inside == 0 ? nil : (index, Double(inside) / Double(points.count))
        }
        let most = shares.filter { $0.1 >= 0.5 }
        let chosen = (most.isEmpty ? shares : most).map(\.0)
        if chosen.isEmpty { line.path = nil } else { pick(chosen, path) }
    }

    private func pick(_ strokes: [Int], _ path: UIBezierPath) {
        picked = Picked(path: path, strokes: strokes)
        line.path = path.cgPath
        let march = CABasicAnimation(keyPath: "lineDashPhase")
        march.fromValue = 0
        march.toValue = 13 / canvas.zoomScale
        march.duration = 0.7
        march.repeatCount = .infinity
        march.isRemovedOnCompletion = false
        line.add(march, forKey: "march")
    }

    private func carry(by shift: CGPoint) {
        guard let picked else { return }
        if lifted == nil {
            let before = canvas.drawing, all = before.strokes, taken = Set(picked.strokes)
            let part = PKDrawing(strokes: picked.strokes.map { all[$0] })
            let box = part.bounds.insetBy(dx: -4, dy: -4), zoom = canvas.zoomScale
            let sharp = min(zoom * traitCollection.displayScale, 4000 / max(box.width, box.height))
            let image = UIImageView(image: part.image(from: box, scale: sharp))
            image.frame = CGRect(x: box.minX * zoom, y: box.minY * zoom, width: box.width * zoom, height: box.height * zoom)
            image.layer.shadowOpacity = 0.25
            image.layer.shadowRadius = 5
            image.layer.shadowOffset = CGSize(width: 0, height: 3)
            canvas.addSubview(image)
            lifted = Lifted(before: before, image: image, box: box)
            set(PKDrawing(strokes: all.enumerated().filter { !taken.contains($0.offset) }.map(\.element)))
        }
        guard var lifted else { return }
        // It stays on the page.
        lifted.shift = Self.kept(lifted.box, shift)
        self.lifted = lifted
        let zoom = canvas.zoomScale
        lifted.image.transform = CGAffineTransform(translationX: lifted.shift.x * zoom, y: lifted.shift.y * zoom)
        var move = CGAffineTransform(translationX: lifted.shift.x, y: lifted.shift.y)
        line.path = picked.path.cgPath.copy(using: &move)
    }

    private static func kept(_ box: CGRect, _ shift: CGPoint) -> CGPoint {
        CGPoint(x: min(max(shift.x, min(0, -box.minX)), max(0, Paper.size.width - box.maxX)),
                y: min(max(shift.y, min(0, -box.minY)), max(0, Paper.size.height - box.maxY)))
    }

    private func drop() {
        guard let lifted, let picked else { return }
        let move = CGAffineTransform(translationX: lifted.shift.x, y: lifted.shift.y)
        var strokes = lifted.before.strokes
        for index in picked.strokes { strokes[index].transform = strokes[index].transform.concatenating(move) }
        self.lifted = nil
        put(PKDrawing(strokes: strokes), over: lifted.before)
        picked.path.apply(move)
        lifted.image.layer.shadowOpacity = 0
        // The canvas needs a moment to draw the ink in its new place.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { lifted.image.removeFromSuperview() }
    }

    // MARK: The menu

    private func present(_ name: String, at point: CGPoint) {
        let place = canvas.convert(CGPoint(x: point.x * canvas.zoomScale, y: point.y * canvas.zoomScale), to: self)
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: name as NSString, sourcePoint: place))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        if configuration.identifier as? String == "paste" {
            return UIMenu(children: [UIAction(title: "Paste") { [weak self] _ in self?.paste() }])
        }
        return UIMenu(children: [
            UIAction(title: "Ask Claude", image: UIImage(systemName: "sparkles")) { [weak self] _ in self?.ask() },
            UIAction(title: "Copy") { [weak self] _ in self?.copyPicked() },
            UIAction(title: "Cut") { [weak self] _ in
                self?.copyPicked()
                self?.erasePicked()
            },
            UIAction(title: "Delete", attributes: .destructive) { [weak self] _ in self?.erasePicked() },
        ])
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        guard configuration.identifier as? String == "picked", let box = picked?.path.bounds else {
            return CGRect(origin: configuration.sourcePoint, size: .zero)
        }
        let zoom = canvas.zoomScale
        let place = canvas.convert(CGRect(x: box.minX * zoom, y: box.minY * zoom, width: box.width * zoom, height: box.height * zoom), to: self)
        let seen = place.intersection(bounds)
        return seen.isNull ? CGRect(origin: configuration.sourcePoint, size: .zero) : seen
    }

    private func ask() {
        guard let picked else { return }
        let ink = picked.strokes.map { canvas.drawing.strokes[$0].renderBounds }.reduce(picked.path.bounds) { $0.union($1) }
        let part = ink.insetBy(dx: -14, dy: -14).intersection(CGRect(origin: .zero, size: Paper.size))
        if !part.isNull { strip?.desk?.ask(picked.path, around: part) }
    }

    private func copyPicked() {
        guard let picked else { return }
        let all = canvas.drawing.strokes
        Desk.clip = picked.strokes.map { all[$0] }
    }

    private func erasePicked() {
        guard let picked else { return }
        let old = canvas.drawing, taken = Set(picked.strokes)
        deselect()
        put(PKDrawing(strokes: old.strokes.enumerated().filter { !taken.contains($0.offset) }.map(\.element)), over: old)
    }

    private func paste() {
        let part = PKDrawing(strokes: Desk.clip), box = part.bounds, old = canvas.drawing
        let shift = Self.kept(box, CGPoint(x: pastePoint.x - box.midX, y: pastePoint.y - box.midY))
        let moved = part.transformed(using: CGAffineTransform(translationX: shift.x, y: shift.y))
        let first = old.strokes.count
        put(old.appending(moved), over: old)
        pick(Array(first..<first + moved.strokes.count), UIBezierPath(roundedRect: moved.bounds.insetBy(dx: -10, dy: -10), cornerRadius: 10))
    }
}

/// Follows one pen (or finger) from touch to lift.
final class LoopGesture: UIGestureRecognizer {
    var accepts: (UITouch) -> Bool = { _ in true }
    private(set) var points: [CGPoint] = []
    private var touch: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for new in touches {
            if touch == nil, accepts(new) {
                touch = new
                points = [new.location(in: view)]
                state = .began
            } else {
                ignore(new, for: event)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        points.append(touch.location(in: view))
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch, touches.contains(touch) { state = .ended }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }

    override func reset() { touch = nil }
}
