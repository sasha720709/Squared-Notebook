import os
import PencilKit
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A canvas with its own undo, so undo never reaches into another page.
final class Canvas: PKCanvasView {
    /// All that was done on the page, the ink too.
    let undo: UndoManager = {
        let undo = UndoManager()
        undo.levelsOfUndo = 300
        return undo
    }()
    private lazy var aside = Aside(undo)
    override var undoManager: UndoManager? { aside }
    /// Taps with three fingers are the app's own.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }

    /// Whether fingers can move and zoom the page now.
    var moves: () -> Bool = { true }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === panGestureRecognizer || gesture === pinchGestureRecognizer, !moves() { return false }
        return super.gestureRecognizerShouldBegin(gesture)
    }

    /// A Pencil in the air isn't noticed here, so PencilKit draws no shadow of the tool under it.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        event?.type == .hover ? nil : super.hitTest(point, with: event)
    }

    /// The name of the gestures that are the app's own.
    static let own = "own"

    /// The same for what PencilKit has inside. No menu of its own comes up there either: "Select All" and "Insert Space"
    /// got in the way of every hand.
    func calm() {
        func still(_ view: UIView) {
            for gesture in view.gestureRecognizers ?? [] where gesture.isEnabled && gesture !== drawingGestureRecognizer && gesture.name != Self.own {
                // The canvas scrolls with some that are a little more than a tap.
                let taps = view === self ? type(of: gesture) == UITapGestureRecognizer.self || type(of: gesture) == UILongPressGestureRecognizer.self : gesture is UITapGestureRecognizer || gesture is UILongPressGestureRecognizer
                if taps || gesture is UIHoverGestureRecognizer { gesture.isEnabled = false }
            }
            for menu in view.interactions where menu is UIEditMenuInteraction { view.removeInteraction(menu) }
            // Not what the app has put there, nor words that are being written.
            for part in view.subviews where !(part is UITextView) && Bundle(for: type(of: part)) != .main { still(part) }
        }
        still(self)
    }

    private var calmed = Date.distantPast

    override func layoutSubviews() {
        super.layoutSubviews()
        // Not at every step of the way while it scrolls.
        guard calmed.timeIntervalSinceNow < -1 else { return }
        calmed = .now
        calm()
    }
}

/// Takes in what PencilKit lays down for its own undo and never uses it: asked for twice in a row by two fingers,
/// PencilKit's undo can stop the app (seen on iPadOS 27.2). Whoever asks here, a keyboard or a shake, gets the
/// history of the page.
private final class Aside: UndoManager {
    private let history: UndoManager

    init(_ history: UndoManager) {
        self.history = history
        super.init()
        levelsOfUndo = 1
    }

    override var canUndo: Bool { history.canUndo }
    override var canRedo: Bool { history.canRedo }
    override func undo() { history.undo() }
    override func redo() { history.redo() }
    override func undoNestedGroup() { history.undoNestedGroup() }
}

/// One page under a PencilKit canvas, squared or printed, with a lasso.
final class PageView: UIView, PKCanvasViewDelegate, UIEditMenuInteractionDelegate, UITextViewDelegate {
    weak var strip: StripView?
    private(set) var id = UUID()
    let canvas = Canvas()
    private(set) var size = Paper.size
    /// The page of a PDF under the ink.
    private(set) var printed: Papers.Leaf?
    /// Small pictures of printed pages are made one after the other, and only while their page is still here.
    private static let printing = DispatchQueue(label: "printed pages", qos: .userInitiated)
    private var early: OSAllocatedUnfairLock<Bool>?
    private func forgoPrint() {
        early?.withLock { $0 = true }
        early = nil
    }
    deinit { early?.withLock { $0 = true }; if !Thread.isMainThread { wrong += 1; say("WRONG a page went away beside the main thread") } }
    /// It was put away. The next page that is shown here brings its own print.
    func putAway() {
        forgoPrint()
        print.show(nil, size)
    }

    /// Under the ink and over it. Both are as large as the page and are scaled as views,
    /// so they stay with the ink while a zoom springs back.
    private let paper = UIView()
    private let marks = UIView()
    /// What the AI points at: light and words between the paper and the ink, and how each of them is drawn.
    private let shine = UIView()
    private(set) var signs: [RemarkSign] = []
    /// The words that were tapped last. Several gestures hear of one tap, and it means only this.
    private var away = (place: CGRect.null, time: Date.distantPast)
    /// A tool of the app has touched down on such words.
    private var onWords = false
    private let squares = CAShapeLayer(), filled = CAShapeLayer()
    private var sheet: Sheet?
    private var hue = Tint.blue
    /// The paper is dark. The ink stays what it is, and only looks different.
    private(set) var dark = false
    /// The size of the paper that its lines were drawn for.
    private var lined = CGSize.zero
    /// The pictures under the ink, and the one in the hand.
    private(set) var pictures: [Picture] = []
    private var shown: [UUID: UIImageView] = [:]
    /// Those that are still being drawn, beside the main thread: turning to a page with photos would stand still.
    private var coming: Set<UUID> = []
    private static let photos = DispatchQueue(label: "photos on pages", qos: .userInitiated)
    /// A page much larger than the screen. Shapes, notes and words can lie on any page.
    private var board = false
    private let dots = Dots()
    private(set) var things: [Thing] = []
    private var thingViews: [UUID: ThingView] = [:]
    /// The tape, over the ink, and what of it is lifted until another page comes. The last one that was tapped: several
    /// gestures hear of one tap.
    private let tapes = UIView()
    var raised: Set<UUID> = []
    private var peeled: (id: UUID, time: Date)?
    /// A tool of the app has touched down on tape.
    private var onTape = false
    /// The signs of the comments, over everything, the one that was opened last, and the one that is carried.
    private let pins = UIView()
    var pinViews: [UUID: PinView] = [:]
    private var opened: (id: UUID, time: Date)?
    private var carried: UUID?
    /// A new comment, which is no part of the page before something is written in it.
    private var begun: Thing?
    /// The one that is being drawn, and the one whose words are being written.
    private let sketch = ThingView()
    var writing: (thing: Thing, field: UITextView)?
    private var noting: DispatchWorkItem?
    /// Which cell, if it is a table.
    private var cell = 0
    /// How much further the page can be moved up while words are typed near its end, which the keyboard would hide.
    private var lifts = 0.0
    private let holder = Holder()
    var held: UUID?
    private let print = PrintView.made()
    /// The print once more, less sharp, until it is drawn.
    private let under = UIImageView()
    let line = CAShapeLayer()
    /// How wide the eraser is, right where it is.
    private let ring = CAShapeLayer()
    private let loop = LoopGesture()
    /// The printed words that a finger has selected, and the gesture that pulls at their ends.
    private let chosen = Chosen()
    /// Its printed words are being read.
    private var reading: Task<Void, Never>?
    private let pull = LoopGesture()
    private var source: Print?
    private lazy var menu = UIEditMenuInteraction(delegate: self)
    private var fitted = CGSize.zero
    private var fit = 1.0
    /// Where pages are below each other: how much of the sheet is above this one and below it, while they are as wide as
    /// the window. The strip has them all go along with the one that is moved.
    private var above = 0.0
    private var beyond = 0.0
    private var loose = false
    private var down: Bool { strip?.down == true }
    private var quiet = false
    private var tool: Tool?
    /// What the canvas has in its hand.
    private var given: (kind: String, color: UIColor, width: CGFloat) = ("", .clear, 0)
    /// The tool of the canvas touches the page.
    private var using = false
    /// The ink before the last change, and how many strokes it had.
    private var ink = PKDrawing()
    private var known = 0 { didSet { inked = inked || known > 0 } }
    /// The canvas may still show ink that isn't there any more.
    private var stained = false { didSet { inked = inked || stained } }
    /// The canvas has had ink.
    private(set) var inked = false
    private var cleaning: DispatchWorkItem?
    /// How light it is under the ink, where something is printed or a picture lies.
    private(set) var tone: Tone?
    /// Some of the ink is the highlighter's, and some would get lost if it were multiplied with what lies under it. As
    /// long as nobody has looked, that may be.
    private var lights = false
    private(set) var sunk = true
    /// The same for the line that is being written, and at how many points of it something dark lies under it.
    private var sinking = false
    var trail = (dark: 0, all: 0)
    /// Whether the ink is multiplied now.
    private(set) var soaked = false
    /// How often it was looked at what lies under the ink, and at the ink.
    private var tints = 0
    private var sifts = 0
    private var sifting = false
    /// How often a tool has touched the page, how many of these touches PencilKit has handed over, which it does
    /// a little later, and which of them erased something last.
    private var touches = 0
    private var dry = 0
    private var erased = 0
    /// The pen of the app itself. What it writes lies over the ink, and is laid on the canvas when the pen rests.
    private let pen = PenGesture()
    private let ground = CALayer()
    private(set) var color = UIColor.black
    /// The line that is being written, those that aren't on the canvas yet, and those it may not show yet.
    private var now: Wet?
    private var fresh: [Wet] = []
    private var drying: [Wet] = []
    private var merging: DispatchWorkItem?
    private var merges = 0
    /// What the line has become since the pen was held at its end, and since when and where the pen has been still.
    private var figure: Figure?
    private var still = (at: CGPoint.zero, since: 0.0)
    private var letting: DispatchWorkItem?
    /// The highlighter and an even pen are the canvas's own. They are followed from beside it, to become exact as well.
    private let eye = PenGesture(quiet: true)
    private var way: [CGPoint] = []
    private var looks = 0
    private var exact: Exact?
    /// The canvas may still hand over what it had written of a line that has become exact.
    private var stopped = false
    /// Steps back and forward that wait until the page rests.
    private var steps: [Bool] = []
    /// When something was last written: a dot right after it belongs to the writing.
    private var wrote = Date.distantPast
    /// While it zooms by itself: which place of the page stays at which place of the screen.
    private var aim: (on: CGPoint, at: CGPoint)?
    private var centering = false
    /// The laser pointer is on.
    private var pointing = false
    /// Where and when the pointer came down while the pages are only read. If it is lifted at once, it was a tap.
    private var dab: (at: CGPoint, time: Double)?
    /// The pen lends the lasso its touches while something is circled with it.
    private var lent = false
    /// How much of the top lies under the header, and how much of that are glasses that float over the paper.
    private(set) var head = 0.0
    private var lap = 0.0
    /// How far behind the glasses it begins. Not at all, if the whole page has room below them.
    private var slack = 0.0
    /// All of it has room below the header.
    private var whole = false
    /// How it is scrolled where it begins. It can be pulled further down, until its first line is clear of the glasses.
    private var start: Double { slack - canvas.contentInset.top }
    /// Where the finger took hold of it.
    private var gripped = 0.0

    func cover(_ head: Double, _ lap: Double) {
        guard (head, lap) != (self.head, self.lap) else { return }
        (self.head, self.lap) = (head, lap)
        guard fitted != .zero else { return }
        let far = canvas.contentOffset.y - start
        measure()
        settle()
        if !down { canvas.contentOffset = within(CGPoint(x: canvas.contentOffset.x, y: far + start)) }
    }

    /// The circled strokes, by their place in the drawing. None, if there is only paper or print inside.
    struct Picked {
        var path: UIBezierPath
        var strokes: [Int]
        /// Those that are still there.
        func within(_ all: [PKStroke]) -> [Int] { strokes.filter(all.indices.contains) }
    }

    /// The circled strokes while they are carried.
    private struct Lifted {
        let before: PKDrawing
        let image: UIImageView
        let box: CGRect
        var shift = CGPoint.zero
    }

    /// A line of the canvas that was held at its end: the ink before it, what it has become, and how it is drawn.
    private struct Exact {
        let before: PKDrawing
        var figure: Figure
        let ink: PKInk
        let tip: Tip
    }

    private(set) var picked: Picked?
    private(set) var ghost: Ghost?
    private var lifted: Lifted?
    private var carrying = false
    /// The drawing before the eraser went over it, where the eraser was last, whether it took something, and what is
    /// left, with the boxes around it.
    private var rubbed: PKDrawing?
    private var rubbing = CGPoint.zero
    private var cut = false
    private var left: [(stroke: PKStroke, box: CGRect)] = []
    /// A page with thousands of strokes takes its time to show what is left. The finger doesn't wait for it.
    private var thinning = 0.0, thins = false
    private var hadPicked = false
    /// Where the pen that is held on its circle came down: from there it carries what is inside.
    private var grip: CGPoint?
    /// The light that goes around a tapped circle.
    private var glow: CAShapeLayer?
    /// The tool has to be given anew, once nothing is circled any more.
    private var renews = false
    /// The menu of what is circled comes once the pen rests.
    private var offering: DispatchWorkItem?
    private var pastePoint = CGPoint.zero

    /// The whole drawing, also while a part of it is in the air or isn't on the canvas yet.
    var drawing: PKDrawing { lifted?.before ?? (fresh.isEmpty ? canvas.drawing : canvas.drawing.appending(PKDrawing(strokes: fresh.map(\.stroke)))) }

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        // Paper keeps its colour, and ink too, also when the rest is dark.
        overrideUserInterfaceStyle = .light
        paper.backgroundColor = .white
        paper.layer.addSublayer(squares)
        paper.layer.addSublayer(filled)
        paper.addSubview(under)
        paper.addSubview(print)
        squares.fillColor = nil
        lay(.squares, .blue, fresh: true)
        for view in [paper, shine, marks] {
            view.isUserInteractionEnabled = false
            view.layer.anchorPoint = .zero
            view.center = .zero
        }

        (line.fillColor, line.strokeColor) = (Ink.mark(false).withAlphaComponent(0.06).cgColor, Ink.mark(false).cgColor)
        line.lineCap = .round
        line.lineJoin = .round
        ground.masksToBounds = true
        marks.layer.addSublayer(chosen.layer)
        marks.layer.addSublayer(ground)
        marks.addSubview(tapes)
        marks.addSubview(pins)
        marks.layer.addSublayer(line)
        ring.fillColor = UIColor(white: 1, alpha: 0.35).cgColor
        ring.strokeColor = UIColor(white: 0.45, alpha: 0.9).cgColor
        marks.layer.addSublayer(ring)
        marks.layer.zPosition = 10

        canvas.delegate = self
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.alwaysBounceVertical = true
        canvas.alwaysBounceHorizontal = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.accessibilityIdentifier = "page"
        canvas.insertSubview(paper, at: 0)
        canvas.insertSubview(shine, aboveSubview: paper)
        canvas.addSubview(marks)
        dots.isHidden = true
        addSubview(dots)
        addSubview(canvas)
        if #available(iOS 26, *) { canvas.topEdgeEffect.isHidden = true }

        canvas.moves = { [weak self] in self.map { $0.strip?.moves($0) != false } ?? true }
        loop.isEnabled = false
        loop.accepts = { [weak self] touch in
            guard let self else { return false }
            // A finger may carry or tap what is circled; otherwise it scrolls.
            return touch.type == .pencil || self.strip?.fingers == true || self.holds(self.spot(touch.location(in: self.canvas)))
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue), NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        tap.cancelsTouchesInView = false
        tap.name = Canvas.own
        canvas.addGestureRecognizer(tap)
        holder.moved = { [weak self] in self?.move($0, $1) }
        holder.thrown = { [weak self] in self?.throwAway() }
        holder.tapped = { [weak self] part in
            guard let self, let thing = self.things.first(where: { $0.id == self.held }) else { return }
            guard thing.table != nil else { return self.write(thing) }
            // From one cell of a table to the next.
            let cell = thing.cell(at: CGPoint(x: thing.box.minX + part.x * thing.box.width, y: thing.box.minY + part.y * thing.box.height))
            self.written()
            if let thing = self.things.first(where: { $0.id == self.held }) { self.write(thing, cell) }
        }
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered)))
        loop.crowded = { [weak self] in self?.strip?.pair == true }
        loop.addTarget(self, action: #selector(looped))
        canvas.addGestureRecognizer(loop)
        pull.accepts = { [weak self] touch in self.map { $0.chosen.grabs($0.spot(touch.location(in: $0.canvas))) } ?? false }
        pull.addTarget(self, action: #selector(pulled))
        canvas.addGestureRecognizer(pull)
        pen.accepts = { [weak self] touch in self.map { !$0.chosen.grabs($0.spot(touch.location(in: $0.canvas))) } ?? true }
        pen.isEnabled = false
        pen.begins = { [weak self] in self?.penDown($0) }
        pen.goes = { [weak self] in self?.penGoes($0, $1) }
        pen.learns = { [weak self] in self?.penSays($0, $1) }
        pen.ends = { [weak self] in self?.penUp($0) }
        canvas.addGestureRecognizer(pen)
        eye.isEnabled = false
        eye.begins = { [weak self] in self?.eyeDown($0) }
        eye.goes = { [weak self] touches, _ in self?.eyeGoes(touches) }
        eye.ends = { [weak self] _ in self?.eyeUp() }
        canvas.addGestureRecognizer(eye)
        addInteraction(menu)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// Below each other, all pages are as large as the window and lie on top of each other. Each takes only the touches
    /// that are its own.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { super.point(inside: point, with: event) && strip?.owns(self, point) != false }

    /// Shows another page, below each other at a place of the long sheet.
    func load(_ id: UUID, _ drawing: PKDrawing, _ print: Print?, _ printed: Papers.Leaf?, _ size: CGSize, _ sheet: Sheet, _ tint: Tint, _ pictures: [Picture], _ things: [Thing], board: Bool, at place: (near: Double, offset: CGPoint)?, as left: StripView.Look? = nil) {
        Leaf.note(self, "load")
        letGo()
        (tone, lights, sunk, sinking) = (nil, false, true, false)
        tints += 1
        soak()
        under.image = nil
        (steps, dry) = ([], touches)
        (now, figure, fresh, drying) = (nil, nil, [], [])
        (exact, way, looks) = (nil, [], looks + 1)
        for old in ground.sublayers ?? [] { old.removeFromSuperlayer() }
        for sign in signs { sign.leave(slowly: false) }
        signs = []
        self.board = board
        if id != self.id { raised = [] }
        (begun, carried) = (nil, nil)
        (rubbed, cut, self.left) = (nil, false, [])
        self.id = id
        self.printed = printed
        source = print
        chosen.forget()
        reading = nil
        cut(to: size)
        dots.isHidden = !board
        canvas.alwaysBounceHorizontal = board
        // Its own bar would tell nothing about the whole sheet.
        canvas.showsVerticalScrollIndicator = !down
        (squares.isHidden, filled.isHidden, self.print.isHidden) = (print != nil || board, print != nil || board, print == nil)
        lay(sheet, tint, fresh: true)
        show(pictures)
        show(things)
        self.print.show(printed, size)
        under.frame = CGRect(origin: .zero, size: size)
        forgoPrint()
        if let printed {
            let size = size, gone = OSAllocatedUnfairLock(initialState: false)
            early = gone
            // A view must never go away beside the main thread, as it would if this had it last.
            Self.printing.async { [weak self] in
                let wanted = { !gone.withLock { $0 } }
                guard wanted() else { return }
                let image = autoreleasepool { Papers.image(printed, size, wanted: wanted) }
                DispatchQueue.main.async {
                    guard let self, self.id == id, self.printed === printed else { return }
                    self.under.image = image
                    self.tint()
                }
            }
        }
        if fitted != .zero { measure() }
        loose = true
        // The ink comes last. If the zoom changed after it, an empty page would go on showing the ink of the page that
        // was here before.
        defer {
            set(drawing, soon: 0)
            canvas.undo.removeAllActions()
        }
        if let place { return follow(place.near, place.offset) }
        canvas.zoomScale = fit
        settle()
        canvas.contentOffset = within(CGPoint(x: -canvas.contentInset.left, y: start))
        if let left { look(left) } else if board { look(at: Board.area(drawing.bounds, pictures, things)) }
    }

    private func cut(to size: CGSize) {
        self.size = size
        for view in [paper, shine, marks] {
            view.transform = .identity
            view.bounds = CGRect(origin: .zero, size: size)
        }
        ground.frame = CGRect(origin: .zero, size: size)
        tapes.frame = CGRect(origin: .zero, size: size)
        pins.frame = tapes.frame
    }

    /// Goes to a part of a whiteboard, so that all of it is seen if it isn't too large.
    private func look(at part: CGRect) {
        guard fitted != .zero else { return }
        canvas.zoomScale = min(max(min(bounds.width / max(part.width, 1), (bounds.height - head) / max(part.height, 1)), canvas.minimumZoomScale), 1.2)
        settle()
        let zoom = canvas.zoomScale
        canvas.contentOffset = within(CGPoint(x: part.midX * zoom - bounds.width / 2, y: part.midY * zoom - (bounds.height + head) / 2))
        dots.follow(canvas.contentOffset, zoom)
    }

    /// Which of its points is at the upper left, where a page begins.
    var corner: CGPoint {
        let spot = spot(from: self, CGPoint(x: 0, y: head - lap))
        // In the middle of the height nothing was scrolled. In a lower window it begins where every page does.
        return whole && !board ? CGPoint(x: spot.x, y: max(spot.y, 0)) : spot
    }

    /// Shows it as it was left.
    func look(_ left: StripView.Look) {
        layoutIfNeeded()
        guard fitted != .zero, !down else { return }
        canvas.zoomScale = min(max(left.near * fit, canvas.minimumZoomScale), canvas.maximumZoomScale)
        settle()
        let zoom = canvas.zoomScale
        canvas.contentOffset = within(CGPoint(x: left.corner.x * zoom, y: left.corner.y * zoom - head + lap))
        if board { dots.follow(canvas.contentOffset, zoom) }
    }

    /// The whole page, or of a whiteboard the part with something on it.
    func area(_ more: CGRect?) -> CGRect {
        guard board else { return CGRect(origin: .zero, size: size) }
        let area = Board.area(drawing.bounds, pictures, things)
        return more.map { area.union($0.insetBy(dx: -40, dy: -40)).intersection(CGRect(origin: .zero, size: size)) } ?? area
    }

    /// Without a tool the page is only read.
    func use(_ tool: Tool?, color: UIColor, eraser: CGFloat, ruled: Bool = false) {
        let other = tool != self.tool
        // Who takes another tool is done with what is in the hand. The next stroke would carry it otherwise, or be lost.
        if other { letGo() }
        if other { forget() }
        // What a touch was doing with the last one ends here.
        if other, works { quit(loop) }
        if other { merge() }
        (self.tool, self.color) = (tool, color)
        if canvas.isRulerActive != ruled { canvas.isRulerActive = ruled }
        let policy: PKCanvasViewDrawingPolicy = strip?.fingers == true ? .anyInput : .pencilOnly
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        // Where nothing is written, a Pencil moves the page like a finger.
        let pan = canvas.panGestureRecognizer
        if tool == nil, movers == nil {
            movers = pan.allowedTouchTypes
            pan.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer, .pencil].map { NSNumber(value: $0.rawValue) }
        } else if tool != nil, let old = movers {
            pan.allowedTouchTypes = old
            movers = nil
        }
        if let tool, tool.writes, !owns || strip?.fingers == true { give(Pen.tool(tool, tool == .marker && dark ? Ink.marker(color) : color)) }
        if tool == .eraser, !rubs {
            let widths = PKEraserTool.EraserType.fixedWidthBitmap.validWidthRange, wide = min(max(eraser, widths.lowerBound), widths.upperBound)
            give("eraser", .clear, wide) { PKEraserTool(.fixedWidthBitmap, width: wide) }
        }
        ring.path = nil
        if tool != .lasso { deselect() }
        if held == nil { lend(tool == .lasso || rubs) }
        soak()
        if other, tool == .marker { sift(0) }
    }

    /// The canvas takes its time to take a tool, right when something opens or closes: it isn't given the same again.
    private func give(_ kind: String, _ color: UIColor, _ width: CGFloat, _ tool: () -> PKTool) {
        guard given != (kind, color, width) else { return }
        given = (kind, color, width)
        canvas.tool = tool()
        canvas.calm()
    }

    private func give(_ tool: PKInkingTool) { give(tool.inkType.rawValue, tool.color, tool.width) { tool } }

    /// Shapes, notes and words are laid down, not written.
    private var lays: Bool { tool == .shape || tool == .note || tool == .text || tool == .tape || tool == .comment }

    /// The erasers for whole strokes and for the highlighter are made here: PencilKit's shows no circle for the one,
    /// and doesn't know the other.
    private var rubs: Bool { tool == .eraser && Eraser.kind != .part }

    /// With pressure the pen is the app's own, so that the hand is in the line while it is written. PencilKit writes for
    /// fingers, along its ruler, and an even line.
    private var owns: Bool {
        guard let tool, Pen.owns(tool), !canvas.isRulerActive else { return false }
        return strip?.fingers == false || UserDefaults.standard.bool(forKey: "pencil") && UIDevice.current.userInterfaceIdiom == .pad
    }
    /// What the canvas took before it was left only the fingers, and what moved it.
    private var taken: [NSNumber]?
    private var movers: [NSNumber]?

    /// Whether touches circle and carry, or write. Those of the laser pointer only show something: a finger can do that
    /// too, and two of them still move the page.
    private func lend(_ on: Bool) {
        lent = on && tool != .lasso && !rubs && !lays
        let loops = on || tool == .lasso || rubs || lays, points = tool == .laser, writes = !loops && (owns || points), both = writes && strip?.fingers == true
        let draws = !loops && !points && (!writes || both) && tool != nil
        if loop.isEnabled != loops { loop.isEnabled = loops }
        loop.pairs = strip?.fingers == true
        if pen.isEnabled != writes { pen.isEnabled = writes }
        let theirs = canvas.drawingGestureRecognizer
        if both, taken == nil {
            taken = theirs.allowedTouchTypes
            theirs.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        } else if !both, let old = taken {
            theirs.allowedTouchTypes = old
            taken = nil
        }
        if theirs.isEnabled != draws { theirs.isEnabled = draws }
        // In the middle of a line the canvas may not say that it has ended.
        if !draws, using { canvasViewDidEndUsingTool(canvas) }
        let looks = draws && tool?.writes == true || points && both
        if eye.isEnabled != looks { eye.isEnabled = looks }
        let types: [UITouch.TouchType] = strip?.fingers == true ? both ? [.direct, .indirectPointer] : [.direct, .indirectPointer, .pencil] : [.pencil]
        eye.allowedTouchTypes = types.map { NSNumber(value: $0.rawValue) }
    }

    /// Changes the ink without taking it for writing.
    private func set(_ drawing: PKDrawing, soon: Double = 0.1) {
        quiet = true
        // It may come from other paper, also by undo or from a page that was copied.
        let drawing = Ink.fit(drawing, dark: dark), strokes = drawing.strokes
        save(strokes.suffix(max(strokes.count - known, 0)))
        stained = stained || known > 0 || !strokes.isEmpty || !canvas.drawing.strokes.isEmpty
        // From one empty page to the next the canvas would see no change, and draw nothing anew.
        if strokes.isEmpty, known == 0, stained { canvas.drawing = Self.dot }
        Leaf.note(self, "set \(drawing.strokes.count)")
        canvas.drawing = drawing
        (ink, known) = (drawing, strokes.count)
        if strokes.isEmpty, stained { wipeSoon() }
        sift(soon)
        DispatchQueue.main.async { self.quiet = false }
    }

    /// Where there is no ink any more, a zoom makes the canvas show what was there before, until it was drawn anew. That
    /// counts only if the page rests until it is done.
    private func wipeSoon(wiped: Bool = false) {
        cleaning?.cancel()
        let near = canvas.zoomScale
        let work = DispatchWorkItem { [weak self] in
            // A page that was put away draws nothing.
            guard let self, self.window != nil, self.known == 0 else { return }
            if self.busy || self.canvas.zoomScale != near { return self.wipeSoon() }
            if wiped { return self.stained = false }
            self.redraw()
            self.wipeSoon(wiped: true)
        }
        cleaning = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// Has an empty canvas drawn anew, with a dot that comes and goes in the same moment.
    private func redraw() {
        guard canvas.drawing.strokes.isEmpty else { return }
        quiet = true
        canvas.drawing = Self.dot
        canvas.drawing = PKDrawing()
        DispatchQueue.main.async { self.quiet = false }
    }

    /// Nothing that could be seen.
    private static let dot = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .clear), path: PKStrokePath(controlPoints: [CGPoint(x: 1, y: 1), CGPoint(x: 2, y: 1)].map {
        PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: 1)
    }, creationDate: .distantPast))])

    // MARK: The highlighter under the words

    /// Looks at what lies under the ink, beside the main thread.
    private func tint() {
        tints += 1
        // On dark paper the highlighter lies over everything, or nothing of it would be seen.
        guard !board, !dark, source != nil || !pictures.isEmpty else {
            tone = nil
            return soak()
        }
        // The print takes a moment, and so do photos.
        guard source == nil || under.image != nil, !pictures.contains(where: { coming.contains($0.id) }) else { return }
        let mine = tints, size = size
        let all = (source == nil ? [] : [(under.image, CGRect(origin: .zero, size: size))]) + pictures.map { (shown[$0.id]?.image, $0.box) }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let tone = Tone(size, all.compactMap { image, box in image.map { ($0, box) } })
            DispatchQueue.main.async {
                guard let self, self.tints == mine else { return }
                self.tone = tone
                self.soak()
                self.sift(0)
            }
        }
    }

    /// Multiplies the ink with what lies under it, or doesn't.
    private func soak() {
        let on = tone != nil && (tool == .marker || lights) && !sunk && !sinking
        guard on != soaked else { return }
        soaked = on
        for part in canvas.subviews where ![paper, shine, marks, holder].contains(part) { part.layer.compositingFilter = on ? "multiplyBlendMode" : nil }
    }

    /// Looks at the ink once it rests, beside the main thread: there can be very much of it.
    private func sift(_ soon: Double = 0.1) {
        guard tone != nil, !sifting else { return }
        sifting = true
        sifts += 1
        let mine = sifts
        DispatchQueue.main.asyncAfter(deadline: .now() + soon) { [weak self] in
            guard let self else { return }
            sifting = false
            guard let tone else { return }
            let page = tints, drawing = canvas.drawing, marker = tool == .marker
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let strokes = drawing.strokes, lights = strokes.contains { $0.ink.inkType == .marker }
                // Without a highlighter it doesn't matter.
                let sunk = !lights && !marker || strokes.contains(where: tone.sinks)
                DispatchQueue.main.async {
                    // The next look is on its way if something has changed meanwhile.
                    guard let self, self.tints == page, self.sifts == mine else { return }
                    (self.lights, self.sunk) = (lights, sunk)
                    if !self.using { self.sinking = false }
                    self.soak()
                }
            }
        }
    }

    /// Ink that has just come must not get lost, not even for a moment.
    private func save(_ new: ArraySlice<PKStroke>) {
        guard soaked, let tone, new.contains(where: tone.sinks) else { return }
        sunk = true
        soak()
    }

    /// The canvas writes its line over these points.
    func wade(_ points: [CGPoint]) {
        guard let tone, let tool, tool.writes, tool == .marker || lights else { return }
        trail.all += points.count
        trail.dark += points.filter(tone.dark).count
        let lost = Tone.sinks(trail.dark, of: trail.all, color, tool == .marker)
        guard lost != sinking else { return }
        sinking = lost
        soak()
    }

    /// Changes the ink so that undo brings the old one back.
    private func put(_ new: PKDrawing, over old: PKDrawing) {
        back(to: old)
        set(new)
        if !drying.isEmpty {
            // What was taken back is gone at once.
            let dates = Set(new.strokes.map { Int(($0.path.creationDate.timeIntervalSinceReferenceDate * 100).rounded()) })
            let gone = drying.filter { wet in !(-1...1).contains { dates.contains(Int((wet.line.began.timeIntervalSinceReferenceDate * 100).rounded()) + $0) } }
            drying.removeAll { wet in gone.contains { $0 === wet } }
            for wet in gone { wet.layer.removeFromSuperlayer() }
        }
        strip?.desk?.changed(self)
    }

    /// Undo brings this ink back, and redo what is there by then.
    private func back(to old: PKDrawing) {
        let apart = CommandLine.arguments.contains("ring") || CommandLine.arguments.contains("ownhand")
        if apart { canvas.undo.groupsByEvent = false; canvas.undo.beginUndoGrouping() }
        defer { if apart { canvas.undo.endUndoGrouping() } }
        canvas.undo.registerUndo(withTarget: self) { page in
            page.deselect()
            page.merge()
            page.put(old, over: page.canvas.drawing)
        }
    }

    /// Undo takes the last strokes off again.
    private func written(_ count: Int) {
        let apart = CommandLine.arguments.contains("ring") || CommandLine.arguments.contains("ownhand")
        if apart { canvas.undo.groupsByEvent = false; canvas.undo.beginUndoGrouping() }
        defer { if apart { canvas.undo.endUndoGrouping() } }
        canvas.undo.registerUndo(withTarget: self) { page in
            page.deselect()
            page.merge()
            let now = page.canvas.drawing
            page.put(PKDrawing(strokes: Array(now.strokes.dropLast(count))), over: now)
        }
    }

    /// Something is being written or isn't handed over yet, or two fingers zoom: the ink can't be changed now.
    private var busy: Bool { pending || canvas.isZooming || canvas.isZoomBouncing }
    private var pending: Bool { now != nil || exact != nil || dry < touches || [.began, .changed].contains(canvas.drawingGestureRecognizer.state) }

    /// Undo or redo, as soon as the page rests.
    func go(back: Bool) {
        steps.append(back)
        if steps.count == 1 { walk(150) }
    }

    private func walk(_ tries: Int) {
        if busy, tries > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.walk(tries - 1) }
            return
        }
        var all = steps
        steps = []
        guard !busy else { return }
        // What is being typed is a step of its own. Words that were only begun just go.
        if typed {
            if writing?.thing.blank == true, things.first(where: { $0.id == writing?.thing.id })?.blank == true, all.first == true { all.removeFirst() }
            written()
        }
        merge()
        for back in all {
            if back, canvas.undo.canUndo { canvas.undo.undo() } else if !back, canvas.undo.canRedo { canvas.undo.redo() }
        }
    }

    // MARK: The app's own pen

    private func penDown(_ touch: Touched) {
        if tool == .laser { return point(touch) }
        chosen.drop()
        merging?.cancel()
        strip?.hold(true, by: self)
        window?.endEditing(true)
        steady(true)
        let wet = Wet(Line(Pen.feel(tool ?? .pen), zoom: canvas.zoomScale, lean: Pen.lean), PKInk(.pen, color: color), dark: dark)
        ground.addSublayer(wet.layer)
        (now, figure) = (wet, nil)
        let first = moment(touch)
        wet.add([first])
        still = (first.at, first.time)
        if Figure.on { watch(wet) }
        if tool?.signs == true { press(wet) }
    }

    private func moment(_ touch: Touched) -> Line.Moment {
        Line.Moment(at: spot(canvas.convert(touch.at, from: nil)), time: touch.time, force: touch.force, number: touch.number, azimuth: touch.azimuth, altitude: touch.altitude)
    }

    private func penGoes(_ touches: [Touched], _ next: [CGPoint]) {
        if pointing { waves(touches) }
        if let grip, let last = touches.last { return pull(from: grip, to: moment(last).at) }
        guard let now, !touches.isEmpty else { return }
        let moments = touches.map(moment)
        if let figure { return now.become(figure.moved(to: moments[moments.count - 1].at).line(now.line)) }
        now.add(moments, next: next.map { spot(canvas.convert($0, from: nil)) })
        if let ghost, let first = now.line.nodes.first?.at, let last = moments.last?.at, hypot(last.x - first.x, last.y - first.y) * canvas.zoomScale > 8 || !ghost.box.contains(first) { forget() }
        for one in moments where hypot(one.at.x - still.at.x, one.at.y - still.at.y) * canvas.zoomScale > 3 { still = (one.at, one.time) }
    }

    private func penSays(_ force: Double, _ number: Int) {
        // It may be about a line that is written already.
        if now?.learn(force, number) != true { _ = fresh.suffix(3).contains { $0.learn(force, number) } }
    }

    private func penUp(_ last: Touched?) {
        if last == nil { dab = nil }
        if pointing { point(nil) }
        if grip != nil { return letGrip(last) }
        guard let wet = now else { return }
        now = nil
        strip?.hold(false)
        steady(false)
        if figure != nil {
            figure = nil
            wrote = .now
            return keep(wet)
        }
        if last == nil, wet.line.long < 0.5 {
            // Something else was meant, like a swipe from the edge of the screen.
            wet.layer.removeFromSuperlayer()
            return mergeSoon()
        }
        wet.end(last.map(moment))
        Pen.lean = wet.line.lean
        // A brush is pressed in its own way.
        if tool != .brush, let hand = wet.line.hand { Pen.learn(hand) }
        let pause = -wrote.timeIntervalSinceNow
        wrote = .now
        guard let act = meaning(of: wet.stroke, among: drawing.strokes, after: pause) else { return keep(wet) }
        DispatchQueue.main.async {
            act(self)
            wet.layer.removeFromSuperlayer()
            self.strip?.desk?.changed(self)
            self.mergeSoon()
        }
    }

    /// Held on a circle that was just drawn, the pen has what is inside in its hand, without being lifted.
    private func press(_ wet: Wet, after wait: Double = 0.3) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.now === wet, self.figure == nil, self.strip?.desk?.canvas != true else { return }
            let here = wet.line.pen, slack = Stroke.slack / min(self.canvas.zoomScale, 1)
            guard wet.line.nodes.allSatisfy({ hypot($0.at.x - here.x, $0.at.y - here.y) < slack }) else { return }
            // It may have trembled when it came down.
            guard CACurrentMediaTime() - self.still.since > 0.25 else { return self.press(wet, after: 0.05) }
            guard let act = self.circles(here, self.drawing.strokes, held: true) else { return }
            self.now = nil
            wet.layer.removeFromSuperlayer()
            act(self)
            self.grip = here
            self.strip?.desk?.changed(self)
        }
    }

    /// It carries what is circled as soon as it moves for sure.
    private func pull(from start: CGPoint, to here: CGPoint) {
        guard lifted != nil || hypot(here.x - start.x, here.y - start.y) * canvas.zoomScale > 6, picked?.strokes.isEmpty == false else { return }
        carry(by: CGPoint(x: here.x - start.x, y: here.y - start.y))
    }

    /// It was lifted, or taken away. From the next touch on, the lasso has them.
    private func letGrip(_ last: Touched?) {
        grip = nil
        wrote = .now
        strip?.hold(false)
        steady(false)
        guard last != nil else { return deselect() }
        if lifted == nil { offerSoon(0.1) } else { drop() }
        DispatchQueue.main.async { if self.picked != nil { self.lend(true) } }
    }

    /// Held still at its end, a line becomes what it was meant to be, and the pen goes on changing it.
    private func watch(_ wet: Wet) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.now === wet, self.figure == nil else { return }
            guard CACurrentMediaTime() - self.still.since > 0.5 else { return self.watch(wet) }
            guard let figure = Figure(wet.line.nodes.map(\.at) + [wet.line.pen], zoom: self.canvas.zoomScale) else {
                // Not before it has moved on.
                self.still.since = .infinity
                return self.watch(wet)
            }
            self.figure = figure
            wet.become(figure.line(wet.line))
            UICanvasFeedbackGenerator(view: self).pathCompleted(at: self.place(of: CGRect(origin: wet.line.pen, size: .zero)).origin)
        }
    }

    /// The laser pointer goes on, or off again.
    private func point(_ touch: Touched?) {
        guard let desk = strip?.desk else { return }
        pointing = touch != nil
        if let touch { desk.laser.begin(touch, desk.ink(of: .laser)) } else { desk.laser.end() }
        strip?.hold(pointing, by: self)
        if let dab, touch == nil, CACurrentMediaTime() - dab.time < 0.2, !peel(at: spot(canvas.convert(dab.at, from: nil))) { strip?.leaves() }
        dab = desk.still ? touch.map { ($0.at, CACurrentMediaTime()) } : nil
    }

    /// The pointer moves.
    private func waves(_ touches: [Touched]) {
        strip?.desk?.laser.go(touches)
        if let start = dab?.at, touches.contains(where: { hypot($0.at.x - start.x, $0.at.y - start.y) > 6 }) { dab = nil }
    }

    // MARK: The same for what the canvas writes

    private func eyeDown(_ touch: Touched) {
        if tool == .laser { return point(touch) }
        (stopped, way, looks) = (false, [], looks + 1)
        let first = moment(touch)
        trail = (0, 0)
        wade([first.at])
        guard Figure.on, !canvas.isRulerActive else { return }
        (way, still) = ([first.at], (first.at, first.time))
        look(looks, touch)
    }

    private func eyeGoes(_ touches: [Touched]) {
        if pointing { return waves(touches) }
        guard !touches.isEmpty else { return }
        let points = touches.map { spot(canvas.convert($0.at, from: nil)) }
        wade(points)
        guard !way.isEmpty else { return }
        if let exact { return show(exact, points[points.count - 1]) }
        way += points
        // A finger is never quite still.
        let far = strip?.fingers == true ? 5.0 : 3
        for (touch, point) in zip(touches, points) where hypot(point.x - still.at.x, point.y - still.at.y) * canvas.zoomScale > far { still = (point, touch.time) }
    }

    private func look(_ mine: Int, _ touch: Touched) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.looks == mine, self.exact == nil else { return }
            // The canvas has to have handed over everything that was written before.
            guard CACurrentMediaTime() - self.still.since > 0.5, self.dry >= self.touches - 1, self.lifted == nil else { return self.look(mine, touch) }
            guard let tool = self.canvas.tool as? PKInkingTool, let last = self.way.last, let figure = Figure(self.way, zoom: self.canvas.zoomScale) else {
                self.still.since = .infinity
                return self.look(mine, touch)
            }
            let exact = Exact(before: self.ink, figure: figure, ink: PKInk(tool.inkType, color: tool.color), tip: Tip(tool, touch))
            // The canvas lets go of its line, and the app goes on with it.
            (self.exact, self.stopped) = (exact, true)
            Tally.did("shape")
            self.canvas.drawingGestureRecognizer.isEnabled = false
            self.strip?.hold(true, by: self)
            self.steady(true)
            self.show(exact, last)
            UICanvasFeedbackGenerator(view: self).pathCompleted(at: self.place(of: CGRect(origin: last, size: .zero)).origin)
        }
    }

    private func show(_ exact: Exact, _ pen: CGPoint) {
        set(exact.before.appending(PKDrawing(strokes: [exact.tip.stroke(exact.figure.moved(to: pen).points, exact.ink)])))
    }

    private func eyeUp() {
        if pointing { point(nil) }
        (way, looks) = ([], looks + 1)
        guard let exact else { return }
        self.exact = nil
        if canvas.drawing.strokes.count != known { set(ink) }
        back(to: exact.before)
        (wrote, dry) = (.now, touches)
        strip?.hold(false)
        steady(false)
        lend(lent)
        deselect()
        strip?.desk?.changed(self)
    }

    /// The tool of one finger is at work.
    var works: Bool { [.began, .changed].contains(loop.state) }
    /// A picture or a shape is in the hand.
    var grips: Bool { held != nil }

    /// Ends what a touch is doing, as if it had been taken away.
    private func quit(_ gesture: UIGestureRecognizer) {
        guard gesture.isEnabled else { return }
        gesture.isEnabled = false
        gesture.isEnabled = true
    }

    /// Whether the page can't go any further when fingers go this way sideways.
    func ends(_ way: Double) -> Bool {
        let now = canvas.contentOffset
        return abs(within(CGPoint(x: now.x - way, y: now.y)).x - within(now).x) < 1
    }

    /// Two fingers landed together, and what one of them has begun was never meant.
    func giveUp() {
        let writes = canvas.drawingGestureRecognizer.isEnabled
        eye.drop()
        loop.parted = true
        for one in [canvas.drawingGestureRecognizer, loop, eye] where one.isEnabled {
            one.isEnabled = false
            one.isEnabled = true
        }
        guard writes else { return }
        (using, stopped, way, looks) = (false, eye.isEnabled, [], looks + 1)
        dries()
    }

    /// Whether the page can be moved and zoomed.
    func slides(_ on: Bool) {
        letting?.cancel()
        // Not while a picture is in the hand.
        guard !on || canvas.isScrollEnabled else { return }
        for slide in [canvas.panGestureRecognizer, canvas.pinchGestureRecognizer] where slide?.isEnabled == !on { slide?.isEnabled = on }
    }

    /// The hand that rests on the page can't move it while the pen writes, nor right after.
    private func steady(_ on: Bool) {
        letting?.cancel()
        guard on else {
            let work = DispatchWorkItem { [weak self] in self?.slides(true) }
            letting = work
            Rush.off()
            return DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }
        stop(within: true)
        slides(false)
        Rush.on()
    }

    /// The line is part of the page from now on, and undo takes it off again.
    private func keep(_ wet: Wet) {
        fresh.append(wet)
        written(1)
        deselect()
        strip?.desk?.changed(self)
        // Where fingers write too, theirs mustn't come between.
        if fresh.count < 60, strip?.fingers == false { mergeSoon() } else { merge() }
    }

    private func mergeSoon() {
        merging?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.busy { return self.mergeSoon() }
            self.merge()
        }
        merging = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    /// Lays the lines that were written last on the canvas. They stay where they are until it shows them too.
    func merge() {
        guard !fresh.isEmpty, lifted == nil else { return }
        merging?.cancel()
        let new = fresh
        fresh = []
        for wet in new { wet.settle() }
        if Offers.numb, !Pen.plain, new.contains(where: { $0.line.feel.much == 0 && !$0.line.exact }) {
            // This pen doesn't feel the hand.
            Pen.plain = true
            // Another tool in the hand would let go of what was just circled.
            DispatchQueue.main.async { if self.picked == nil { self.strip?.useTool() } else { self.renews = true } }
        }
        drying += new
        set(canvas.drawing.appending(PKDrawing(strokes: new.map(\.stroke))))
        merges += 1
        vanish(after: 1.5)
    }

    func canvasViewDidFinishRendering(_ canvasView: PKCanvasView) { Leaf.note(self, "drawn"); vanish(after: 0.15) }

    /// The canvas shows these lines now, or will by then.
    private func vanish(after wait: Double) {
        guard !drying.isEmpty else { return }
        let last = merges
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.merges == last else { return }
            let old = self.drying
            self.drying = []
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.2)
            CATransaction.setCompletionBlock { for wet in old { wet.layer.removeFromSuperlayer() } }
            for wet in old { wet.layer.opacity = 0 }
            CATransaction.commit()
        }
    }

    /// Something else is about to happen to the ink: only the canvas shows it now.
    private func bare() {
        for wet in drying { wet.layer.removeFromSuperlayer() }
        drying = []
    }

    /// Somebody goes to another page. While something is in the hand, or circled, the pages don't turn: it is put down.
    func leave() {
        letGo()
        deselect()
    }

    /// A touch was cut off on it. PencilKit may only tell later what came of that, so this view shows no other page.
    private(set) var worn = false

    /// This page is put away: nothing is left that isn't on the canvas.
    func finish() {
        Leaf.note(self, "away")
        letGo()
        forget()
        worn = worn || now != nil || grip != nil || using || works
        if now != nil || grip != nil {
            pen.isEnabled = false
            lend(lent || tool == .lasso)
        }
        // A touch that is still on it ends here, or it would go on for a page that is put away.
        if using || works {
            quit(loop)
            quit(canvas.drawingGestureRecognizer)
            rubbedOut(true)
            sketch.removeFromSuperview()
            carried = nil
            if using { canvasViewDidEndUsingTool(canvas) } else { strip?.hold(false) }
        }
        eyeUp()
        deselect()
        merge()
        bare()
        merging?.cancel()
        Rush.off()
    }

    // MARK: Size and zoom

    /// PencilKit keeps what lies on its canvas from VoiceOver: the comments, and the buttons of what is in the hand.
    override var accessibilityElements: [Any]? {
        get { subviews.filter { !$0.isHidden } + pins.subviews + (holder.superview == nil ? [] : holder.subviews.filter { !$0.isHidden && $0.isUserInteractionEnabled }) }
        set {}
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        canvas.frame = bounds
        dots.frame = bounds
        if board { dots.follow(canvas.contentOffset, canvas.zoomScale) }
        guard bounds.size != fitted, bounds.width > 0, bounds.height > 0 else { return }
        let wasFit = fitted == .zero || abs(canvas.zoomScale - fit) < 0.01, far = (canvas.contentOffset.y - start) / canvas.zoomScale
        fitted = bounds.size
        measure()
        loose = true
        if down { return }
        if wasFit { canvas.zoomScale = fit }
        settle()
        // What was at the top stays there.
        if wasFit, !board { canvas.contentOffset = CGPoint(x: -canvas.contentInset.left, y: far * canvas.zoomScale + start) }
        canvas.contentOffset = within(canvas.contentOffset)
    }

    /// How large the page may be: at least as wide as the screen, or, where that is much larger
    /// than the whole page, the whole page.
    private func measure() {
        if board {
            fit = 1
            canvas.minimumZoomScale = 0.1
            canvas.maximumZoomScale = 4
            return
        }
        // Below each other, all of them are equally wide.
        fit = min(bounds.width, 1.5 * (down ? Paper.size.width : size.width)) / size.width
        // A window can be lower than that for a moment.
        let whole = max((bounds.height - head - 24) / size.height, 0.05)
        canvas.minimumZoomScale = down ? fit * (strip?.least ?? 1) : whole < 0.85 * fit ? whole : fit
        canvas.maximumZoomScale = down ? fit * StripView.most : 6
    }

    /// Everything that depends on the zoom. While the page springs back from being too small,
    /// UIKit calls this inside its own animation, and the views go along.
    private func settle() {
        guard fitted != .zero else { return }
        let zoom = canvas.zoomScale
        var size = CGSize(width: self.size.width * zoom, height: self.size.height * zoom)
        // Exactly as wide as the screen, or the page would catch the sideways swipe.
        if abs(size.width - bounds.width) < 1 { size.width = bounds.width }
        for view in [paper, shine, marks] { view.transform = CGAffineTransform(scaleX: zoom, y: zoom) }
        // Below each other, it scrolls over the whole sheet.
        let over = above * near, under = beyond * near
        let side = max(0, (bounds.width - size.width) / 2), below = bounds.height - head - over - size.height - under, half = max(below / 2, 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        squares.lineWidth = 0.8 / zoom
        placeHolder()
        line.lineWidth = 1.8 / zoom
        ring.lineWidth = 1.2 / zoom
        line.lineDashPattern = [NSNumber(value: 7 / zoom), NSNumber(value: 6 / zoom)]
        CATransaction.commit()
        chosen.zoom = zoom
        canvas.contentSize = size
        // In the middle, if it is narrower than the screen. Its end can be pulled up a little.
        // What is lower than the room below the header, like a slide, is in the middle of the height too.
        canvas.contentInset = UIEdgeInsets(top: head + half + over, left: side, bottom: (below < 0 && head > 0 ? StripView.foot : half) + under + lifts, right: side)
        (slack, whole) = (below < 0 ? lap : 0, below >= 0)
        laySigns()
        layPins()
        layField()
    }

    /// The nearest place where the page may rest.
    private func within(_ offset: CGPoint) -> CGPoint {
        let inset = canvas.contentInset, size = canvas.contentSize
        return CGPoint(x: min(max(offset.x, -inset.left), max(-inset.left, size.width + inset.right - bounds.width)),
                       y: min(max(offset.y, -inset.top), max(-inset.top, size.height + inset.bottom - bounds.height)))
    }

    // MARK: One page of a long sheet

    /// How large it is: at 1 it is as wide as the window, or nearly.
    var near: Double { canvas.zoomScale / fit }

    func lie(above: Double, beyond: Double) {
        guard (above, beyond) != (self.above, self.beyond) else { return }
        (self.above, self.beyond, loose) = (above, beyond, true)
    }

    /// Goes along with the page that is moved or zoomed.
    func follow(_ near: Double, _ offset: CGPoint) {
        guard fitted != .zero else { return }
        // It may have another shape now.
        if loose { measure() }
        let zoom = near * fit, moves = abs(canvas.zoomScale - zoom) > 0.00001
        if moves || loose {
            loose = false
            measure()
            // The one that is zoomed can go further than it may stay.
            if zoom < canvas.minimumZoomScale { canvas.minimumZoomScale = zoom }
            if zoom > canvas.maximumZoomScale { canvas.maximumZoomScale = zoom }
            if moves { canvas.zoomScale = zoom }
            settle()
        }
        if canvas.contentOffset != offset { canvas.contentOffset = offset }
    }

    /// It stops moving by itself.
    func stop(within: Bool) {
        if canvas.isDecelerating { canvas.setContentOffset(within ? self.within(canvas.contentOffset) : canvas.contentOffset, animated: false) }
    }

    /// Something of it is touched or in the hand: it can't be put away.
    var clings: Bool { busy || pointing || held != nil || writing != nil || lifted != nil || grip != nil || canvas.isTracking || canvas.isDragging }

    /// Something of it is circled, selected or in the hand.
    var keeps: Bool { picked != nil || chosen.range != nil || held != nil || writing != nil }

    /// Whether what is in the hand is under a point. It can reach over the edge of the page.
    func grips(_ point: CGPoint) -> Bool {
        if let field = writing?.field, field.frame.contains(point) { return true }
        return held != nil && holder.point(inside: holder.convert(point, from: self), with: nil)
    }

    /// Where the whole page is in another view, also what of it is out of sight.
    func whole(in view: UIView) -> CGRect { convert(place(of: CGRect(origin: .zero, size: size)), to: view) }

    /// How large it is: at 100 it is as wide as the screen.
    var percent: Int { Int((canvas.zoomScale / fit * 100).rounded()) }

    /// As wide as the screen again. What is under the finger stays there.
    func fitWidth(around point: CGPoint? = nil) { zoom(to: fit, around: point) }

    /// Twice as near, or back.
    func magnify(around point: CGPoint) { zoom(to: near < 1.05 ? fit * 2.2 : fit, around: point) }

    func zoom(by part: Double) { zoom(to: canvas.zoomScale * part, around: nil) }

    private func zoom(to scale: Double, around point: CGPoint?) {
        let new = min(max(scale, canvas.minimumZoomScale), canvas.maximumZoomScale), here = point ?? CGPoint(x: bounds.midX, y: (bounds.height + head) / 2)
        guard !busy, abs(new - canvas.zoomScale) > 0.001 else { return }
        aim = (spot(canvas.convert(here, from: self)), here)
        canvas.setZoomScale(new, animated: true)
        aim = nil
    }

    /// How wide the ink in the hand is on the screen.
    var wide: CGFloat { CGFloat(Pen.width(tool ?? .pen)) * canvas.zoomScale }

    /// Where a part of the page is on the screen.
    func place(of part: CGRect) -> CGRect {
        let zoom = canvas.zoomScale
        return canvas.convert(CGRect(x: part.minX * zoom, y: part.minY * zoom, width: part.width * zoom, height: part.height * zoom), to: self)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        if Leaf.mode == 2, stained, known == 0 {
            let begun = CACurrentMediaTime()
            quiet = true
            canvas.drawing = Self.dot
            canvas.drawing = PKDrawing()
            DispatchQueue.main.async { self.quiet = false }
            (Leaf.times, Leaf.spent) = (Leaf.times + 1, Leaf.spent + CACurrentMediaTime() - begun)
        }
        forget()
        if stained, known == 0, !pending { redraw() }
        settle()
        // On the way there, so that the page takes one way and not two.
        if let aim { canvas.contentOffset = within(CGPoint(x: aim.on.x * canvas.zoomScale - aim.at.x, y: aim.on.y * canvas.zoomScale - aim.at.y)) }
        stayCentered()
        strip?.moved(self)
        strip?.zoomed(self)
        if board { dots.follow(canvas.contentOffset, canvas.zoomScale) }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        stayCentered()
        strip?.moved(self)
        // The field tells of its own scrolling too.
        if scrollView === canvas { layField() }
        if board { dots.follow(canvas.contentOffset, canvas.zoomScale) }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        gripped = canvas.contentOffset.y
        strip?.begins(self)
    }
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        if strip?.pulled(self) == true { return targetContentOffset.pointee = canvas.contentOffset }
        // With a swing from further down it comes to where it begins. Only from there it goes on, clear of the glasses.
        if slack > 0, gripped > start + 1, canvas.contentOffset.y > start, targetContentOffset.pointee.y < start { targetContentOffset.pointee.y = start }
    }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { strip?.came(self) } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { strip?.came(self) }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { strip?.came(self) }

    /// A page that is narrower than the screen stays in the middle of it, also between two fingers. One that is wider
    /// leaves no gap at its sides while they zoom.
    private func stayCentered() {
        guard !board, !centering, fitted != .zero, canvas.contentSize.width <= bounds.width || canvas.isZooming || canvas.isZoomBouncing else { return }
        let x = within(canvas.contentOffset).x
        guard abs(x - canvas.contentOffset.x) > 0.3 else { return }
        centering = true
        canvas.contentOffset.x = x
        centering = false
    }

    /// Everything on the whiteboard at once, for when one is lost.
    func showAll() {
        guard board else { return }
        letGo()
        UIView.transition(with: self, duration: 0.25, options: StripView.fade) { self.look(at: self.area(nil)) }
    }

    /// The canvas goes back by itself to where it may rest. Sent there as well, it went twice as far, so it is only
    /// looked after once it should be there.
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, !self.canvas.isZooming, !self.canvas.isZoomBouncing, !self.canvas.isTracking, !self.canvas.isDecelerating else { return }
            let now = self.canvas.contentOffset, rest = self.within(now)
            if hypot(rest.x - now.x, rest.y - now.y) > 0.5 { self.canvas.setContentOffset(rest, animated: true) } else { self.strip?.came(self) }
        }
    }

    // MARK: What the AI points at

    /// - Parameter slowly: they come and go while one looks.
    func show(_ new: [Remark], slowly: Bool = true) {
        guard new.map(\.id) != signs.map(\.remark.id) else { return }
        for sign in signs where !new.contains(where: { $0.id == sign.remark.id }) { sign.leave(slowly: slowly) }
        signs.removeAll { sign in !new.contains { $0.id == sign.remark.id } }
        let more = new.filter { one in !signs.contains { $0.remark.id == one.id } }
        guard !more.isEmpty else { return }
        layoutIfNeeded()
        let zoom = canvas.zoomScale, page = CGRect(origin: .zero, size: size)
        // Glasses may lie over the top of the page where it begins, and the buttons below them over its corners.
        let top = slack / zoom, corner = CGSize(width: 120 / zoom, height: TopBar.low / zoom)
        let corners = [0, size.width - corner.width].map { CGRect(origin: CGPoint(x: $0, y: top), size: corner) }
        let glass = Phone.here ? [] : corners + [CGRect(x: 0, y: 0, width: size.width, height: top)]
        let taken = drawing.strokes.map(\.renderBounds) + pictures.map(\.box) + things.map(\.box) + glass
        for one in more {
            let sign = RemarkSign(one, dark: dark) { [weak self] in self?.strip?.desk?.remove(one) }
            // No light lies over the words of another one.
            shine.layer.insertSublayer(sign.light, at: 0)
            shine.addSubview(sign.words)
            marks.layer.addSublayer(sign.arrow)
            signs.append(sign)
            if slowly { sign.appear() }
        }
        // All of them once more: none may lie over another one's place.
        var others = new.map(\.box)
        for sign in signs { others.append(sign.settle(on: page, zoom: zoom, fit: fit, taken: taken, others: others)) }
        laySigns()
    }

    /// The page has another size on the screen, and the words keep theirs.
    private func laySigns() {
        guard !signs.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sign in signs { sign.lay(canvas.zoomScale, fit: fit) }
        CATransaction.commit()
    }

    /// A tap on the words of a mark puts it away, and nothing else happens. Whether there were any.
    func putAway(at point: CGPoint) -> Bool {
        guard let sign = signs.last(where: { $0.place.contains(point) }) else { return away.place.contains(point) && away.time.timeIntervalSinceNow > -0.4 }
        away = (sign.place, .now)
        strip?.desk?.remove(sign.remark)
        return true
    }

    /// The same for the dot of a pen, unless it belongs to what was written just before it.
    private func putsAway(_ new: PKStroke, _ pause: TimeInterval) -> Bool {
        guard pause > 1.5, !signs.isEmpty || away.time.timeIntervalSinceNow > -0.4, Stroke.isTap(new, zoom: canvas.zoomScale) else { return false }
        let box = new.renderBounds
        return putAway(at: CGPoint(x: box.midX, y: box.midY))
    }

    // MARK: Paper and pictures

    /// - Parameter fresh: other ink comes right after it.
    func lay(_ sheet: Sheet, _ tint: Tint, fresh: Bool = false) {
        // What is printed is white, and so is a whiteboard.
        darken(tint == .dark && source == nil && !board, fresh)
        // Nothing of it is seen on a whiteboard or under a print.
        let size = squares.isHidden ? Paper.size : size
        guard sheet != self.sheet || tint != hue || size != lined else { return }
        (self.sheet, hue, lined) = (sheet, tint, size)
        let (thin, strong) = sheet.paths(size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        (squares.path, filled.path) = (thin, strong)
        squares.strokeColor = (sheet == .music ? tint.strong : tint.thin).cgColor
        filled.fillColor = tint.strong.cgColor
        CATransaction.commit()
    }

    /// PencilKit shows ink in other colours where the canvas is dark. What the app draws itself goes along with it.
    private func darken(_ on: Bool, _ fresh: Bool) {
        paper.backgroundColor = board ? .clear : (on ? Tint.dark : .blue).ground
        guard on != dark else { return }
        merge()
        bare()
        dark = on
        for sign in signs { sign.words.wear(on) }
        canvas.overrideUserInterfaceStyle = on ? .dark : .light
        holder.dark = on
        (line.fillColor, line.strokeColor) = (Ink.mark(on).withAlphaComponent(0.06).cgColor, Ink.mark(on).cgColor)
        show(things)
        if let (thing, field) = writing { field.textColor = thing.ink(on) }
        self.tint()
        guard !fresh, known > 0 else { return }
        // What was still being drawn in the old colours would stay like that, white ink on white paper too: to the canvas
        // it is the same ink. So it gets something else in between.
        let all = canvas.drawing
        quiet = true
        canvas.drawing = Self.dot
        set(all)
    }

    /// The middle of what is seen of the page.
    var middle: CGPoint { CGPoint(x: seen.midX, y: seen.midY) }

    /// What is seen of the page, or all of it.
    private var seen: CGRect {
        let zoom = canvas.zoomScale, whole = CGRect(origin: .zero, size: size)
        let seen = canvas.convert(bounds.inset(by: UIEdgeInsets(top: head, left: 0, bottom: 0, right: 0)), from: self).applying(CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom)).intersection(whole)
        return seen.isNull ? whole : seen
    }

    /// Lies on its long side or on its short one from now on. What would be cut off gets smaller, all of it together.
    func turn(wide: Bool) {
        bareAll()
        let ink = canvas.drawing, size = wide ? Paper.wide : Paper.size
        var used = ink.strokes.isEmpty ? CGRect.null : ink.bounds
        for box in pictures.map(\.box) + things.map(\.box) { used = used.union(box) }
        let part = used.isNull ? 1 : min(1, size.width / max(used.maxX, 1), size.height / max(used.maxY, 1)), move = CGAffineTransform(scaleX: part, y: part)
        guard part < 1 else { return turn(wide, ink, pictures, things) }
        turn(wide, ink.transformed(using: move), pictures.map { picture in
            var picture = picture
            picture.box = picture.box.applying(move)
            return picture
        }, things.map { thing in
            var thing = thing
            (thing.box, thing.letters) = (thing.box.applying(move), thing.letters * part)
            return thing
        })
    }

    /// Undo brings all of it back at once.
    private func turn(_ wide: Bool, _ ink: PKDrawing, _ pictures: [Picture], _ things: [Thing]) {
        guard let strip, let desk = strip.desk else { return }
        let old = (wide: size == Paper.wide, ink: canvas.drawing, pictures: self.pictures, things: self.things)
        let apart = CommandLine.arguments.contains("ring") || CommandLine.arguments.contains("ownhand")
        if apart { canvas.undo.groupsByEvent = false; canvas.undo.beginUndoGrouping() }
        defer { if apart { canvas.undo.endUndoGrouping() } }
        canvas.undo.registerUndo(withTarget: self) { page in
            page.bareAll()
            page.turn(old.wide, old.ink, old.pictures, old.things)
        }
        UIView.transition(with: strip, duration: 0.3, options: StripView.fade) {
            desk.shape(self.id, wide: wide)
            self.cut(to: wide ? Paper.wide : Paper.size)
            if let sheet = self.sheet { self.lay(sheet, self.hue) }
            self.show(pictures)
            self.show(things)
            self.loose = true
            if !self.down {
                self.measure()
                self.canvas.zoomScale = self.fit
                self.settle()
                self.canvas.contentOffset = self.within(CGPoint(x: -self.canvas.contentInset.left, y: self.start))
            }
            // Below each other, the strip lays all of them out anew, as near as they were.
            strip.reshaped()
            self.set(ink)
        }
        if pictures != old.pictures { desk.setPictures(pictures, on: id) }
        if things != old.things { desk.setThings(things, on: id) }
        desk.changed(self)
    }

    /// Nothing is selected, in the hand or on its way to the canvas any more.
    private func bareAll() {
        letGo()
        deselect()
        merge()
        bare()
    }

    private func show(_ new: [Picture]) {
        guard let book = strip?.desk?.notebook else { return }
        for (id, view) in shown where !new.contains(where: { $0.id == id }) {
            view.removeFromSuperview()
            shown[id] = nil
        }
        let part = Picture.part(new)
        for picture in new {
            let view = shown[picture.id] ?? {
                let view = UIImageView()
                paper.addSubview(view)
                shown[picture.id] = view
                return view
            }()
            view.frame = picture.box
            // Drawn anew when it has grown.
            if view.image.map({ picture.box.width > $0.size.width * 1.5 }) ?? true { draw(picture, part, on: view, book) }
        }
        pictures = new
        tint()
    }

    private func draw(_ picture: Picture, _ part: Double, on view: UIImageView, _ book: UUID) {
        if let ready = picture.ready(part) { return view.image = ready }
        coming.insert(picture.id)
        Self.photos.async { [weak self, weak view] in
            let image = autoreleasepool { picture.image(book, part) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.coming.remove(picture.id)
                guard let view, self.shown[picture.id] === view else { return }
                view.image = image
                self.tint()
            }
        }
    }

    /// Changes the pictures so that undo brings the old ones back.
    private func set(_ new: [Picture]) {
        let old = pictures
        guard new != old else { return }
        let apart = CommandLine.arguments.contains("ring") || CommandLine.arguments.contains("ownhand")
        if apart { canvas.undo.groupsByEvent = false; canvas.undo.beginUndoGrouping() }
        defer { if apart { canvas.undo.endUndoGrouping() } }
        canvas.undo.registerUndo(withTarget: self) { page in
            page.letGo()
            page.set(old)
        }
        show(new)
        strip?.desk?.setPictures(new, on: id)
    }

    func add(_ picture: Picture) {
        letGo()
        set(pictures + [picture])
        hold(picture.id)
    }

    /// The one on top.
    private func picture(at point: CGPoint) -> Picture? { pictures.last { $0.box.contains(point) } }

    /// A finger that doesn't write takes a picture into the hand.
    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard held == nil, writing == nil, chosen.range == nil, strip?.fingers == false, tool != nil else { return }
        let point = spot(tap.location(in: canvas))
        if let ghost, ghost.box.contains(point) { return keepGhost() }
        if !putAway(at: point), !peel(at: point), !take(at: point) { drop(at: point) }
    }

    /// Takes the shape or the picture at a point into the hand.
    private func take(at point: CGPoint) -> Bool {
        guard let id = thing(at: point)?.id ?? picture(at: point)?.id else { return false }
        hold(id)
        return true
    }

    /// The tape first, as it lies on top. Without the tool for it, it is only lifted.
    private func thing(at point: CGPoint) -> Thing? { (tool == .tape ? things.last { $0.tape != nil && $0.holds(point) } : nil) ?? things.last { $0.tape == nil && $0.comment == nil && $0.holds(point) } }

    // MARK: Tape

    private func tape(at point: CGPoint) -> Thing? { things.last { $0.tape != nil && $0.holds(point) } }

    /// Opens the comment at a point. Else it lifts the tape there, or lays it down again; its own tool takes it into the
    /// hand instead. False, if there is neither.
    func peel(at point: CGPoint) -> Bool {
        if held == nil, let pin = pin(at: point) {
            open(pin)
            return true
        }
        guard tool != .tape, held == nil, let tape = tape(at: point) else { return false }
        if let peeled, peeled.id == tape.id, peeled.time.timeIntervalSinceNow > -0.4 { return true }
        peeled = (tape.id, .now)
        if raised.remove(tape.id) == nil { raised.insert(tape.id) }
        if let view = thingViews[tape.id] {
            UIView.transition(with: view, duration: 0.2, options: .transitionCrossDissolve) {
                view.show(tape, dark: self.dark, lifted: self.raised.contains(tape.id))
                view.layer.displayIfNeeded()
            }
        }
        return true
    }

    /// The touch of the tape: a strip from where it began to where it is. A tap takes one into the hand.
    private func unroll() {
        guard let first = loop.points.first, let last = loop.points.last, let desk = strip?.desk else { return }
        let start = spot(first), still = loop.points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < 10 }
        let new = Thing(tape: Pen.width(.tape), from: start, to: Tape.straight(start, spot(last)), color: desk.ink(of: .tape))
        switch loop.state {
        case .began:
            strip?.hold(true, by: self)
            window?.endEditing(true)
        case .changed:
            guard !still else { return }
            if sketch.superview == nil { tapes.addSubview(sketch) }
            sketch.show(new, dark: dark)
        case .ended:
            strip?.hold(false)
            sketch.removeFromSuperview()
            if still { _ = take(at: start) } else { set(things + [new]) }
        default:
            strip?.hold(false, meant: !loop.parted)
            sketch.removeFromSuperview()
        }
    }

    // MARK: Comments

    /// The one on top. Its sign is as large at every zoom.
    private func pin(at point: CGPoint) -> Thing? {
        let wide = Thing.pin * PinView.part(canvas.zoomScale), edge = 7 / max(canvas.zoomScale, 0.01)
        return (things + [begun].compactMap { $0 }).last { $0.comment != nil && CGRect(x: $0.tip.x, y: $0.tip.y - wide, width: wide, height: wide).insetBy(dx: -edge, dy: -edge).contains(point) }
    }

    private func showPins() {
        let all = (things + [begun].compactMap { $0 }).filter { $0.comment != nil }
        for (id, view) in pinViews where !all.contains(where: { $0.id == id }) {
            view.removeFromSuperview()
            pinViews[id] = nil
        }
        for one in all {
            let id = one.id, view = pinViews[id] ?? PinView { [weak self] in if let self, let one = self.things.first(where: { $0.id == id }) { self.open(one) } }
            pinViews[id] = view
            pins.addSubview(view)
            view.show(one, dark: dark)
        }
        layPins()
    }

    private func layPins() { for view in pinViews.values { view.lay(canvas.zoomScale) } }

    /// From outside, such as what a teacher wrote.
    func lay(_ new: [Thing]) {
        letGo()
        set(new)
    }

    /// A tap of the tool where no comment is.
    private func comment(at point: CGPoint) {
        guard strip?.opens(self) == true else { return }
        let size = handy(Thing.pin)
        let new = Thing(Comment(by: .me), "", at: Thing.tip(point, on: self.size), size: size)
        begun = new
        showPins()
        open(new)
    }

    private func open(_ one: Thing) {
        // Several gestures hear of one tap.
        if let opened, opened.id == one.id, opened.time.timeIntervalSinceNow > -0.4 { return }
        guard let comment = one.comment, let window, let view = pinViews[one.id] else { return }
        opened = (one.id, .now)
        window.endEditing(true)
        let page = id, reads = strip?.desk?.reading != false
        let way: CommentCard.Way = begun?.id == one.id ? .new : reads ? .read : comment.teacher ? .teacher : .mine
        let card = CommentWindow(one, comment, way) { [weak self] words in
            if way == .new || way == .mine { self?.jot(words, in: one, on: page) }
        } remove: { [weak self] in
            guard let self, self.id == page else { return }
            self.set(self.things.filter { $0.id != one.id })
        }
        let place = view.convert(view.bounds, to: nil)
        Front.show(card) { _ in place }
    }

    /// What was written in a comment. One without words goes away.
    private func jot(_ said: String, in one: Thing, on page: UUID) {
        let words = said.trimmingCharacters(in: .whitespacesAndNewlines)
        var new = one
        new.words = words
        guard page == id else {
            // Another page is here by now.
            guard let desk = strip?.desk, !words.isEmpty, desk.holds(page) else { return }
            let there = desk.things(page)
            return desk.setThings(there.contains { $0.id == one.id } ? there.map { $0.id == one.id ? new : $0 } : there + [new], on: page)
        }
        if begun?.id == one.id {
            // While the app is only left for a moment, it stays open.
            if words.isEmpty, UIApplication.shared.applicationState != .active { return }
            begun = nil
            if words.isEmpty { showPins() } else { set(things + [new]) }
        } else if let index = things.firstIndex(where: { $0.id == one.id }), things[index].words != words {
            var all = things
            if words.isEmpty { all.remove(at: index) } else { all[index].words = words }
            set(all)
        }
    }

    /// The touch of the tool for comments: a tap writes one, and one that is there can be carried.
    private func pinUp() {
        guard let first = loop.points.first, let last = loop.points.last else { return }
        let start = spot(first), end = spot(last), still = loop.points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < 10 }
        let one = things.first { $0.id == carried }
        func moved(_ one: Thing) -> CGPoint {
            let tip = Thing.tip(CGPoint(x: one.tip.x + end.x - start.x, y: one.tip.y + end.y - start.y), on: size)
            return CGPoint(x: tip.x - one.tip.x, y: tip.y - one.tip.y)
        }
        switch loop.state {
        case .began:
            strip?.hold(true, by: self)
            window?.endEditing(true)
            carried = strip?.desk?.reading == false ? pin(at: start)?.id : nil
        case .changed:
            if !still, let one { pinViews[one.id]?.lay(canvas.zoomScale, shift: moved(one)) }
        case .ended:
            strip?.hold(false)
            carried = nil
            if still, one == nil { comment(at: end) } else if !still, let one {
                let by = moved(one)
                set(things.map {
                    var new = $0
                    if new.id == one.id { new.box = new.box.offsetBy(dx: by.x, dy: by.y) }
                    return new
                })
            }
        default:
            strip?.hold(false, meant: !loop.parted)
            carried = nil
            layPins()
        }
    }

    // MARK: Words that were said

    /// So many points of the page as this is on the screen, on a whiteboard that may be far away.
    func handy(_ wide: Double) -> Double { board ? wide / min(max(canvas.zoomScale, 0.05), 2) : wide }

    /// Lays words where one is looking, below what is there, and leaves them in the hand.
    func lay(words: String) {
        guard let desk = strip?.desk else { return }
        letGo()
        var new = Thing(.text, from: .zero, to: CGPoint(x: 40, y: 32), color: desk.shade)
        (new.words, new.letters) = (words, handy(24))
        new.grow()
        while new.letters > 8, new.box.height > size.height * 0.7 {
            new.letters *= 0.9
            new.grow()
        }
        let seen = seen, box = new.box.size, x = min(max(seen.midX - box.width / 2, 20), max(size.width - box.width - 20, 0))
        let taken = (drawing.strokes.map(\.renderBounds) + pictures.map(\.box) + things.map(\.box)).filter { $0.intersects(seen) }
        let free = stride(from: seen.minY + handy(24), through: seen.maxY - box.height - handy(24), by: handy(20)).first { y in
            let place = CGRect(origin: CGPoint(x: x, y: y), size: box)
            return !taken.contains { $0.intersects(place) } && (printed == nil || tone?.empty(place) == true)
        }
        new.box.origin = CGPoint(x: x, y: free ?? min(max(seen.midY - box.height / 2, 0), max(size.height - box.height, 0)))
        set(things + [new])
        hold(new.id)
    }

    // MARK: Shapes, notes and words

    private func show(_ new: [Thing]) {
        for (id, view) in thingViews where !new.contains(where: { $0.id == id }) {
            view.removeFromSuperview()
            thingViews[id] = nil
        }
        for thing in new where thing.comment == nil {
            let view = thingViews[thing.id] ?? ThingView()
            thingViews[thing.id] = view
            // In their order, over the pictures.
            (thing.tape == nil ? paper : tapes).addSubview(view)
            var one = thing
            // As large as what is being typed in it needs.
            if let typed = writing?.thing, typed.id == thing.id { (one.words, one.letters, one.box, one.table) = (typed.words, typed.letters, typed.box, typed.table) }
            view.show(one, dark: dark, lifted: raised.contains(thing.id))
        }
        things = new
        showPins()
    }

    /// Changes them so that undo brings the old ones back. Words without a letter can't be seen: they aren't kept, and no
    /// step is only about them.
    ///
    /// `alone`: a step of its own, whatever else comes of the same touch.
    private func set(_ new: [Thing], alone: Bool = false) {
        guard new != things else { return }
        let old = things.filter { !$0.blank }, kept = new.filter { !$0.blank }
        show(new)
        guard kept != old else { return }
        let undo = canvas.undo, own = alone && undo.groupingLevel == 0 && !undo.isUndoing && !undo.isRedoing
        // Never close a group that the system has opened for this touch: the next step within it would stop the app.
        if own {
            undo.groupsByEvent = false
            undo.beginUndoGrouping()
        }
        undo.registerUndo(withTarget: self) { page in
            page.letGo()
            page.set(old)
        }
        if own {
            undo.endUndoGrouping()
            undo.groupsByEvent = true
        }
        strip?.desk?.setThings(kept, on: id)
    }

    private func change(_ id: UUID?, alone: Bool = false, _ change: (inout Thing) -> Void) {
        guard let index = things.firstIndex(where: { $0.id == id }) else { return }
        var new = things
        change(&new[index])
        set(new, alone: alone)
        if writing?.thing.id == id {
            writing?.thing.color = new[index].color
            writing?.field.textColor = new[index].ink(dark)
            note()
        }
        placeHolder()
        choices()
    }

    /// The touch of a tool that lays something down: a shape grows with it, a tap lays a note or words.
    private func layDown() {
        guard let first = loop.points.first, let last = loop.points.last, let desk = strip?.desk else { return }
        let start = spot(first), end = spot(last), still = loop.points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < 10 }
        let kind: Thing.Kind = tool == .note ? .note : tool == .text ? .text : desk.shape
        switch loop.state {
        case .began:
            strip?.hold(true, by: self)
            window?.endEditing(true)
        case .changed:
            guard !still, kind != .text else { return }
            if sketch.superview == nil { paper.addSubview(sketch) }
            sketch.show(Thing(kind, from: start, to: end, color: kind == .note ? desk.light : desk.shade, bare: desk.canvas), dark: dark)
        case .ended:
            strip?.hold(false)
            sketch.removeFromSuperview()
            if still || kind == .text {
                if !take(at: end) { drop(at: end) }
            } else {
                let new = Thing(kind, from: start, to: end, color: kind == .note ? desk.light : desk.shade, bare: desk.canvas)
                set(things + [new])
                hold(new.id)
                if kind == .note { write(new) }
            }
        default:
            strip?.hold(false, meant: !loop.parted)
            sketch.removeFromSuperview()
        }
    }

    /// A tap where nothing is: a note, or a place to write.
    private func drop(at point: CGPoint) {
        if tool == .comment { return comment(at: point) }
        guard let desk = strip?.desk, strip?.opens(self) == true, tool == .note || tool == .text else { return }
        var new = tool == .note ? Thing(.note, from: CGPoint(x: point.x - 100, y: point.y - 100), to: CGPoint(x: point.x + 100, y: point.y + 100), color: desk.light)
            : Thing(.text, from: point, to: CGPoint(x: point.x + 40, y: point.y + 32), color: desk.shade)
        if new.kind == .text { new.box.origin.y -= 16 }
        set(things + [new])
        hold(new.id)
        write(new)
    }

    /// Lets the words of a shape be written, right where they stand.
    func write(_ thing: Thing, _ cell: Int = 0) {
        guard held == thing.id, writing == nil, !thing.kind.thin else { return }
        self.cell = cell
        let table = thing.table
        let field = Inlay()
        field.holder = holder
        field.backgroundColor = .clear
        field.textColor = thing.ink(dark)
        field.tintColor = Ink.mark(dark && thing.kind != .note)
        field.textAlignment = table.map { thing.cellSide($0.words(cell / $0.columns, cell % $0.columns)) } ?? thing.side
        field.textContainerInset = .zero
        field.textContainer.lineFragmentPadding = 0
        field.text = table.map { $0.words(cell / $0.columns, cell % $0.columns) } ?? thing.words
        field.delegate = self
        field.accessibilityIdentifier = "words"
        writing = (thing, field)
        if table != nil { thingViews[thing.id]?.open = cell } else { thingViews[thing.id]?.writes = true }
        // The keyboard takes the lower half of the screen: the words go above it.
        let part = table == nil ? thing.box : thing.cell(cell)
        let zoom = canvas.zoomScale, low = place(of: part).maxY, room = head + (bounds.height - head) * 0.42
        if low > room {
            lifts = bounds.height - room
            settle()
            canvas.contentOffset.y += min(low - room, max(0, part.minY * zoom - canvas.contentOffset.y - head - 60))
        }
        addSubview(field)
        layField()
        field.becomeFirstResponder()
        strip?.desk?.undoChanged()
    }

    /// Where the words are typed. For words alone it is larger than they are, as they can still get longer. What sticks out of
    /// the thing in the hand is touched all the same: its corner, the bin and the menu.
    private final class Inlay: UITextView {
        weak var holder: Holder?
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            super.point(inside: point, with: event) && holder.map { $0.superview != nil && $0.sticks(out: convert(point, to: $0)) } != true
        }
    }

    /// Words were typed or only begun, and undo can take that back although it is no step yet.
    var typed: Bool { writing.map { now in now.thing.blank || now.thing.words != things.first { $0.id == now.thing.id }?.words } ?? false }

    /// Puts the field where the words of its shape stand.
    private func layField() {
        guard let (thing, field) = writing else { return }
        let zoom = canvas.zoomScale
        if let table = thing.table {
            let place = place(of: thing.cellRoom(cell)), side = thing.cellSide(field.text)
            field.font = thing.cellFont(cell / table.columns, zoom)
            if field.textAlignment != side { field.textAlignment = side }
            field.frame = place
            field.contentInset.top = max(0, (place.height - field.sizeThatFits(CGSize(width: place.width, height: .greatestFiniteMagnitude)).height) / 2)
            return
        }
        field.font = .systemFont(ofSize: thing.fitting * zoom, weight: thing.kind == .text ? .regular : .medium)
        var place = place(of: thing.room)
        // Words alone may still get longer. They stand where they will be afterwards.
        if thing.kind == .text {
            let wide = max(place.width, 640 * max(thing.letters / 24, 1) * zoom)
            place = CGRect(x: thing.side == .right ? place.maxX - wide : place.minX, y: place.minY, width: wide, height: place.height + 40 * zoom)
        }
        if field.textAlignment != thing.side { field.textAlignment = thing.side }
        field.frame = place
        guard thing.kind != .text else { return }
        let high = field.sizeThatFits(CGSize(width: place.width, height: .greatestFiniteMagnitude)).height
        field.contentInset.top = max(0, (place.height - high) / 2)
    }

    /// A moment after the last letter.
    private func noteSoon() {
        noting?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.note() }
        noting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    /// Keeps what was typed so far, while one goes on typing: the app may be left with the keyboard still up, and the
    /// system may close it then. For undo all of it is one step, once the keyboard goes.
    func note() {
        guard let thing = writing?.thing, let index = things.firstIndex(where: { $0.id == thing.id }) else { return }
        var all = things
        (all[index].words, all[index].letters, all[index].box, all[index].table) = (thing.words, thing.letters, thing.box, thing.table)
        all.removeAll(where: \.blank)
        if let desk = strip?.desk, desk.things(id) != all { desk.setThings(all, on: id) }
    }

    func textViewDidChange(_ field: UITextView) {
        if let table = writing?.thing.table {
            writing?.thing.table?.cells[cell / table.columns][cell % table.columns] = field.text
            writing?.thing.arrange(cell / table.columns)
            if let thing = writing?.thing { thingViews[thing.id]?.show(thing, dark: dark) }
        } else {
            writing?.thing.words = field.text
            writing?.thing.grow()
        }
        placeHolder()
        layField()
        noteSoon()
        strip?.desk?.undoChanged()
    }

    func textViewDidEndEditing(_ field: UITextView) {
        guard field === writing?.field else { return }
        note()
        guard var thing = writing?.thing else { return }
        writing = nil
        field.removeFromSuperview()
        if let old = things.first(where: { $0.id == thing.id }), let new = thing.table, var cells = old.table?.cells {
            if old.table?.rows == new.rows, old.table?.columns == new.columns {
                cells = new.cells
            } else {
                // It got more rows or others meanwhile, from the AI for example. Only what was typed goes into it.
                let row = cell / new.columns, column = cell % new.columns
                if cells.indices.contains(row), cells[row].indices.contains(column) { cells[row][column] = new.words(row, column) }
                thing = old
                thing.table?.cells = cells
                thing.arrange(row)
            }
            // The columns of a table share its width as the new words need it, unless something is written by hand in it.
            if cells != old.table?.cells, !canvas.drawing.strokes.contains(where: { $0.renderBounds.intersects(thing.box) }) { thing = old.filled(cells) }
        }
        if lifts > 0 {
            lifts = 0
            settle()
            let rest = within(canvas.contentOffset)
            if rest != canvas.contentOffset { canvas.setContentOffset(rest, animated: true) }
        }
        thingViews[thing.id]?.writes = false
        thingViews[thing.id]?.open = nil
        if thing.blank {
            if held == thing.id { letGo() }
            set(things.filter { $0.id != thing.id })
            strip?.desk?.undoChanged()
            return
        }
        // Also when the same tap goes on and throws the note away: undo brings it back with its words.
        change(thing.id, alone: true) { ($0.words, $0.letters, $0.box, $0.table) = (thing.words, thing.letters, thing.box, thing.table) }
    }

    /// What can be done with the shape in the hand.
    private func choices() {
        guard let thing = things.first(where: { $0.id == held }) else {
            holder.choices = nil
            return
        }
        let id = thing.id, tape = thing.tape != nil, hexes = tape ? Tape.colours : (thing.kind == .note ? strip?.desk?.lights : strip?.desk?.inks) ?? Ink.first
        let colours = hexes.map { hex in
            UIAction(title: "", image: UIImage(systemName: thing.color == hex ? "checkmark.circle.fill" : "circle.fill")?.withTintColor(Ink.color(hex, dark: dark && thing.kind != .note && !tape), renderingMode: .alwaysOriginal)) { [weak self] _ in self?.change(id) { $0.color = hex } }
        }
        let palette = UIMenu(options: [.displayInline, .displayAsPalette], children: colours)
        var rest: [UIMenuElement] = []
        if !thing.kind.thin { rest.append(UIAction(title: String(localized: "Write in it"), image: UIImage(systemName: "character.cursor.ibeam")) { [weak self] _ in if let self, let thing = self.things.first(where: { $0.id == id }) { self.write(thing) } }) }
        if thing.table != nil {
            rest.append(UIAction(title: String(localized: "Add a row"), image: UIImage(systemName: "rectangle.split.1x2")) { [weak self] _ in
                guard let self else { return }
                written()
                // At the end of the page it goes up: nobody would see the new row.
                change(id) { [size] in
                    $0.addRow()
                    $0.box.origin.y = max(min($0.box.minY, size.height - $0.box.height), 0)
                }
            })
            rest.append(UIAction(title: String(localized: "Add a column"), image: UIImage(systemName: "rectangle.split.2x1")) { [weak self] _ in
                self?.written()
                self?.change(id) { $0.addColumn() }
            })
        }
        rest.append(UIAction(title: String(localized: "Duplicate"), image: UIImage(systemName: "plus.square.on.square")) { [weak self] _ in self?.double(id) })
        rest.append(UIAction(title: String(localized: "To the back"), image: UIImage(systemName: "square.3.layers.3d.bottom.filled")) { [weak self] _ in
            guard let self, let thing = self.things.first(where: { $0.id == id }) else { return }
            self.set([thing] + self.things.filter { $0.id != id })
        })
        holder.choices = UIMenu(children: [palette] + rest)
    }

    /// The words that are being written are done: what comes next changes the same shape.
    private func written() {
        guard let field = writing?.field else { return }
        field.resignFirstResponder()
        // A field that never got the keyboard doesn't tell that it ends, and nothing else could be written here afterwards.
        if writing?.field === field { textViewDidEndEditing(field) }
    }

    private func double(_ id: UUID) {
        written()
        guard var new = things.first(where: { $0.id == id }) else { return }
        new.id = UUID()
        new.box = new.box.offsetBy(dx: 30, dy: 30)
        letGo()
        set(things + [new])
        hold(new.id)
    }

    /// Nothing is written while a picture or a shape is in the hand. The page may have been turned while it was drawn: there
    /// nothing would put it down again, and no page would turn any more.
    func hold(_ id: UUID) {
        deselect()
        guard strip?.opens(self) != false else { return }
        held = id
        let thing = things.first { $0.id == id }
        holder.free = thing.map { $0.kind != .text } ?? false
        choices()
        canvas.addSubview(holder)
        placeHolder()
        canvas.drawingGestureRecognizer.isEnabled = false
        if using { canvasViewDidEndUsingTool(canvas) }
        pen.isEnabled = false
        loop.isEnabled = false
        canvas.isScrollEnabled = false
        strip?.holding(true, self)
    }

    func letGo() {
        guard held != nil else { return }
        // It stays where it was just being carried to.
        if holder.moves { move(holder.frame, true) }
        written()
        held = nil
        holder.choices = nil
        holder.removeFromSuperview()
        canvas.isScrollEnabled = true
        canvas.pinchGestureRecognizer?.isEnabled = true
        strip?.holding(false, self)
        lend(tool == .lasso)
    }

    /// Something was touched, in the window. Beside the picture it is put down.
    func touched(_ point: CGPoint) {
        if !rubs { ring.path = nil }
        // The words that are being written are touched too, to set the cursor.
        if let field = writing?.field, field.bounds.contains(field.convert(point, from: nil)) { return }
        guard held != nil, !holder.point(inside: holder.convert(point, from: nil), with: nil) else { return }
        // Not while this touch is still going on, or it would write. And not when it is the palm, below a Pencil that carries it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { if !self.holder.touched { self.letGo() } }
    }

    /// The shape in the hand, with the words that are being written in it.
    private var inHand: Thing? { writing.flatMap { $0.thing.id == held ? $0.thing : nil } ?? things.first { $0.id == held } }

    private func placeHolder() {
        guard let box = pictures.first(where: { $0.id == held })?.box ?? inHand?.box else { return }
        let zoom = canvas.zoomScale
        holder.frame = CGRect(x: box.minX * zoom, y: box.minY * zoom, width: box.width * zoom, height: box.height * zoom)
    }

    private func move(_ frame: CGRect, _ last: Bool) {
        let zoom = canvas.zoomScale
        var box = CGRect(x: frame.minX / zoom, y: frame.minY / zoom, width: frame.width / zoom, height: frame.height / zoom)
        // Not larger than the page, and never out of it with its middle.
        let part = min(1, size.width / box.width, size.height / box.height)
        box.size = CGSize(width: box.width * part, height: box.height * part)
        box.origin = CGPoint(x: min(max(box.minX, -box.width / 2), size.width - box.width / 2), y: min(max(box.minY, -box.height / 2), size.height - box.height / 2))
        holder.frame = CGRect(x: box.minX * zoom, y: box.minY * zoom, width: box.width * zoom, height: box.height * zoom)
        if let index = pictures.firstIndex(where: { $0.id == held }) {
            shown[pictures[index].id]?.frame = box
            guard last else { return }
            var new = pictures
            new[index].box = box
            set(new)
        } else if var thing = inHand {
            // Words alone grow as a whole.
            if thing.kind == .text { thing.letters *= box.width / thing.box.width }
            let other = box.size != thing.box.size
            thing.box = box
            if other {
                thing.widen()
                thing.arrange()
            }
            thingViews[thing.id]?.show(thing, dark: dark, lifted: raised.contains(thing.id))
            // What is being written goes along.
            if writing != nil {
                writing?.thing = thing
                layField()
            }
            if last { change(thing.id) { ($0.words, $0.letters, $0.box, $0.table) = (thing.words, thing.letters, thing.box, thing.table) } }
        }
    }

    private func throwAway() {
        let gone = held
        window?.endEditing(true)
        letGo()
        set(pictures.filter { $0.id != gone })
        set(things.filter { $0.id != gone })
    }

    // MARK: Changed by the AI

    /// Waits until nobody writes, erases, draws a shape or carries something circled: each of these puts the ink back as
    /// it was before the AI came. Not for ever.
    func rests() async -> Bool {
        var free: Bool { !busy && rubbed == nil && lifted == nil && ![.began, .changed].contains(loop.state) }
        for _ in 0..<300 {
            if free { return true }
            try? await Task.sleep(for: .seconds(0.02))
            if Task.isCancelled { return false }
        }
        return free
    }

    /// Changes ink and things together, so that one undo takes both back.
    func edit(_ work: (PKDrawing, [Thing]) -> (ink: PKDrawing?, things: [Thing]?)) {
        bareAll()
        let old = canvas.drawing, new = work(old, things), both = new.ink != nil && new.things != nil
        // Begun for nothing, it would be a step of undo that does nothing.
        if both { canvas.undo.beginUndoGrouping() }
        if let ink = new.ink { put(ink, over: old) }
        if let things = new.things { set(things) }
        if both { canvas.undo.endUndoGrouping() }
    }

    // MARK: What may come next

    /// Whether lines are finished here: where somebody writes, and nothing else is going on.
    var foresees: Bool { tool?.writes == true && tool != .marker && !board && strip?.desk?.canvas != true && held == nil && picked == nil && writing == nil && strip?.page === self }

    /// Whether nothing is written or lies there.
    func free(_ box: CGRect) -> Bool {
        !drawing.strokes.contains { $0.renderBounds.intersects(box) } && !things.contains { $0.comment == nil && $0.box.intersects(box) } && !pictures.contains { $0.box.intersects(box) } && tone?.empty(box) != false
    }

    func foresee(_ strokes: [PKStroke]) {
        forget()
        let part = PKDrawing(strokes: strokes), box = part.bounds.insetBy(dx: -4, dy: -4), zoom = canvas.zoomScale
        let image = UIImageView(image: Export.ink(part, box, min(zoom * traitCollection.displayScale, 4000 / max(box.width, box.height)), dark: dark))
        image.frame = CGRect(x: box.minX * zoom, y: box.minY * zoom, width: box.width * zoom, height: box.height * zoom)
        image.alpha = 0
        canvas.addSubview(image)
        // A hand slips, and letters are thin.
        ghost = Ghost(strokes: strokes, box: box.insetBy(dx: -4, dy: -8), view: image)
        UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) { image.alpha = 0.34 }
    }

    func forget() {
        guard let old = ghost?.view else { return }
        ghost = nil
        UIView.animate(withDuration: 0.12, delay: 0, options: .allowUserInteraction) { old.alpha = 0 } completion: { _ in old.removeFromSuperview() }
    }

    /// It becomes ink like any other. One step of undo takes it back.
    private func keepGhost() {
        guard let strokes = ghost?.strokes else { return }
        merge()
        let old = canvas.drawing
        Foresight.shared.keeps(old.strokes.count + strokes.count)
        put(PKDrawing(strokes: old.strokes + strokes), over: old)
        forget()
    }

    // MARK: Writing

    /// Takes all ink off the page. Undo brings it back.
    func wipe() {
        deselect()
        merge()
        bare()
        let old = canvas.drawing
        guard !old.strokes.isEmpty else { return }
        fade(old.strokes)
        put(PKDrawing(), over: old)
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !quiet else { return }
        if stopped, canvas.drawing.strokes.count > known { return DispatchQueue.main.async { self.set(self.ink) } }
        dry = min(dry + 1, touches)
        let old = ink, new = canvas.drawing, strokes = new.strokes, more = strokes.count - known
        if more == 1, let last = strokes.last, let tool = canvas.tool as? PKInkingTool { Tip.learn(last, tool) }
        let pause = -wrote.timeIntervalSinceNow
        wrote = .now
        if tool?.writes == true, more == 1, let last = strokes.last, let act = meaning(of: last, among: Array(strokes.dropLast()), after: pause) {
            // As if it had never been written.
            quiet = true
            return DispatchQueue.main.async {
                self.set(PKDrawing(strokes: Array(self.canvas.drawing.strokes.dropLast())))
                act(self)
                self.strip?.desk?.changed(self)
            }
        }
        save(strokes.suffix(max(more, 0)))
        (ink, known) = (new, strokes.count)
        sift()
        if tool?.writes == true, more > 0 {
            written(more)
            Tally.did(tool == .marker ? "highlight" : "write")
        } else if erased != touches, more != 0 || new != old {
            // One touch of the eraser is one step, however often it changes the ink.
            erased = touches
            back(to: old)
        }
        deselect()
        strip?.desk?.changed(self)
    }

    /// A line that was written over a window. The canvas knows nothing of it.
    func write(_ touches: [Touched]) {
        guard let first = touches.first, let tool, tool.writes else { return }
        wrote = .now
        if Pen.owns(tool) {
            let wet = Wet(Line(Pen.feel(tool), zoom: canvas.zoomScale, lean: Pen.lean), PKInk(.pen, color: color), dark: dark)
            wet.add(touches.map { touch in
                var one = moment(touch)
                one.number = nil
                return one
            })
            wet.end()
            ground.addSublayer(wet.layer)
            return keep(wet)
        }
        guard let inking = canvas.tool as? PKInkingTool else { return }
        let tip = Tip(inking, first), nodes = touches.map { tip.point(at: spot(canvas.convert($0.at, from: nil)), $0.time - first.time) }
        // The line of these points begins and ends a little inside of them.
        let path = PKStrokePath(controlPoints: [nodes[0]] + nodes + [nodes[nodes.count - 1]], creationDate: .now)
        lay(PKStroke(ink: PKInk(inking.inkType, color: inking.color), path: path), 100)
    }

    /// Puts it on the page as soon as the page rests.
    private func lay(_ stroke: PKStroke, _ tries: Int) {
        guard !busy, lifted == nil else {
            if tries > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.lay(stroke, tries - 1) } }
            return
        }
        merge()
        deselect()
        let old = canvas.drawing
        put(PKDrawing(strokes: old.strokes + [stroke]), over: old)
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        touches += 1
        // The canvas shows a circle of its own, which goes with the eraser. The one from before it touched would stay behind.
        (using, ring.path) = (true, nil)
        chosen.drop()
        if tool == .eraser { bare() }
        strip?.hold(true, by: self)
        window?.endEditing(true)
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        using = false
        if exact == nil { strip?.hold(false) }
        dries()
    }

    /// A touch that came to nothing is never handed over. When a second finger has ended it, that is clear at once, and
    /// what the two of them mean doesn't have to wait.
    private func dries() {
        let last = touches
        DispatchQueue.main.async { [weak self] in
            guard let self, self.touches == last, self.strip?.pair == true else { return }
            self.dry = last
            self.strip?.desk?.wroteNothing()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.touches == last, self.dry < last else { return }
            self.dry = last
        }
    }

    // MARK: The eraser

    private func rub() {
        guard let last = loop.points.last else { return }
        let here = spot(last), half = (strip?.desk?.eraser ?? 32) / 2, whole = Eraser.kind == .stroke
        switch loop.state {
        case .began:
            strip?.hold(true, by: self)
            window?.endEditing(true)
            deselect()
            (rubbed, cut, left) = (nil, false, [])
        case .changed: break
        default:
            strip?.hold(false, meant: !loop.parted)
            return rubbedOut(!loop.parted)
        }
        circle(here)
        if rubbed == nil {
            // Not before the ink that was written last is there.
            guard !busy else { return }
            merge()
            bare()
            (rubbed, rubbing) = (canvas.drawing, here)
            left = canvas.drawing.strokes.map { ($0, $0.renderBounds) }
        }
        let from = rubbing
        rubbing = here
        let area = CGRect(x: min(from.x, here.x), y: min(from.y, here.y), width: abs(from.x - here.x), height: abs(from.y - here.y)).insetBy(dx: -half, dy: -half)
        var hit = false
        let rest = left.flatMap { one -> [(stroke: PKStroke, box: CGRect)] in
            guard whole || one.stroke.ink.inkType == .marker, one.box.intersects(area), let parts = Stroke.cut(one.stroke, from: from, to: here, half) else { return [one] }
            hit = true
            return whole ? [] : parts.map { ($0, $0.renderBounds) }
        }
        guard hit else { return }
        (cut, left) = (true, rest)
        thin()
    }

    /// The eraser is lifted. What a second finger has ended was never meant.
    private func rubbedOut(_ meant: Bool) {
        ring.path = nil
        if let rubbed, cut { if meant { put(PKDrawing(strokes: left.map(\.stroke)), over: rubbed) } else { set(rubbed) } }
        (rubbed, cut, left) = (nil, false, [])
    }

    /// Shows what the eraser has left, as often as the page can keep up.
    private func thin() {
        let now = CACurrentMediaTime()
        guard now >= thinning else {
            guard !thins else { return }
            thins = true
            return DispatchQueue.main.asyncAfter(deadline: .now() + thinning - now) { [weak self] in
                guard let self else { return }
                self.thins = false
                if self.rubbed != nil, self.cut { self.thin() }
            }
        }
        set(PKDrawing(strokes: left.map(\.stroke)))
        thinning = CACurrentMediaTime() + min((CACurrentMediaTime() - now) * 2, 0.3)
    }

    private func circle(_ at: CGPoint) {
        let wide = strip?.desk?.eraser ?? 32
        ring.path = CGPath(ellipseIn: CGRect(x: at.x - wide / 2, y: at.y - wide / 2, width: wide, height: wide), transform: nil)
    }

    /// The eraser shows how wide it is before it touches the page.
    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        guard !using, ![.began, .changed].contains(loop.state) else { return }
        let near = [.began, .changed].contains(hover.state)
        if tool == .eraser, near { circle(spot(hover.location(in: canvas))) } else { ring.path = nil }
        if tool == .laser, let desk = strip?.desk { desk.laser.hover(at: near ? hover.location(in: nil) : nil, desk.ink(of: .laser)) }
    }

    // MARK: The lasso

    /// Where a point of the screen is on the page.
    func spot(from view: UIView, _ point: CGPoint) -> CGPoint { spot(canvas.convert(point, from: view)) }
    /// Something under the finger can be taken into the hand.
    func holds(from view: UIView, _ point: CGPoint) -> Bool {
        let here = spot(from: view, point)
        return held != nil || writing != nil || holds(here) || thing(at: here) != nil || picture(at: here) != nil
    }

    private func spot(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x / canvas.zoomScale, y: point.y / canvas.zoomScale)
    }

    /// Its line belongs to it.
    private func holds(_ point: CGPoint) -> Bool {
        guard let path = picked?.path else { return false }
        return path.contains(point) || path.cgPath.copy(strokingWithWidth: 16 / canvas.zoomScale, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point)
    }

    func deselect() {
        if let lifted {
            set(lifted.before)
            lifted.image.removeFromSuperview()
            self.lifted = nil
        }
        offering?.cancel()
        if picked != nil || chosen.range != nil { menu.dismissMenu() }
        chosen.drop()
        picked = nil
        dim()
        line.removeAllAnimations()
        line.path = nil
        if lent { lend(false) }
        guard renews else { return }
        renews = false
        DispatchQueue.main.async { self.strip?.useTool() }
    }

    /// What a touch does was decided when it came down, whatever tool is chosen meanwhile.
    private enum Work { case rub, tape, comment, lay, loop }
    private var work: Work?

    @objc private func looped() {
        let meant: Work = rubs ? .rub : tool == .tape ? .tape : tool == .comment ? .comment : lays ? .lay : .loop
        let work = loop.state == .began ? meant : self.work ?? meant
        self.work = works ? work : nil
        if work == .rub { return rub() }
        guard let first = loop.points.first, let last = loop.points.last else { return }
        let start = spot(first), end = spot(last)
        let still = loop.points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < 8 }
        if loop.state == .began { onWords = signs.contains { $0.place.contains(start) } }
        // If such a tap was inside of what is circled, that stays circled.
        if loop.state == .ended, still, onWords {
            if picked == nil { line.path = nil }
            strip?.hold(false)
            _ = putAway(at: end)
            return
        }
        if loop.state == .began { onTape = tape(at: start) != nil || pin(at: start) != nil }
        if loop.state == .ended, still, onTape, peel(at: end) {
            if picked == nil { line.path = nil }
            strip?.hold(false)
            return
        }
        switch work {
        case .tape: return unroll()
        case .comment: return pinUp()
        case .lay: return layDown()
        default: break
        }
        switch loop.state {
        case .began:
            strip?.hold(true, by: self)
            window?.endEditing(true)
            hadPicked = picked != nil
            offering?.cancel()
            carrying = holds(start)
            if !carrying {
                // For the pen this touch only lets go of what is circled.
                if lent { strip?.hold(false) }
                deselect()
            }
        case .changed:
            if carrying {
                if lifted != nil || !still, picked?.strokes.isEmpty == false { carry(by: CGPoint(x: end.x - start.x, y: end.y - start.y)) }
            } else {
                line.path = trace().cgPath
            }
        case .ended:
            strip?.hold(false)
            // The page was turned under it.
            if strip?.opens(self) == false { return deselect() }
            if carrying {
                if lifted == nil { present("picked", at: end) } else { drop() }
            } else if still {
                line.path = nil
                if !hadPicked, tool == .lasso, take(at: end) {
                } else if !hadPicked { offerPaste(at: end) }
            } else {
                let path = trace()
                path.close()
                select(path)
            }
        default:
            strip?.hold(false, meant: !loop.parted)
            deselect()
        }
    }

    /// The way of the touch, or the rectangle between where it began and where it is.
    private func trace() -> UIBezierPath {
        if strip?.desk?.free == true, tool == .lasso {
            let path = UIBezierPath()
            for (index, point) in loop.points.map(spot).enumerated() { if index == 0 { path.move(to: point) } else { path.addLine(to: point) } }
            return path
        }
        let ends = [loop.points.first, loop.points.last].compactMap { $0.map(spot) }
        guard ends.count == 2 else { return UIBezierPath() }
        return UIBezierPath(roundedRect: CGRect(origin: ends[0], size: .zero).union(CGRect(origin: ends[1], size: .zero)), cornerRadius: 3)
    }

    /// Takes the strokes that are mostly inside, or, if there are none, those the loop touches.
    /// Without any, the area itself is picked, to ask about it or to take a picture of it.
    private func select(_ path: UIBezierPath) {
        merge()
        let shape = path.cgPath, area = path.bounds
        let shares: [(Int, Double)] = canvas.drawing.strokes.enumerated().compactMap { index, stroke in
            guard stroke.renderBounds.intersects(area) else { return nil }
            let share = Self.share(stroke, in: shape)
            return share == 0 ? nil : (index, share)
        }
        let most = shares.filter { $0.1 >= 0.5 }
        let chosen = (most.isEmpty ? shares : most).map(\.0)
        pick(chosen, path)
        if chosen.isEmpty { present("picked", at: CGPoint(x: area.midX, y: area.midY)) }
    }

    /// The part of a stroke that lies inside a shape.
    private static func share(_ stroke: PKStroke, in shape: CGPath) -> Double {
        let points: [CGPoint] = stroke.mask == nil
            ? stroke.path.map(\.location)
            : stroke.maskedPathRanges.flatMap { stroke.path.interpolatedPoints(in: $0, by: .distance(6)).map(\.location) }
        guard !points.isEmpty else { return 0 }
        return Double(points.filter { shape.contains($0.applying(stroke.transform)) }.count) / Double(points.count)
    }

    // MARK: What the pen can mean besides writing

    /// A tap on a circle that was just drawn turns it into a lasso, and scratching over something deletes it. A tap
    /// anywhere puts the answers away. Nil for ordinary writing. The new stroke isn't among the others.
    private func meaning(of new: PKStroke, among old: @autoclosure () -> [PKStroke], after pause: TimeInterval) -> ((PageView) -> Void)? {
        if let ghost, Stroke.isTap(new, zoom: canvas.zoomScale), ghost.box.contains(CGPoint(x: new.renderBounds.midX, y: new.renderBounds.midY)) { return { $0.keepGhost() } }
        if putsAway(new, pause) { return { _ in } }
        // A dot on a comment opens it.
        if Stroke.isTap(new, zoom: canvas.zoomScale), case let spot = CGPoint(x: new.renderBounds.midX, y: new.renderBounds.midY), pin(at: spot) != nil { return { _ = $0.peel(at: spot) } }
        // On tape a dot would be out of sight. On what it has uncovered it may well be one.
        if Stroke.isTap(new, zoom: canvas.zoomScale), case let spot = CGPoint(x: new.renderBounds.midX, y: new.renderBounds.midY), let tape = tape(at: spot), pause > 1.5 || !raised.contains(tape.id) { return { _ = $0.peel(at: spot) } }
        // Hatching in a sketch is no scratching out, and a dot in a circle may be an eye.
        let signs = tool?.signs == true && strip?.desk?.canvas != true
        if Stroke.isTap(new, zoom: canvas.zoomScale) {
            if signs, let act = circles(CGPoint(x: new.renderBounds.midX, y: new.renderBounds.midY), old()) { return act }
            return pause > 1.5 && strip?.desk?.closePanel() == true ? { _ in } : nil
        }
        guard signs, let patch = Stroke.scratch(new) else { return nil }
        let strokes = old(), shape = patch.cgPath, area = patch.bounds
        let gone = Set(strokes.indices.filter { strokes[$0].renderBounds.intersects(area) && Self.share(strokes[$0], in: shape) >= 0.5 })
        guard !gone.isEmpty else { return nil }
        return { page in
            page.fade(gone.map { strokes[$0] } + [new])
            page.merge()
            page.bare()
            let now = page.canvas.drawing
            page.put(PKDrawing(strokes: now.strokes.enumerated().filter { !gone.contains($0.offset) }.map(\.element)), over: now)
            page.nudge(CGPoint(x: area.midX, y: area.midY))
        }
    }

    /// What to do if a tap is on or in a circle that was drawn just before it.
    /// - Parameter held: the pen is still down, and keeps what is inside in its hand.
    private func circles(_ tap: CGPoint, _ old: [PKStroke], held: Bool = false) -> ((PageView) -> Void)? {
        guard old.count > 1 || printed != nil && !old.isEmpty, let around = Stroke.ring(old[old.count - 1]) else { return nil }
        let ring = Stroke.outline(around), shape = ring.cgPath, box = ring.bounds
        // As far away on the screen as a hand misses it, however small the page is there. Not as far from a small one: a 0
        // or a number in a circle may have a point behind it.
        let near = shape.copy(strokingWithWidth: min(max(18, 28 / canvas.zoomScale), min(box.width, box.height) / 2), lineCap: .round, lineJoin: .round, miterLimit: 1)
        guard ring.contains(tap) || near.contains(tap) else { return nil }
        let rest = Array(old.dropLast())
        let chosen = rest.indices.filter { rest[$0].renderBounds.intersects(box) && Self.share(rest[$0], in: shape) >= 0.5 }
        // Without ink in it, it is around something printed, or it is a letter.
        guard !chosen.isEmpty || printed != nil && tone?.empty(box) != true else { return nil }
        return { page in
            // The circle goes as if it had never been written.
            page.merge()
            if page.canvas.undo.canUndo { page.canvas.undo.undo() }
            if page.known != rest.count { page.set(PKDrawing(strokes: rest)) }
            page.pick(chosen, ring, still: true)
            page.sweep(around, from: tap)
            page.nudge(tap)
            guard !held else { return }
            page.lend(true)
            page.offerSoon(0.7)
        }
    }

    /// Light goes around the circle from where it was tapped, both ways at once, and leaves the dashes behind.
    private func sweep(_ around: [CGPoint], from tap: CGPoint) {
        dim()
        guard let start = around.indices.min(by: { hypot(around[$0].x - tap.x, around[$0].y - tap.y) < hypot(around[$1].x - tap.x, around[$1].y - tap.y) }) else { return }
        let light = CAShapeLayer()
        light.path = Stroke.outline(Array(around[start...] + around[..<start])).cgPath
        (light.fillColor, light.strokeColor, light.lineWidth, light.lineJoin) = (nil, line.strokeColor, 2 * line.lineWidth, .round)
        (light.strokeStart, light.strokeEnd) = (0.5, 0.5)
        marks.layer.insertSublayer(light, above: line)
        glow = light
        CATransaction.begin()
        CATransaction.setCompletionBlock { light.removeFromSuperlayer() }
        for (key, from) in [("strokeStart", 0.0), ("strokeEnd", 1.0)] {
            let run = CABasicAnimation(keyPath: key)
            (run.fromValue, run.toValue, run.duration) = (from, 0.5, 0.38)
            run.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            light.add(run, forKey: key)
        }
        CATransaction.commit()
    }

    private func dim() {
        glow?.removeFromSuperlayer()
        glow = nil
    }

    /// The menu of what is circled, unless the pen comes back before.
    private func offerSoon(_ wait: Double) {
        offering?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let box = self.picked?.path.bounds, self.lifted == nil, self.grip == nil, !self.works, self.window != nil else { return }
            self.present("picked", at: CGPoint(x: box.midX, y: box.midY))
        }
        offering = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    /// The Pencil Pro lets the hand feel it.
    private func nudge(_ spot: CGPoint) { UICanvasFeedbackGenerator(view: self).alignmentOccurred(at: place(of: CGRect(origin: spot, size: .zero)).origin) }

    /// Lets strokes that are being deleted fade away.
    private func fade(_ strokes: [PKStroke]) {
        let part = PKDrawing(strokes: strokes), box = part.bounds.insetBy(dx: -4, dy: -4), zoom = canvas.zoomScale
        let image = UIImageView(image: Export.ink(part, box, min(zoom * traitCollection.displayScale, 4000 / max(box.width, box.height)), dark: dark))
        image.frame = CGRect(x: box.minX * zoom, y: box.minY * zoom, width: box.width * zoom, height: box.height * zoom)
        canvas.addSubview(image)
        UIView.animate(withDuration: 0.28, delay: 0.05, options: .curveEaseOut) {
            image.alpha = 0
            image.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        } completion: { _ in image.removeFromSuperview() }
    }

    /// - Parameter still: its dashes rest, as those of a circle that was tapped.
    private func pick(_ strokes: [Int], _ path: UIBezierPath, still: Bool = false) {
        picked = Picked(path: path, strokes: strokes)
        line.path = path.cgPath
        guard !still else { return }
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
            offering?.cancel()
            menu.dismissMenu()
            dim()
            merge()
            bare()
            let before = canvas.drawing, all = before.strokes, taken = Set(picked.strokes)
            let part = PKDrawing(strokes: picked.within(all).map { all[$0] })
            guard !part.strokes.isEmpty else { return }
            let box = part.bounds.insetBy(dx: -4, dy: -4), zoom = canvas.zoomScale
            let sharp = min(zoom * traitCollection.displayScale, 4000 / max(box.width, box.height))
            let image = UIImageView(image: Export.ink(part, box, sharp, dark: dark))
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
        lifted.shift = kept(lifted.box, shift)
        self.lifted = lifted
        let zoom = canvas.zoomScale
        lifted.image.transform = CGAffineTransform(translationX: lifted.shift.x * zoom, y: lifted.shift.y * zoom)
        var move = CGAffineTransform(translationX: lifted.shift.x, y: lifted.shift.y)
        line.path = picked.path.cgPath.copy(using: &move)
    }

    private func kept(_ box: CGRect, _ shift: CGPoint) -> CGPoint {
        CGPoint(x: min(max(shift.x, min(0, -box.minX)), max(0, size.width - box.maxX)),
                y: min(max(shift.y, min(0, -box.minY)), max(0, size.height - box.maxY)))
    }

    private func drop() {
        guard let lifted, let picked else { return }
        let move = CGAffineTransform(translationX: lifted.shift.x, y: lifted.shift.y)
        var strokes = lifted.before.strokes
        for index in picked.within(strokes) { strokes[index].transform = strokes[index].transform.concatenating(move) }
        self.lifted = nil
        put(PKDrawing(strokes: strokes), over: lifted.before)
        picked.path.apply(move)
        lifted.image.layer.shadowOpacity = 0
        // The canvas needs a moment to draw the ink in its new place.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { lifted.image.removeFromSuperview() }
        offerSoon(0.25)
    }

    // MARK: Printed words

    /// Reads the printed words beside the main thread: on a page with very many of them that takes a moment. Nil, if they
    /// are known or nothing is printed here.
    func readsWords(in book: UUID) -> Task<Void, Never>? {
        guard let source, !chosen.looked else { return nil }
        if let reading { return reading }
        let id = id, size = size, file = Papers.file(book, source.file)
        let new = Task { [weak self] in
            let words = await Studio.ask { Wording(file, source.page, filling: size) }
            // By now another page may be here.
            guard let self, self.id == id, self.source == source, self.size == size, !self.chosen.looked else { return }
            self.chosen.know(words)
        }
        reading = new
        return new
    }

    /// A finger is held on the page. False, if no printed word is under it.
    func selects(at point: CGPoint, in book: UUID) -> Bool {
        guard let source, held == nil, writing == nil, !chosen.grabs(point) else { return false }
        deselect()
        guard chosen.begin(at: point, Papers.file(book, source.file), source.page, filling: size) else { return false }
        canvas.panGestureRecognizer.isEnabled = false
        return true
    }

    func selects(to point: CGPoint) { chosen.go(to: point) }

    func selected() {
        canvas.panGestureRecognizer.isEnabled = true
        offer()
    }

    /// A tap on the selected words opens their menu again, and one beside them lets go of them. False, if there are none.
    func tapsWords(at point: CGPoint) -> Bool {
        guard chosen.range != nil else { return false }
        // Others ask about the same tap.
        if chosen.holds(point) || chosen.grabs(point) { offer() } else { DispatchQueue.main.async { self.chosen.drop() } }
        return true
    }

    private func offer() { if chosen.range != nil { present("words", at: CGPoint(x: chosen.box.midX, y: chosen.box.midY)) } }

    @objc private func pulled() {
        guard let last = pull.points.last else { return }
        switch pull.state {
        case .began:
            menu.dismissMenu()
            strip?.hold(true, by: self)
            chosen.grab(spot(last))
        case .changed: chosen.pull(to: spot(last))
        default:
            strip?.hold(false)
            offer()
        }
    }

    private func askWords() {
        let box = chosen.box, part = box.insetBy(dx: -14, dy: -14).intersection(CGRect(origin: .zero, size: size))
        chosen.drop()
        if !part.isNull { strip?.desk?.ask(UIBezierPath(roundedRect: box.insetBy(dx: -4, dy: -4), cornerRadius: 4), around: part) }
    }

    // MARK: The menu

    /// The system may need a moment to say whether there is anything. Something else may have begun by then.
    private func offerPaste(at point: CGPoint) {
        Task { [weak self] in
            guard await Desk.canPaste(), let self, self.window != nil, self.picked == nil, self.loop.state != .began, self.loop.state != .changed else { return }
            self.pastePoint = point
            self.present("paste", at: point)
        }
    }

    private func present(_ name: String, at point: CGPoint) {
        Offers.all.append((name, CACurrentMediaTime()))
        say("  offered \(name)")
        if CommandLine.arguments.contains("unseen") { return }
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: name as NSString, sourcePoint: place(of: CGRect(origin: point, size: .zero)).origin))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        if configuration.identifier as? String == "paste" {
            return UIMenu(children: [UIAction(title: String(localized: "Paste")) { [weak self] _ in if let self { self.strip?.desk?.paste(at: self.pastePoint) } }])
        }
        let words = configuration.identifier as? String == "words"
        let ask = UIAction(title: String(localized: "Ask \(Job.answers.name)"), image: UIImage(named: "Own")) { [weak self] _ in if words { self?.askWords() } else { self?.ask() } }
        if words {
            return UIMenu(children: [UIAction(title: String(localized: "Copy")) { [weak self] _ in
                UIPasteboard.general.string = self?.chosen.text
                self?.chosen.drop()
            }, ask])
        }
        let shoot = UIAction(title: String(localized: "Screenshot")) { [weak self] _ in self?.shoot() }
        if picked?.strokes.isEmpty ?? true { return UIMenu(children: [ask, shoot]) }
        return UIMenu(children: [
            ask,
            UIAction(title: String(localized: "Copy")) { [weak self] _ in self?.copyPicked() },
            UIAction(title: String(localized: "Cut")) { [weak self] _ in
                self?.copyPicked()
                self?.erasePicked()
            },
            UIAction(title: String(localized: "Delete"), attributes: .destructive) { [weak self] _ in self?.erasePicked() },
            shoot,
        ])
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        guard let box = configuration.identifier as? String == "picked" ? picked?.path.bounds : configuration.identifier as? String == "words" ? chosen.box : nil, !box.isNull else {
            return CGRect(origin: configuration.sourcePoint, size: .zero)
        }
        let seen = place(of: box).intersection(bounds.inset(by: UIEdgeInsets(top: head, left: 0, bottom: 0, right: 0)))
        return seen.isNull ? CGRect(origin: configuration.sourcePoint, size: .zero) : seen
    }

    private func ask() {
        guard let picked else { return }
        let all = canvas.drawing.strokes, ink = picked.within(all).map { all[$0].renderBounds }.reduce(picked.path.bounds) { $0.union($1) }
        let part = ink.insetBy(dx: -14, dy: -14).intersection(CGRect(origin: .zero, size: size))
        if !part.isNull { strip?.desk?.ask(picked.path, around: part) }
    }

    /// Hands out what is inside as a picture, the way it looks on the page.
    private func shoot() {
        guard let picked, let desk = strip?.desk else { return }
        let part = picked.path.bounds.intersection(CGRect(origin: .zero, size: size))
        guard !part.isNull, part.width > 2, part.height > 2 else { return }
        let spot = convert(place(of: part), to: nil)
        // A heavy page takes a moment.
        Task {
            let picture = await desk.screenshot(part)
            Front.show(UIActivityViewController(activityItems: [picture], applicationActivities: nil)) { spot.intersection($0) }
        }
    }

    func copyPicked() {
        guard let picked else { return }
        let all = canvas.drawing.strokes, some = picked.within(all).map { all[$0] }
        guard !some.isEmpty else { return }
        (Desk.clip, Desk.clipped) = (some, UIPasteboard.general.changeCount)
        // Other apps get it as a picture. That takes a moment, and of a whole whiteboard it would be too large to hold.
        let part = PKDrawing(strokes: some), box = part.bounds.insetBy(dx: -8, dy: -8)
        Task {
            let data = await Studio.ask { Export.ink(part, box, min(3, 4000 / max(box.width, box.height))).pngData() }
            guard let data, Desk.clipped == UIPasteboard.general.changeCount else { return }
            UIPasteboard.general.setData(data, forPasteboardType: "public.png")
            Desk.clipped = UIPasteboard.general.changeCount
        }
    }

    private func erasePicked() {
        guard let picked else { return }
        let old = canvas.drawing, taken = Set(picked.strokes)
        bare()
        deselect()
        put(PKDrawing(strokes: old.strokes.enumerated().filter { !taken.contains($0.offset) }.map(\.element)), over: old)
    }

    func paste(at spot: CGPoint?) {
        merge()
        pastePoint = spot ?? middle
        let part = PKDrawing(strokes: Desk.clip), box = part.bounds, old = canvas.drawing
        let shift = kept(box, CGPoint(x: pastePoint.x - box.midX, y: pastePoint.y - box.midY))
        let moved = part.transformed(using: CGAffineTransform(translationX: shift.x, y: shift.y))
        let first = old.strokes.count
        put(old.appending(moved), over: old)
        pick(Array(first..<first + moved.strokes.count), UIBezierPath(roundedRect: moved.bounds.insetBy(dx: -10, dy: -10), cornerRadius: 10))
    }
}

/// What a single stroke looks like, apart from its ink.
enum Stroke {
    private static func points(_ stroke: PKStroke, every distance: CGFloat) -> [CGPoint] {
        stroke.path.interpolatedPoints(by: .distance(distance)).map { $0.location.applying(stroke.transform) }
    }

    /// What is left of a stroke when an eraser went over it from one point to another; nil if it missed.
    static func cut(_ stroke: PKStroke, from a: CGPoint, to b: CGPoint, _ half: CGFloat) -> [PKStroke]? {
        let path = stroke.path
        // Of a stroke that was partly erased before, only what is still seen counts.
        let runs: [[PKStrokePoint]] = stroke.mask == nil ? [Array(path.interpolatedPoints(by: .distance(3)))]
            : stroke.maskedPathRanges.map { Array(path.interpolatedPoints(in: $0, by: .distance(3))) }
        let way = CGPoint(x: b.x - a.x, y: b.y - a.y), long = way.x * way.x + way.y * way.y
        func hit(_ point: PKStrokePoint) -> Bool {
            let spot = point.location.applying(stroke.transform)
            let part = long == 0 ? 0 : min(max(((spot.x - a.x) * way.x + (spot.y - a.y) * way.y) / long, 0), 1)
            return hypot(spot.x - a.x - part * way.x, spot.y - a.y - part * way.y) < half + min(point.size.width, point.size.height) / 3
        }
        var found = false, rest: [[PKStrokePoint]] = []
        for run in runs {
            var piece: [PKStrokePoint] = []
            for point in run {
                if hit(point) {
                    found = true
                    if piece.count > 1 { rest.append(piece) }
                    piece = []
                } else { piece.append(point) }
            }
            if piece.count > 1 { rest.append(piece) }
        }
        guard found else { return nil }
        return rest.map { PKStroke(ink: stroke.ink, path: PKStrokePath(controlPoints: $0, creationDate: path.creationDate), transform: stroke.transform, mask: nil) }
    }

    /// How far a tap may slip.
    static let slack = 5.0

    /// - Parameter zoom: on a page that is small on the screen, a hand slips further.
    static func isTap(_ stroke: PKStroke, zoom: Double) -> Bool {
        let points = points(stroke, every: 1)
        guard let first = points.first else { return true }
        return points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < slack / min(zoom, 1) }
    }

    /// Closed, from its last point to its first.
    static func outline(_ points: [CGPoint]) -> UIBezierPath {
        let path = UIBezierPath()
        for (index, point) in points.enumerated() { if index == 0 { path.move(to: point) } else { path.addLine(to: point) } }
        if !points.isEmpty { path.close() }
        return path
    }

    /// The outline if the stroke goes around something and ends about where it began.
    static func ring(_ stroke: PKStroke) -> [CGPoint]? {
        var points = points(stroke, every: 4)
        guard points.count > 14, var first = points.first, let last = points.last else { return nil }
        let across = points.map(\.x), along = points.map(\.y)
        let wide = across.max()! - across.min()!, high = along.max()! - along.min()!, long = hypot(wide, high)
        func far(_ point: CGPoint) -> CGFloat { hypot(point.x - last.x, point.y - last.y) }
        if far(first) >= 0.4 * long {
            // It may have gone on over its beginning: then it begins where it has come back to.
            guard let back = points.indices.prefix(points.count * 2 / 5).min(by: { far(points[$0]) < far(points[$1]) }), far(points[back]) < 0.2 * long else { return nil }
            points.removeFirst(back)
            first = points[0]
        }
        // Round enough, also if it lies slantwise: it fills a good part of the smallest shape around it, which isn't
        // thin, and it goes around about once.
        var area = 0.0, length = 0.0
        for (a, b) in zip(points, points.dropFirst() + [first]) {
            area += Double(a.x * b.y - b.x * a.y) / 2
            length += hypot(b.x - a.x, b.y - a.y)
        }
        let room = hull(points).area
        guard room > 9 * long, abs(area) > 0.6 * room, length < 1.7 * 2 * (wide + high) else { return nil }
        return points
    }

    /// The patch that a stroke fills if it goes to and fro over the same place.
    static func scratch(_ stroke: PKStroke) -> UIBezierPath? {
        let points = points(stroke, every: 3)
        guard points.count > 24 else { return nil }
        // In some direction it has to turn back again and again.
        let turns = [CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1), CGVector(dx: 0.707, dy: 0.707), CGVector(dx: 0.707, dy: -0.707)].map { way -> Int in
            let along = points.map { $0.x * way.dx + $0.y * way.dy }
            let step = max(4, (along.max()! - along.min()!) * 0.3)
            var turns = 0, up = true, extreme = along[0]
            for value in along {
                if up ? value > extreme : value < extreme {
                    extreme = value
                } else if abs(value - extreme) > step {
                    turns += 1
                    up.toggle()
                    extreme = value
                }
            }
            return turns
        }.max()!
        guard turns >= 6 else { return nil }
        // It goes over its place again and again. A wavy line, drawn under or through words, only passes it once.
        let wide = points.map(\.x).max()! - points.map(\.x).min()!, high = points.map(\.y).max()! - points.map(\.y).min()!
        guard 3 * CGFloat(points.count) > 1.6 * max(wide, high) else { return nil }
        // And leave little white between its lines, or it is a drawing.
        let patch = hull(points)
        return patch.area < 13 * 3 * CGFloat(points.count) ? patch.path : nil
    }

    /// The smallest shape without dents around the points.
    private static func hull(_ points: [CGPoint]) -> (path: UIBezierPath, area: CGFloat) {
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ points: [CGPoint]) -> [CGPoint] {
            var chain: [CGPoint] = []
            for point in points {
                while chain.count > 1 {
                    let a = chain[chain.count - 2], b = chain[chain.count - 1]
                    if (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x) > 0 { break }
                    chain.removeLast()
                }
                chain.append(point)
            }
            return Array(chain.dropLast())
        }
        let around = half(sorted) + half(sorted.reversed())
        let path = UIBezierPath()
        var area: CGFloat = 0
        for (index, point) in around.enumerated() {
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            let next = around[(index + 1) % around.count]
            area += (point.x * next.y - next.x * point.y) / 2
        }
        path.close()
        return (path, abs(area))
    }
}

/// Follows one pen (or finger) from touch to lift.
final class LoopGesture: UIGestureRecognizer {
    var accepts: (UITouch) -> Bool = { _ in true }
    /// Where fingers use the tools, two of them move and zoom the page.
    var pairs = false
    /// Whether several fingers are on the pages already.
    var crowded: () -> Bool = { false }
    /// It ended because there were two of them: nothing of it was meant.
    var parted = false
    private(set) var points: [CGPoint] = []
    private var touch: UITouch?
    private var since = 0.0

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool {
        if pairs, touch?.type != .pencil, other is UIPinchGestureRecognizer || (other as? UIPanGestureRecognizer)?.minimumNumberOfTouches == 2 { return false }
        return super.canPrevent(other)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for new in touches {
            let finger = pairs && new.type != .pencil
            if touch == nil, !finger || !crowded(), accepts(new) {
                (touch, since, parted) = (new, new.timestamp, false)
                points = [new.location(in: view)]
                state = .began
            } else {
                ignore(new, for: event)
                // One that lands later is only a hand that rests.
                if finger, let touch, touch.type != .pencil, new.timestamp - since < StripView.together { (parted, state) = (true, .cancelled) }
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

extension PageView {
    var clasps: Bool { held != nil }
    /// - Parameter gripped: something is in the hand, maybe on another page. Then none of them moves, as it should be.
    func leftovers(_ gripped: Bool) -> [String] {
        var all: [String] = []
        if using { all.append("a line still isn't over") }
        if works { all.append("a touch still isn't over") }
        if sketch.superview != nil { all.append("the outline of a shape is still there") }
        if ring.path != nil { all.append("the circle of the eraser is still there") }
        if rubbed != nil { all.append("the eraser still remembers its ink") }
        guard held == nil else { return all }
        if writing != nil { all.append("words are still being written") }
        if holder.superview != nil { all.append("the frame is still there") }
        guard !gripped else { return all }
        if !canvas.isScrollEnabled { all.append("the page can't be moved") }
        if !canvas.panGestureRecognizer.isEnabled { all.append("no finger moves the page") }
        if canvas.pinchGestureRecognizer?.isEnabled == false { all.append("no fingers zoom the page") }
        return all
    }
}

extension PageView { var leaf: PrintView { print } }
