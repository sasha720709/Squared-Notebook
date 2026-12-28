import Observation
import PencilKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// What a question is about.
struct Circled {
    /// The whole page, with the circle in red.
    let page: Data
    /// The circled part from close by; nil when it is the whole page.
    let part: Data?
}

/// The open notebook: which page shows, saving, and asking.
@MainActor @Observable
final class Desk {
    private(set) var at = 0
    private(set) var count = 1
    private(set) var asking = false
    var panel = false
    var circled: Circled? { didSet { if circled == nil { view.ring(nil) } } }
    var trouble: String?
    /// The pen palette is on the screen, floating over the bottom.
    fileprivate(set) var palette = false

    @ObservationIgnored lazy var view: DeskView = {
        let view = DeskView()
        view.desk = self
        return view
    }()
    @ObservationIgnored private var book: Notebook?
    @ObservationIgnored private weak var store: Store?
    @ObservationIgnored private var pending: Task<Void, Never>?

    func open(_ notebook: Notebook, in store: Store) {
        guard book == nil else { return }
        self.store = store
        book = notebook
        show(notebook.open)
    }

    func show(_ index: Int) {
        flush()
        guard var book else { return }
        at = min(max(index, 0), book.pages.count - 1)
        count = book.pages.count
        circled = nil
        view.load(Disk.drawing(book.id, book.pages[at]))
        book.open = at
        keep(book)
    }

    /// The next page; past the last one, a new page, unless this one is still empty.
    func next() {
        guard var book else { return }
        if at == book.pages.count - 1 {
            guard !view.canvas.drawing.strokes.isEmpty else { return }
            book.pages.append(UUID())
            self.book = book
        }
        show(at + 1)
    }

    func previous() { if at > 0 { show(at - 1) } }

    func insert() {
        guard var book else { return }
        book.pages.insert(UUID(), at: at + 1)
        self.book = book
        show(at + 1)
    }

    func removePage() {
        flush()
        guard var book else { return }
        let file = Disk.ink(book.id, book.pages.remove(at: at))
        if book.pages.isEmpty { book.pages = [UUID()] }
        self.book = book
        show(at)
        Disk.queue.async { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: Saving

    func changed() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { self?.save() }
        }
    }

    /// Saves now and waits until it is on the disk.
    func flush() {
        if pending != nil {
            pending?.cancel()
            save()
        }
        Disk.queue.sync {}
    }

    private func save() {
        pending = nil
        guard var book else { return }
        let drawing = view.canvas.drawing, file = Disk.ink(book.id, book.pages[at])
        Disk.queue.async { [weak self] in
            do {
                try Disk.write(drawing.dataRepresentation(), to: file)
            } catch {
                let text = error.localizedDescription
                Task { @MainActor in self?.trouble = text }
            }
        }
        book.changed = .now
        keep(book)
    }

    private func keep(_ book: Notebook) {
        var book = book
        // The name can change on the shelf.
        if let name = store?[book.id]?.name { book.name = name }
        self.book = book
        store?.put(book)
    }

    // MARK: Asking

    func ask(_ on: Bool) {
        asking = on
        if on { circled = nil }
        view.ask(on)
    }

    func looped(_ path: UIBezierPath, around part: CGRect?) {
        ask(false)
        circled = Circled(page: picture(ring: part == nil ? nil : path), part: part.map(closeUp))
        panel = true
    }

    /// The page as Claude sees it.
    func picture(ring: UIBezierPath? = nil) -> Data {
        let scale = 1.6, whole = CGRect(origin: .zero, size: DeskView.page)
        let ink = view.canvas.drawing.image(from: whole, scale: scale)
        return Self.render(CGSize(width: whole.width * scale, height: whole.height * scale)) { context in
            context.scaleBy(x: scale, y: scale)
            ink.draw(in: whole)
            guard let ring else { return }
            UIColor.systemRed.setStroke()
            ring.lineWidth = 3
            ring.stroke()
        }
    }

    private func closeUp(_ part: CGRect) -> Data {
        let scale = min(3, 1500 / max(part.width, part.height))
        let ink = view.canvas.drawing.image(from: part, scale: scale)
        let size = CGSize(width: part.width * scale, height: part.height * scale)
        return Self.render(size) { _ in ink.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// A JPEG on white paper.
    static func render(_ size: CGSize, _ draw: (CGContext) -> Void) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(context.cgContext)
        }
    }
}

struct DeskCanvas: UIViewRepresentable {
    let desk: Desk
    func makeUIView(context: Context) -> DeskView { desk.view }
    func updateUIView(_ view: DeskView, context: Context) {}
}

/// One squared A4 page under a PencilKit canvas.
final class DeskView: UIView, PKCanvasViewDelegate, PKToolPickerObserver {
    /// A4 at 4 points to the millimetre, so a 5 mm square is 20 points.
    nonisolated static let page = CGSize(width: 840, height: 1188)

    weak var desk: Desk?
    let canvas = PKCanvasView()
    private let paper = UIView()
    private let squares = CAShapeLayer()
    private let circle = CAShapeLayer()
    private let picker = PKToolPicker()
    private let loop = LoopGesture()
    private var fitted = CGSize.zero
    private var fit = 1.0
    private var loading = false

    init() {
        super.init(frame: .zero)
        let lines = CGMutablePath(), page = Self.page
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

        circle.fillColor = UIColor.systemRed.withAlphaComponent(0.05).cgColor
        circle.strokeColor = UIColor.systemRed.cgColor
        circle.lineCap = .round
        circle.lineJoin = .round
        circle.zPosition = 10

        canvas.delegate = self
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .default
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.alwaysBounceVertical = true
        canvas.showsHorizontalScrollIndicator = false
        canvas.accessibilityIdentifier = "page"
        canvas.insertSubview(paper, at: 0)
        canvas.layer.addSublayer(circle)
        addSubview(canvas)

        loop.isEnabled = false
        loop.addTarget(self, action: #selector(looped))
        canvas.addGestureRecognizer(loop)

        picker.stateAutosaveName = "pens"
        picker.addObserver(canvas)
        picker.addObserver(self)
        picker.setVisible(true, forFirstResponder: canvas)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { canvas.becomeFirstResponder() }
    }

    func toolPickerVisibilityDidChange(_ toolPicker: PKToolPicker) {
        DispatchQueue.main.async { self.desk?.palette = toolPicker.isVisible }
    }

    func load(_ drawing: PKDrawing) {
        loading = true
        canvas.drawing = drawing
        canvas.undoManager?.removeAllActions()
        canvas.setContentOffset(CGPoint(x: canvas.contentOffset.x, y: -canvas.contentInset.top), animated: false)
        DispatchQueue.main.async { self.loading = false }
    }

    // MARK: Size and zoom

    override func layoutSubviews() {
        super.layoutSubviews()
        canvas.frame = bounds
        guard bounds.size != fitted, bounds.width > 0, bounds.height > 0 else { return }
        let wasFit = fitted == .zero || abs(canvas.zoomScale - fit) < 0.01
        fitted = bounds.size
        fit = min(bounds.width / Self.page.width, 1.5)
        canvas.minimumZoomScale = min(fit, (bounds.height - 24) / Self.page.height)
        canvas.maximumZoomScale = 6
        if wasFit { canvas.zoomScale = fit }
        settle()
        if wasFit { canvas.contentOffset.x = -canvas.contentInset.left }
    }

    private func settle() {
        let zoom = canvas.zoomScale
        let size = CGSize(width: Self.page.width * zoom, height: Self.page.height * zoom)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        paper.frame = CGRect(origin: .zero, size: size)
        for layer in [squares, circle] { layer.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom)) }
        squares.lineWidth = 0.8 / zoom
        circle.lineWidth = 2.5 / zoom
        CATransaction.commit()
        canvas.contentSize = size
        let side = max(0, (bounds.width - size.width) / 2)
        canvas.contentInset = UIEdgeInsets(top: 12, left: side, bottom: 130, right: side)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { settle() }

    /// Pulling past the end of a page turns it.
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) {
        let top = scrollView.contentOffset.y + scrollView.contentInset.top
        let end = max(0, scrollView.contentSize.height + scrollView.contentInset.top + scrollView.contentInset.bottom - scrollView.bounds.height)
        if top > end + 80 { desk?.next() } else if top < -80 { desk?.previous() }
    }

    // MARK: Writing

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { if !loading { desk?.changed() } }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        // Closes the keyboard and brings the pens back after typing a question.
        if !canvas.isFirstResponder { canvas.becomeFirstResponder() }
    }

    // MARK: Circling

    /// While asking, the pen circles instead of writing and fingers still scroll.
    func ask(_ on: Bool) {
        let penOnly = UIPencilInteraction.prefersPencilOnlyDrawing
        loop.allowedTouchTypes = (penOnly ? [.pencil] : [.pencil, .direct]).map { (type: UITouch.TouchType) in NSNumber(value: type.rawValue) }
        loop.isEnabled = on
        canvas.drawingGestureRecognizer.isEnabled = !on
    }

    func ring(_ path: UIBezierPath?) { circle.path = path?.cgPath }

    @objc private func looped() {
        let zoom = canvas.zoomScale, path = UIBezierPath()
        for (i, point) in loop.points.enumerated() {
            let point = CGPoint(x: point.x / zoom, y: point.y / zoom)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        switch loop.state {
        case .began, .changed:
            ring(path)
        case .ended:
            let box = path.bounds
            // A tap asks about the whole page.
            if max(box.width, box.height) < 16 {
                ring(nil)
                desk?.looped(path, around: nil)
            } else {
                path.close()
                ring(path)
                let part = box.insetBy(dx: -14, dy: -14).intersection(CGRect(origin: .zero, size: Self.page))
                desk?.looped(path, around: part.isNull || part.isEmpty ? nil : part)
            }
        default:
            ring(nil)
        }
    }
}

/// Follows one pen (or finger) from touch to lift.
final class LoopGesture: UIGestureRecognizer {
    private(set) var points: [CGPoint] = []
    private var touch: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for new in touches {
            if touch == nil {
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
