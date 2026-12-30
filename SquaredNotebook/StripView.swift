import UniformTypeIdentifiers
import PencilKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The pages of a notebook, side by side or below each other. Side by side, a finger slides them one at a time. Below
/// each other they are one long sheet. Pulling past the last one adds a page. Only the open page and its neighbours are
/// alive.
func probe(_ text: String) {
    try? Data((text + "\n").utf8).write(to: URL.documentsDirectory.appending(path: "probe.txt"))
}
final class StripView: UIView, UIScrollViewDelegate, UIPencilInteractionDelegate, UIGestureRecognizerDelegate, UIDropInteractionDelegate {
    weak var desk: Desk?
    private(set) var at = 0 {
        didSet {
            guard at != oldValue, let page else { return }
            hand(page)
            zoomed(page)
        }
    }

    private static let gap = 24.0
    /// The same between pages that are below each other.
    private static let slit = 14.0
    /// How long it takes to make room for the answers.
    static let glide = 0.42
    /// Holds the pages, so that they can glide aside as one.
    private let mover = UIView()
    private let scroll = Rail()
    private let ghost = NewPageHint()
    private var book = UUID()
    private var pages: [UUID] = []
    private var views: [UUID: PageView] = [:]
    private var spare: [PageView] = []
    private var laid = CGSize.zero
    private var arranging = false
    private var release: DispatchWorkItem?
    private var others: DispatchWorkItem?
    /// How much of the right side the answers take. The page makes room for them.
    var side = 0.0 { didSet { if side != oldValue, laid != .zero { makeRoom() } } }
    /// What is left for a page.
    var room: CGSize { CGSize(width: max(bounds.width - side, 1), height: bounds.height) }
    /// While the page glides, its neighbours sleep.
    private var alone = false
    private var copies: [UIView] = []

    /// The pages are below each other, one long sheet. Each is still a canvas as large as the window, and all of them lie
    /// on top of each other: the one that is touched scrolls over the whole sheet, and the others go along.
    private(set) var down = false
    /// Where each page lies on the sheet, while pages are as wide as the window.
    private var places: [CGRect] = []
    private var tallest = 1.0
    /// How near the sheet is, and which of its points is at the upper left of what is seen, below the header.
    private var near = 1.0
    private var top = CGPoint.zero
    static let most = 6.0
    /// The page that takes the others along now, and the one it glides to by itself.
    private weak var lead: PageView?
    private var goal: Int?
    /// The page that was changed last: undo is about that one for as long as it can be seen.
    private weak var written: PageView?
    /// A picture is in the hand.
    private var gripped = false
    private let spotter = Spotter()
    /// Two fingers that belong together: where they were, what they do once they move, and their last few steps.
    private var span: Pair?
    private var grip: Grip?
    private var steps: [Pair] = []
    private let coast = Coast()
    /// Where the pages are on their way to, side by side.
    private var bound: CGFloat?
    /// When a touch last stopped the pages. It was no tap.
    private var caught = Date.distantPast
    /// Ink that will be needed soon. It is read beside the main thread.
    private var ready: [UUID: PKDrawing] = [:]
    private var fetching: Set<UUID> = []
    private var fetched: [Int] = []

    /// How much of the top lies under the header. While it is only read, there is no header.
    private var head: CGFloat { desk?.still == true ? 0 : safeAreaInsets.top + (desk?.bar ?? 0) }
    /// A whiteboard is one page, and it moves in all directions by itself.
    private var board: Bool { desk?.board == true }
    /// Where the Pencil touched last.
    private var tip: CGPoint?

    /// Whether fingers write. On an iPad they stop for good once a Pencil has touched it.
    private(set) var fingers = true

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        scroll.isPagingEnabled = true
        scroll.alwaysBounceHorizontal = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.delaysContentTouches = false
        scroll.delegate = self
        scroll.waits = { [weak self] in self?.fingers == true }
        if #available(iOS 26, *) { scroll.topEdgeEffect.isHidden = true }
        scroll.panGestureRecognizer.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        scroll.addSubview(ghost)
        mover.layer.anchorPoint = .zero
        mover.addSubview(scroll)
        addSubview(mover)
        let follower = Follower()
        follower.begins = { [weak self] in self?.desk?.traces($0) ?? false }
        follower.goes = { [weak self] in self?.desk?.trace.go($0) }
        follower.ends = { [weak self] _ in self?.desk?.trace.end() }
        addGestureRecognizer(follower)
        addInteraction(UIPencilInteraction(delegate: self))
        spotter.landed = { [weak self] in self?.landed(on: $0, pencil: $1) }
        spotter.apart = { [weak self] in
            guard let self, self.down, let one = self.home($0), let other = self.home($1) else { return false }
            return one !== other
        }
        spotter.writes = { [weak self] in self?.fingers == true }
        spotter.rules = { [weak self] part in self?.desk?.ruled == true && part.map { "\(type(of: $0))".contains("Ruler") } == true }
        spotter.spans = { [weak self] in self?.follow($0) }
        spotter.parts = { [weak self] in self?.parted($0) }
        spotter.tapped = { [weak self] in self?.tappedTogether($0) }
        spotter.paired = { [weak self] in
            self?.paired()
            // A gesture that hears of this finger only now takes it for the first one.
            DispatchQueue.main.async { if self?.spotter.twins == true { self?.paired() } }
        }
        spotter.lifted = { [weak self] in if self?.fingers == true { self?.wrote = .now } }
        spotter.touched = { [weak self] point, pencil in
            guard let self else { return }
            self.desk?.closeMenu()
            for view in self.down ? Array(self.views.values) : [self.page].compactMap({ $0 }) { view.touched(self.convert(point, to: nil)) }
            guard pencil else { return }
            self.tip = point
            self.wrote = .now
            if !UserDefaults.standard.bool(forKey: "pencil") {
                UserDefaults.standard.set(true, forKey: "pencil")
                self.pencilOnly()
            }
        }
        spotter.after = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { if let self, let page = self.page { probe("NOW zoom \(page.canvas.zoomScale) x \(page.canvas.contentOffset.x) y \(page.canvas.contentOffset.y) page \(self.at + 1) of \(self.pages.count) strokes \(page.drawing.strokes.count)") } }
        }
        addGestureRecognizer(spotter)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        addGestureRecognizer(tap)
        for count in [2, 3] {
            let tap = StillTap(target: self, action: #selector(tappedWithMore))
            tap.numberOfTouchesRequired = count
            tap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            tap.delegate = self
            addGestureRecognizer(tap)
        }
        let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
        twice.numberOfTapsRequired = 2
        twice.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        twice.cancelsTouchesInView = false
        twice.delegate = self
        addGestureRecognizer(twice)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
        press.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        press.cancelsTouchesInView = false
        press.delegate = self
        addGestureRecognizer(press)
        addInteraction(UIDropInteraction(delegate: self))
        Line.measure()
        for name in [Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoChanged), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// Going to the right turns a page back. It never leaves the notebook, except where that is only read.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, UIDevice.current.userInterfaceIdiom == .pad else { return }
        var part = next
        while let one = part, !(one is UINavigationController) { part = one.next }
        guard let stack = part as? UINavigationController else { return }
        var leaves = [stack.interactivePopGestureRecognizer]
        if #available(iOS 26, *) { leaves.append(stack.interactiveContentPopGestureRecognizer) }
        for gesture in leaves.compactMap({ $0 }) {
            gesture.require(toFail: scroll.panGestureRecognizer)
            spotter.hold(gesture)
        }
    }

    /// From the first touch of a Pencil on, fingers no longer write: as soon as this first line is done.
    private func pencilOnly() {
        guard resting else { return useTool() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.pencilOnly() }
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        // It may be the end of the touch that has selected something.
        guard !selecting, Date.now.timeIntervalSince(selected) > 0.2, Date.now.timeIntervalSince(caught) > 0.5 else { return }
        let point = tap.location(in: self)
        if hints(at: point) { return desk?.addPage(.last) ?? () }
        if (down ? Array(views.values) : [page].compactMap { $0 }).contains(where: { $0.tapsWords(at: $0.spot(from: self, point)) }) { return }
        if desk?.still == true { leaves() } else { desk?.closePanel() }
    }

    /// A tap while the pages are only read: everything comes back. The first of two brings the page nearer.
    func leaves() {
        guard Date.now.timeIntervalSince(once) > 0.35 else { return once = .distantPast }
        let now = Date.now
        once = now
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            if let self, self.once == now, self.desk?.still == true { self.desk?.toggleStill() }
        }
    }

    /// When the pages were last tapped while they are read.
    private var once = Date.distantPast

    /// When the Pencil last touched the page: right after it, fingers are a resting hand.
    private var wrote = Date.distantPast
    private var resting: Bool { desk?.writing == true || Date.now.timeIntervalSince(wrote) < 0.7 }
    /// The same where fingers write: what the first of two has just begun doesn't make them a resting hand.
    private var rests: Bool { fingers ? spotter.pencil || Date.now.timeIntervalSince(wrote) < 0.7 : resting }
    /// Several fingers are on the page.
    var pair: Bool { fingers && spotter.many }
    /// Fingers that land within this time belong together.
    static let together = 0.25

    /// Where fingers write, two that landed together move, zoom, turn or tap. What the first of them has begun was never
    /// meant.
    private func paired() {
        guard fingers else { return }
        for view in views.values { view.giveUp() }
        hold(false, meant: false)
    }

    /// Two fingers go sideways together, and the page under them can't go any further that way: they turn it.
    private var turns: Bool {
        guard fingers, !down, !board, let start = span, let now = spotter.pair else { return false }
        let x = now.at.x - start.at.x, y = now.at.y - start.at.y
        return abs(x) > abs(y) && abs(now.long - start.long) < abs(x) / 2 && page?.ends(x) != false
    }

    /// Whether the system's gestures can move and zoom a page now. Where fingers write, it takes two that landed together,
    /// and not those that turn the page.
    var scrolls: Bool {
        guard fingers else { return true }
        switch grip {
        case .zoom, .turn: return false
        case .given, nil: return spotter.twins && !turns
        }
    }

    /// The app itself zooms a page between two fingers.
    var zooms: Bool { if case .zoom = grip { true } else { false } }
    static var gestures: Bool { UserDefaults.standard.object(forKey: "gestures") as? Bool ?? true }
    /// Once there is a Pencil, only it writes, and a hand can rest on the page. Turned off, fingers write too.
    static var palm: Bool { UserDefaults.standard.object(forKey: "palm") as? Bool ?? true }
    /// Pulling past the last page adds one.
    static var pulls: Bool { UserDefaults.standard.object(forKey: "pull.adds") as? Bool ?? true }

    @objc private func tappedWithMore(_ tap: UITapGestureRecognizer) { if !fingers { tappedTogether(tap.numberOfTouchesRequired) } }

    /// Two fingers take back, three bring again.
    private func tappedTogether(_ count: Int) {
        guard Self.gestures, !rests, let desk, !desk.reading, !desk.still else { return }
        if count == 2 { desk.undo() } else if count == 3 { desk.redo() }
    }

    /// Twice with one finger makes the page as wide as the screen again.
    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {
        guard let desk, let page = page(at: tap.location(in: self)), !hints(at: tap.location(in: self)) else { return }
        if desk.still || desk.reading { return page.magnify(around: tap.location(in: page)) }
        guard Self.gestures, !fingers, !resting, !page.holds(from: self, tap.location(in: self)) else { return }
        take(page)
        page.fitWidth(around: tap.location(in: page))
    }

    /// The page is larger or smaller now.
    func zoomed(_ view: PageView) {
        guard view === page else { return }
        DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view, view === self.page, let desk = self.desk, desk.zoom != view.percent else { return }
            desk.zoom = view.percent
        }
    }

    /// A finger selects printed words, and when it did so last.
    private var selecting = false
    private var selected = Date.distantPast

    /// Where fingers don't write, one that is held selects the printed word under it. Where there is none, it opens the
    /// menu that a squeezed Pencil Pro opens.
    @objc private func pressed(_ press: UILongPressGestureRecognizer) {
        let point = press.location(in: self)
        guard let desk, let page = press.state == .began ? page(at: point) : page else { return }
        let spot = page.spot(from: self, point)
        switch press.state {
        case .began:
            guard !fingers, !resting, !page.holds(from: self, point) else { return }
            take(page)
            if page.selects(at: spot, in: book) {
                selecting = true
                hold(true)
            } else if Self.gestures {
                desk.holdDown(at: convert(point, to: nil), on: spot)
            }
        case .changed: if selecting { page.selects(to: spot) }
        default:
            guard selecting else { return }
            (selecting, selected) = (false, .now)
            hold(false)
            page.selected()
        }
    }

    // MARK: Pictures that are dragged here

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        desk?.reading == false && session.hasItemsConforming(toTypeIdentifiers: [UTType.image.identifier])
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal { UIDropProposal(operation: .copy) }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let page = page(at: session.location(in: self)) else { return }
        take(page)
        desk?.take(session.items.map(\.itemProvider), at: page.spot(from: self, session.location(in: self)), else: String(localized: "This picture couldn't be read."))
    }

    /// What a pen that writes means by a tap, the page finds out: it could be a dot.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if touch.type != .pencil || hints(at: touch.location(in: self)) { return true }
        // In reading mode it is the laser pointer, or as good as a finger.
        return desk?.still == true ? desk?.points == false : desk.map { $0.tool.writes || $0.tool == .laser } != true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// The steps of a page have changed: undo and redo are about that one now.
    @objc private func undoChanged(_ note: Notification) {
        if let view = views.values.first(where: { $0.canvas.undo === note.object as AnyObject? }) { written = view }
        DispatchQueue.main.async { self.desk?.undoChanged() }
    }

    var page: PageView? { pages.indices.contains(at) ? views[pages[at]] : nil }
    private var step: CGFloat { room.width + Self.gap }

    func open(_ book: UUID, pages: [UUID], at: Int) {
        arrive()
        for view in views.values { retire(view) }
        views = [:]
        self.book = book
        self.pages = pages
        self.at = at
        down = desk?.down == true && !board
        (places, near, top, lead, goal, written) = ([], 1, .zero, nil, nil, nil)
        (ready, fetching, fetched) = ([:], [], [])
        scroll.isScrollEnabled = !board && !down
        ghost.below = down
        useTool()
        if laid != .zero {
            place()
            tile()
        }
    }

    // MARK: Tools

    func useTool() {
        let penOnly = Self.palm && (UIPencilInteraction.prefersPencilOnlyDrawing || UserDefaults.standard.bool(forKey: "pencil"))
        let reading = desk.map { $0.reading || $0.still } ?? false
        fingers = !reading && !(penOnly && UIDevice.current.userInterfaceIdiom == .pad)
        ghost.isHidden = reading || board || !Self.pulls
        if board { scroll.isScrollEnabled = false }
        // Two fingers on a page zoom it; they don't slide it away.
        scroll.panGestureRecognizer.minimumNumberOfTouches = fingers ? 2 : 1
        scroll.panGestureRecognizer.maximumNumberOfTouches = fingers ? .max : 1
        let movers: [UITouch.TouchType] = reading && desk?.points == false ? [.direct, .indirectPointer, .pencil] : [.direct, .indirectPointer]
        scroll.panGestureRecognizer.allowedTouchTypes = movers.map { NSNumber(value: $0.rawValue) }
        for view in down && places.count == pages.count ? sight(0).compactMap({ views[pages[$0]] }) : [page].compactMap({ $0 }) { hand(view) }
        // The neighbours wait until what opens or closes with this has come to rest.
        others?.cancel()
        let work = DispatchWorkItem { [weak self] in if let self { self.views.values.forEach(self.hand) } }
        others = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Puts the tool into the hand of a page.
    private func hand(_ view: PageView) {
        guard let desk else { return }
        // Where nothing is written, the Pencil can still be the laser pointer.
        let tool: Tool? = desk.points ? .laser : desk.reading || desk.still ? nil : desk.tool
        view.use(tool, color: Ink.color(desk.ink(of: tool ?? .pen)), eraser: desk.eraser, ruled: desk.ruled && !desk.still && view === page)
    }

    /// The pages have another template.
    func layPaper() { for (id, view) in views { view.lay(desk?.sheet(id) ?? .squares, gray: desk?.gray(id) == true) } }

    /// The header has gone, to read on the whole screen, or is back.
    func stillChanged() {
        page?.deselect()
        useTool()
        UIView.animate(withDuration: 0.3) { self.layOver() }
    }

    /// A picture is in the hand: the pages stay where they are.
    func holding(_ on: Bool, _ view: PageView) {
        gripped = on
        scroll.isScrollEnabled = !on && !board && !down
        guard down else { return }
        for view in views.values { view.slides(!on) }
        guard on else { return }
        take(view)
        // What reaches over the edge of its page lies over the next one.
        scroll.bringSubviewToFront(view)
    }

    /// Nothing slides under a resting hand while the pen is down on a page. What a second finger has ended was never meant
    /// to be written.
    func hold(_ on: Bool, by view: PageView? = nil, meant: Bool = true) {
        desk?.touching(on)
        if !meant { desk?.wroteNothing() }
        release?.cancel()
        if on {
            take(view)
            // Where fingers write, the first of two begins a line before the second lands. They still turn the page.
            if !fingers { scroll.panGestureRecognizer.isEnabled = false }
            if down { for other in views.values where other !== view { other.slides(false) } }
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.gripped, self.grip == nil else { return }
                if self.down { for view in self.views.values { view.slides(true) } } else if !self.board { self.scroll.panGestureRecognizer.isEnabled = true }
            }
            release = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        let action = UIPencilInteraction.preferredTapAction
        if action != .ignore { desk?.doubleTap(back: action == .switchPrevious) }
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard squeeze.phase == .ended, ![.ignore, .runSystemShortcut].contains(UIPencilInteraction.preferredSqueezeAction) else { return }
        desk?.squeeze(at: convert(squeeze.hoverPose?.location ?? tip ?? CGPoint(x: bounds.midX, y: bounds.midY), to: nil))
    }

    // MARK: Laying out

    override func layoutSubviews() {
        super.layoutSubviews()
        guard room != laid, bounds.width > 0, bounds.height > 0 else { return }
        laid = room
        arranging = true
        (mover.bounds, mover.center) = (CGRect(origin: .zero, size: bounds.size), .zero)
        scroll.frame = CGRect(x: -Self.gap / 2, y: 0, width: step, height: bounds.height)
        arranging = false
        place()
        tile()
    }

    /// Gives the page its new place at once, and lets it be seen gliding there. If it were laid out at every step of
    /// the way, its ink would be drawn again each time.
    private func makeRoom() {
        // It may still be on its way from the last time.
        let now = mover.layer.presentation().map { CATransform3DGetAffineTransform($0.transform) } ?? .identity
        let before = page?.whole(in: self).applying(now), place = scroll.frame.applying(now)
        // How it looks now: once under the pages, for what they don't cover on the way, and once over them, until
        // their ink has been drawn for the new size.
        let new = window == nil || page == nil ? [] : (0..<2).compactMap { _ in scroll.snapshotView(afterScreenUpdates: false) }
        for old in copies { old.removeFromSuperview() }
        copies = new
        mover.layer.removeAllAnimations()
        alone = true
        setNeedsLayout()
        layoutIfNeeded()
        page?.layoutIfNeeded()
        guard let before, let after = page?.whole(in: self), after.width > 1, new.count == 2 else { return rouse() }
        let scale = before.width / after.width
        let from = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: before.minX - scale * after.minX, ty: before.minY - scale * after.minY)
        for copy in new { copy.frame = place.applying(from.inverted()) }
        mover.insertSubview(new[0], belowSubview: scroll)
        mover.addSubview(new[1])
        UIView.animate(withDuration: 0.2, delay: 0.08) { new[1].alpha = 0 }
        let glide = CASpringAnimation(perceptualDuration: Self.glide, bounce: 0)
        glide.keyPath = "transform"
        glide.fromValue = CATransform3DMakeAffineTransform(from)
        glide.toValue = CATransform3DIdentity
        glide.duration = glide.settlingDuration
        glide.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        mover.layer.add(glide, forKey: "aside")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            for copy in new { copy.removeFromSuperview() }
            // Unless it is already on its way again.
            if let self, self.copies.first === new[0] { self.rouse() }
        }
    }

    /// The page has come to rest: its neighbours may be there again.
    private func rouse() {
        (alone, copies) = (false, [])
        tile()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        layOver()
    }

    /// What lies over the top of the pages is higher or lower now.
    func layOver() {
        ghost.top = safeAreaInsets.top + 10
        arranging = true
        for view in views.values { view.head = head }
        arranging = false
        if down { spread() }
    }

    /// Below each other, all of them are where the window is.
    private func frame(_ index: Int) -> CGRect {
        CGRect(x: (down ? 0 : step * CGFloat(index)) + Self.gap / 2, y: 0, width: room.width, height: bounds.height)
    }

    /// Puts everything where it belongs, with the open page in view.
    private func place(staying: Bool = false) {
        if down { return stack(part) }
        arrive()
        arranging = true
        scroll.contentSize = CGSize(width: step * CGFloat(pages.count), height: bounds.height)
        for (index, id) in pages.enumerated() { views[id]?.frame = frame(index) }
        ghost.frame = frame(pages.count)
        if !staying { scroll.contentOffset = CGPoint(x: step * CGFloat(at), y: 0) }
        arranging = false
    }

    /// Brings the open page and its neighbours to life and rests the others.
    private func tile() {
        guard laid != .zero else { return }
        if down { return tileDown() }
        let near = (alone ? [at] : [at, at + 1, at - 1]).filter(pages.indices.contains)
        let wanted = Set(near.map { pages[$0] })
        for (id, view) in views where !wanted.contains(id) {
            views[id] = nil
            retire(view)
        }
        for index in near where views[pages[index]] == nil { wake(pages[index], index) }
    }

    private func wake(_ id: UUID, _ index: Int) {
        let view = spare.popLast() ?? PageView()
        view.strip = self
        view.alpha = 1
        view.transform = .identity
        view.frame = frame(index)
        view.head = head
        view.lie(above: down ? places[index].minY : 0, beyond: down ? sheet - places[index].maxY : 0)
        scroll.addSubview(view)
        view.layoutIfNeeded()
        let print = desk?.print(id), ink = ready.removeValue(forKey: id) ?? Disk.queue.sync { Disk.drawing(book, id) }
        fetching.remove(id)
        if down { arranging = true }
        view.load(id, ink, print, Papers.page(book, print), desk?.size(id) ?? Paper.size, desk?.sheet(id) ?? .squares, desk?.gray(id) == true, desk?.pictures(id) ?? [], desk?.things(id) ?? [], board: board, at: down ? (near, offset(index)) : nil)
        if down { arranging = false }
        view.slides(true)
        views[id] = view
        if down { hand(view) } else { useTool() }
        zoomed(view)
    }

    private func retire(_ view: PageView) {
        if view === written { written = nil }
        view.finish()
        desk?.save()
        view.removeFromSuperview()
        if down { ready[view.id] = view.canvas.drawing }
        if spare.count < (down ? 4 : 2) { spare.append(view) }
    }

    // MARK: Adding and removing

    func insert(_ id: UUID, at index: Int) {
        if down {
            halt()
            let part = part
            pages.insert(id, at: index)
            if index <= at { at += 1 }
            stack(part)
            tile()
            return abs(index - at) > 1 ? go(to: index) : glide(to: index)
        }
        pages.insert(id, at: index)
        place(staying: true)
        if index <= at {
            // The open page stays in view, and the new one comes in from the left.
            at += 1
            arranging = true
            scroll.contentOffset.x += step
            arranging = false
        }
        wake(id, index)
        // Not past all the pages between, if the new one is far away.
        if abs(index - at) > 1 { go(to: index) } else { glide(to: index) }
    }

    func remove(_ id: UUID) {
        guard let index = pages.firstIndex(of: id) else { return }
        if down {
            // The next page comes to where it began, or the end of the one before.
            let part = index != at ? part : index == pages.count - 1 ? .greatestFiniteMagnitude : min(part, 0)
            halt()
            UIView.transition(with: self, duration: 0.3, options: .transitionCrossDissolve) {
                if let gone = self.views.removeValue(forKey: id) { self.retire(gone) }
                self.pages.remove(at: index)
                self.at = min(index < self.at ? self.at - 1 : self.at, self.pages.count - 1)
                self.stack(part)
                self.tile()
            }
            return desk?.turned(to: at) ?? ()
        }
        let gone = views.removeValue(forKey: id)
        let last = index == pages.count - 1
        pages.remove(at: index)
        at = min(index, pages.count - 1)
        if page == nil { tile() }
        arranging = true
        UIView.animate(withDuration: 0.35, delay: 0, options: .curveEaseInOut) {
            gone?.alpha = 0
            gone?.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            if last {
                self.scroll.contentOffset.x = self.step * CGFloat(self.at)
            } else {
                for (index, id) in self.pages.enumerated() { self.views[id]?.frame = self.frame(index) }
            }
        } completion: { _ in
            if let gone { self.retire(gone) }
            self.place()
            self.tile()
        }
        desk?.turned(to: at)
    }

    /// The same pages in another order, or with new ones among them.
    func arrange(_ pages: [UUID], at: Int) {
        let part = self.pages.indices.contains(self.at) && pages.indices.contains(at) && self.pages[self.at] == pages[at] ? part : 0
        self.pages = pages
        self.at = at
        guard laid != .zero else { return }
        halt()
        if down { stack(part) } else { place() }
        tile()
    }

    /// The pages follow each other the other way now.
    func turn() {
        UIView.transition(with: self, duration: 0.3, options: .transitionCrossDissolve) { self.open(self.book, pages: self.pages, at: self.at) }
    }

    /// A page has another shape. Its place in the window stays the same.
    func reshaped() { if laid != .zero { place() } }

    /// Slides to a neighbour. To a page further away it fades.
    func go(to index: Int) {
        guard pages.indices.contains(index), index != at else { return }
        page?.deselect()
        if abs(index - at) == 1 { return glide(to: index) }
        halt()
        UIView.transition(with: self, duration: 0.22, options: .transitionCrossDissolve) {
            self.at = index
            if self.down { self.stack(0) } else { self.place() }
            self.tile()
        }
        desk?.turned(to: index)
        desk?.rested()
    }

    func glide(to index: Int) {
        arrive()
        guard down else { return scroll.setContentOffset(CGPoint(x: step * CGFloat(index), y: 0), animated: true) }
        guard places.indices.contains(index), let page else { return }
        halt()
        let end = within(CGPoint(x: top.x, y: places[index].minY * near)).y, here = at
        if views[pages[index]] != nil { choose(index) }
        guard abs(end - top.y) > 1 else { return came(page) }
        (lead, goal) = (page, index)
        page.canvas.setContentOffset(CGPoint(x: top.x, y: end - head - places[here].minY * near), animated: true)
    }

    // MARK: Sliding

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        alone = false
        tile()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !arranging, bound == nil, !down, laid != .zero else { return }
        let index = min(max(Int((scroll.contentOffset.x / step).rounded()), 0), pages.count - 1)
        if index != at {
            page?.deselect()
            at = index
            if page == nil { tile() }
            desk?.turned(to: index)
        }
        ghost.pull = scroll.contentOffset.x - step * CGFloat(pages.count - 1)
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard ghost.armed, !ghost.isHidden else { return }
        targetContentOffset.pointee = scroll.contentOffset
        DispatchQueue.main.async { self.desk?.addPage(.last) }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { rest() } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { rest() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { rest() }

    private func rest() {
        tile()
        desk?.rested()
    }

    // MARK: Below each other

    /// How high the whole sheet is.
    private var sheet: Double { places.last.map { Double($0.maxY) } ?? 0 }

    /// Where the top of what is seen is on the open page, as a part of its width.
    private var part: Double { places.indices.contains(at) ? (top.y / near - places[at].minY) / places[at].width : 0 }

    /// How far away the sheet can go: until the highest page is seen as a whole.
    var least: Double {
        let whole = (bounds.height - head - 24) / tallest
        return whole < 0.85 ? whole : 1
    }

    /// How a page has to be scrolled to lie where it belongs.
    private func offset(_ index: Int) -> CGPoint { CGPoint(x: top.x, y: top.y - head - places[index].minY * near) }

    /// The nearest place where the sheet may rest.
    private func within(_ point: CGPoint) -> CGPoint {
        let size = CGSize(width: (places.first?.width ?? 0) * near, height: sheet * near), high = bounds.height - head
        let side = max(0, (room.width - size.width) / 2), half = max((high - size.height) / 2, 0), foot = size.height > high && head > 0 ? Self.foot : half
        return CGPoint(x: min(max(point.x, -side), max(-side, size.width + side - room.width)), y: min(max(point.y, -half), max(-half, size.height + foot - high)))
    }

    /// How far the end of the last page can be pulled up.
    static let foot = 84.0

    /// Lays the sheet out anew, with this part of the open page at the top.
    private func stack(_ part: Double) {
        guard laid != .zero, pages.indices.contains(at) else { return }
        let wide = min(room.width, 1.5 * Paper.size.width)
        var y = 0.0
        places = pages.map { id in
            let size = desk?.size(id) ?? Paper.size, place = CGRect(x: 0, y: y, width: wide, height: wide * size.height / size.width)
            y = place.maxY + Self.slit
            return place
        }
        tallest = max(places.map(\.height).max() ?? 1, 1)
        near = min(max(near, least), Self.most)
        top.y = min((places[at].minY + part * wide) * near, sheet * near)
        fetched = []
        arranging = true
        scroll.contentSize = CGSize(width: step, height: bounds.height)
        scroll.contentOffset = .zero
        arranging = false
        spread()
    }

    /// Puts every page where it belongs.
    private func spread() {
        guard laid != .zero, !places.isEmpty else { return }
        top = within(top)
        arranging = true
        for (id, view) in views {
            guard let index = pages.firstIndex(of: id), places.indices.contains(index) else { continue }
            if view.frame != frame(index) {
                view.frame = frame(index)
                view.layoutIfNeeded()
            }
            view.lie(above: places[index].minY, beyond: sheet - places[index].maxY)
            view.follow(near, offset(index))
        }
        arranging = false
        hint()
    }

    /// A page was moved or zoomed. The others go along.
    func moved(_ view: PageView) {
        guard down, !arranging, laid != .zero, views[view.id] === view, let here = pages.firstIndex(of: view.id), places.indices.contains(here) else { return }
        let now = view.near, corner = CGPoint(x: view.canvas.contentOffset.x, y: view.canvas.contentOffset.y + head + places[here].minY * now)
        if UIView.inheritedAnimationDuration > 0 {
            // What comes into sight on the way there comes along from where it is.
            UIView.performWithoutAnimation { for index in sight(0, corner, now) where views[pages[index]] == nil { wake(pages[index], index) } }
        }
        (lead, near, top) = (view, now, corner)
        arranging = true
        for (id, other) in views where other !== view { if let index = pages.firstIndex(of: id) { other.follow(near, offset(index)) } }
        arranging = false
        // What is circled or in the hand keeps its page open for as long as it can be seen.
        if goal == nil, view.canvas.isTracking || view.canvas.isDecelerating, page?.keeps != true || !sight(0).contains(at) { choose(read) }
        tile()
        hint()
    }

    /// The page that is read is the one a little above the middle. At the end it is the last one.
    private var read: Int {
        let high = bounds.height - head, end = within(CGPoint(x: 0, y: CGFloat.infinity)).y
        if end > 1, top.y >= end - 1 { return pages.count - 1 }
        return places.lastIndex { $0.minY <= (top.y + high * 0.4) / near } ?? 0
    }

    private func choose(_ index: Int) {
        guard index != at else { return }
        page?.deselect()
        at = index
        if page == nil { tile() }
        // The ruler lies on the open page.
        if desk?.ruled == true { DispatchQueue.main.async { self.useTool() } }
        desk?.turned(to: index)
    }

    /// The page that is touched is the open one from then on, also where several are in sight.
    private func take(_ view: PageView?) {
        if down, let view, let index = pages.firstIndex(of: view.id) { choose(index) }
    }

    /// The pages in the window, and so many windows before and after it.
    private func sight(_ more: Double, _ top: CGPoint? = nil, _ near: Double? = nil) -> [Int] {
        let top = top ?? self.top, near = near ?? self.near
        let start = (top.y - head - more * bounds.height) / near, end = (top.y - head + (1 + more) * bounds.height) / near
        return places.indices.filter { places[$0].maxY >= start && places[$0].minY <= end }
    }

    private func tileDown() {
        guard places.count == pages.count else { return }
        let kept = Set(sight(1).map { pages[$0] }).union([pages[at]])
        for (id, view) in views where !kept.contains(id) && view !== lead && !view.clings {
            views[id] = nil
            retire(view)
        }
        for index in Set(sight(0.5)).union([at]).sorted() where views[pages[index]] == nil { wake(pages[index], index) }
        fetch()
    }

    /// Reads the ink of the pages that come next, so that they don't hold up the finger.
    private func fetch() {
        let soon = sight(2.5)
        guard soon != fetched else { return }
        fetched = soon
        let ids = Set(soon.map { pages[$0] })
        for id in ready.keys where !ids.contains(id) { ready[id] = nil }
        for id in ids where views[id] == nil && ready[id] == nil && !fetching.contains(id) {
            fetching.insert(id)
            Disk.queue.async { [weak self, book] in
                let drawing = Disk.drawing(book, id)
                DispatchQueue.main.async {
                    // It may have been open in the meantime, and written on.
                    guard let self, self.book == book, self.fetching.remove(id) != nil, self.views[id] == nil, self.ready[id] == nil else { return }
                    self.ready[id] = drawing
                }
            }
        }
    }

    /// The pages have come to rest.
    func came(_ view: PageView) {
        guard down, lead == nil || view === lead, places.count == pages.count else { return }
        if let goal, pages.indices.contains(goal) { choose(goal) }
        (lead, goal) = (nil, nil)
        rest()
        desk?.undoChanged()
        // The next page to come needs no new canvas in the middle of a movement.
        if spare.isEmpty { DispatchQueue.main.async { if self.down, self.spare.isEmpty, self.lead == nil { self.spare.append(PageView()) } } }
    }

    /// They stop moving by themselves, right where they are.
    private func halt() {
        arrive()
        guard down else { return }
        for view in views.values { view.stop(within: false) }
        if goal != nil, let lead { lead.canvas.setContentOffset(lead.canvas.contentOffset, animated: false) }
        (lead, goal) = (nil, nil)
    }

    /// A touch stops the pages, also when it is on another one than the one that takes them along.
    private func landed(on part: UIView?, pencil: Bool) {
        let coasts = arrive()
        guard down else { return }
        let page = home(part), moves = coasts || goal != nil || views.values.contains { $0.canvas.isDecelerating }
        // The page under the finger stops by itself.
        for view in views.values where pencil || view !== page { view.stop(within: true) }
        if goal != nil { halt() }
        if moves { caught = .now }
    }

    /// The page that something is on.
    private func home(_ part: UIView?) -> PageView? { part.flatMap { part in views.values.first { part.isDescendant(of: $0) } } }

    /// A finger begins to move the pages. A second one on another page has nothing to add.
    func begins(_ view: PageView) {
        guard down else { return }
        others?.perform()
        others?.cancel()
        others = nil
        guard views.values.contains(where: { $0 !== view && $0.canvas.isDragging }) else { return }
        view.slides(false)
        view.slides(true)
    }

    /// Two fingers on two pages: neither of them would know that they zoom. And, where fingers write, any two that landed
    /// together. The system's gestures move and zoom a page for them, unless the line that the first has begun keeps those
    /// from hearing of both. Then the app does it.
    private func follow(_ now: Pair) {
        guard var start = span else {
            if !rests, !gripped { (span, steps) = (now, [now]) }
            return
        }
        steps = steps.suffix(7) + [now]
        if grip == nil {
            // The hand of someone who writes touches here and there. Only what moves is meant.
            let far = max(abs(now.long - start.long), hypot(now.at.x - start.at.x, now.at.y - start.at.y))
            guard !rests, far > 10 else { return }
            spotter.still = false
            if fingers, views.values.contains(where: \.slidesNow) { return grip = .given }
            let turns = turns
            guard turns || !fingers || far > 26 else { return }
            // It begins where they were just before, so that the page misses nothing of their way.
            start = steps.dropLast().last ?? start
            span = start
            if turns {
                (alone, grip) = (false, .turn(from: scroll.contentOffset.x))
                tile()
            } else {
                if !fingers { page?.deselect() }
                for view in views.values { view.slides(false) }
                grip = .zoom(on: down ? CGPoint(x: (top.x + start.at.x) / near, y: (top.y - head + start.at.y) / near) : page?.spot(from: self, start.at) ?? .zero, near: down ? near : page?.near ?? 1)
            }
        }
        switch grip {
        case .turn(let from):
            // Past the first and the last page it gets harder, as everywhere.
            let x = from - now.at.x + start.at.x, end = step * CGFloat(pages.count - 1), over = max(-x, x - end, 0)
            let less = (1 - 1 / (over * 0.55 / step + 1)) * step
            scroll.contentOffset.x = over == 0 ? x : x < 0 ? -less : end + less
        case .zoom(let on, let near):
            let near = near * now.long / max(start.long, 1)
            guard down else {
                if let page { page.pinch(on, at: page.convert(now.at, from: self), near: near) }
                break
            }
            self.near = min(max(near, least), Self.most)
            top = CGPoint(x: on.x * self.near - now.at.x, y: on.y * self.near - now.at.y + head)
            spread()
            if !sight(0).contains(at) { choose(read) }
            tile()
        case .given, nil: break
        }
    }

    /// One of the two has left. The page goes on a little, or the next one comes.
    private func parted(_ time: TimeInterval) {
        let (grip, steps) = (grip, steps)
        (span, self.grip, self.steps) = (nil, nil, [])
        guard let grip else { return }
        if !gripped, desk?.writing != true { for view in views.values { view.slides(true) } }
        // How fast they were in the end, if they haven't rested before.
        var speed = CGPoint.zero
        if let last = steps.last, time - last.time < 0.1, let first = steps.first(where: { last.time - $0.time < 0.09 }), last.time - first.time > 0.01 {
            speed = CGPoint(x: (last.at.x - first.at.x) / (last.time - first.time), y: (last.at.y - first.at.y) / (last.time - first.time))
        }
        switch grip {
        case .turn(let from):
            if ghost.armed, !ghost.isHidden { return DispatchQueue.main.async { self.desk?.addPage(.last) } }
            let gone = scroll.contentOffset.x - from, on = abs(speed.x) > 250 ? speed.x * gone < 0 : abs(gone) > step / 3
            slide(to: min(max(Int((from / step).rounded()) + (on ? gone > 0 ? 1 : -1 : 0), 0), pages.count - 1), -speed.x)
        case .zoom:
            coast.go { [weak self] _, time in
                guard let self, hypot(speed.x, speed.y) > 30, self.push(CGPoint(x: speed.x * time, y: speed.y * time)) else { return false }
                // As fast as everything else in the system slows down.
                let slower = pow(0.998, time * 1000)
                speed = CGPoint(x: speed.x * slower, y: speed.y * slower)
                return true
            } ends: { [weak self] in self?.rest() }
        case .given: break
        }
    }

    /// Moves the page a little. False if it can't go further.
    private func push(_ way: CGPoint) -> Bool {
        guard down else { return page?.push(way) ?? false }
        let before = top
        top = CGPoint(x: top.x - way.x, y: top.y - way.y)
        spread()
        if page?.keeps != true || !sight(0).contains(at) { choose(read) }
        tile()
        return abs(top.x - before.x) + abs(top.y - before.y) > 0.01
    }

    /// The pages go on as fast as the fingers were, until this one is there, without swinging.
    private func slide(to index: Int, _ speed: CGFloat) {
        let end = step * CGFloat(index), far = scroll.contentOffset.x - end, stiff = 16.0
        bound = end
        if index != at {
            page?.deselect()
            at = index
            if page == nil { tile() }
            desk?.turned(to: index)
        }
        coast.go { [weak self] since, _ in
            let left = (far + (speed + stiff * far) * since) * exp(-stiff * since), goes = abs(left) > 0.3 || since < 0.1
            self?.put(goes ? end + left : end)
            if !goes { self?.bound = nil }
            return goes
        } ends: { [weak self] in self?.rest() }
    }

    /// Where the pages are now, side by side.
    private func put(_ x: CGFloat) {
        arranging = true
        scroll.contentOffset.x = x
        arranging = false
        ghost.pull = x - step * CGFloat(pages.count - 1)
    }

    /// What still moves by itself stops. Pages that are on their way are there. False if nothing did.
    @discardableResult private func arrive() -> Bool {
        let moved = coast.stop()
        if let bound { put(bound) }
        bound = nil
        return moved
    }

    /// What undo and redo are about.
    var undoes: PageView? {
        guard down, let written, views[written.id] === written, places.count == pages.count, let index = pages.firstIndex(of: written.id), sight(0).contains(index) else { return page }
        return written
    }

    /// The page at a point of the window. Between two it is the nearer one.
    func page(at point: CGPoint) -> PageView? {
        guard down, !places.isEmpty else { return page }
        // What is in the hand can reach over the edge of its page.
        if let view = views.values.first(where: { $0.grips($0.convert(point, from: self)) }) { return view }
        let y = (top.y - head + point.y) / near
        let index = places.lastIndex { $0.minY - Self.slit / 2 <= y } ?? 0
        return views[pages[index]]
    }

    /// A page lies over the whole window, but takes only the touches that are its own.
    func owns(_ view: PageView, _ point: CGPoint) -> Bool {
        guard down else { return true }
        // Fingers that write belong together: a second one means to zoom or to move. Under a Pencil, the hand may lie on
        // another page.
        if fingers, let first = home(spotter.first) { return first === view }
        let point = convert(point, from: view)
        return !hints(at: point) && page(at: point) === view
    }

    // MARK: A new page at the end

    /// Lets the hint for a new page go along, below the last one.
    private func hint() {
        guard let last = places.last else { return }
        ghost.frame = CGRect(x: Self.gap / 2 - top.x, y: (last.maxY + Self.slit) * near - top.y + head, width: last.width * near, height: last.height * near)
        ghost.pull = top.y - within(top).y
    }

    /// Below the last page a tap adds one.
    func hints(at point: CGPoint) -> Bool { down && !ghost.isHidden && ghost.spot.contains(ghost.convert(point, from: self)) }

    /// The pages were let go. Far enough past the end, that adds one.
    func pulled(_ view: PageView) -> Bool {
        guard down, view === lead, ghost.armed, !ghost.isHidden else { return false }
        DispatchQueue.main.async { self.desk?.addPage(.last) }
        return true
    }

    /// A line that was written over a window goes onto the page below it.
    func write(_ touches: [Touched]) {
        guard let first = touches.first, let page = page(at: convert(first.at, from: nil)) else { return }
        take(page)
        page.write(touches)
    }
}

/// Waits past the last page: a dashed sheet with a plus that fills when letting go adds a page.
private final class NewPageHint: UIView {
    private let sheet = CAShapeLayer()
    private let plus = UIImageView(image: UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)))
    private let label = UILabel()
    private static let blue = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1)

    private(set) var armed = false {
        didSet {
            guard armed != oldValue else { return }
            if armed, !isHidden { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 0) {
                self.plus.transform = self.armed ? CGAffineTransform(scaleX: 1.2, y: 1.2) : .identity
                self.plus.backgroundColor = self.armed ? Self.blue : .white
                self.plus.tintColor = self.armed ? .white : Self.blue
            }
        }
    }

    /// Where the pages begin.
    var top = 12.0 { didSet { setNeedsLayout() } }
    /// It waits below the last page, and not beside it.
    var below = false { didSet { setNeedsLayout() } }

    /// The plus and its words, below the last page.
    var spot: CGRect { CGRect(x: bounds.midX - 76, y: 0, width: 152, height: 72) }

    /// How far it is pulled into view.
    var pull = 0.0 { didSet { armed = pull > 66 } }

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        sheet.fillColor = UIColor.white.withAlphaComponent(0.35).cgColor
        sheet.strokeColor = UIColor.black.withAlphaComponent(0.3).cgColor
        sheet.lineDashPattern = [8, 6]
        sheet.lineWidth = 1.5
        layer.addSublayer(sheet)
        plus.contentMode = .center
        plus.backgroundColor = .white
        plus.tintColor = Self.blue
        plus.layer.cornerRadius = 22
        label.text = String(localized: "New page")
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        addSubview(plus)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func layoutSubviews() {
        super.layoutSubviews()
        sheet.path = UIBezierPath(rect: bounds.inset(by: UIEdgeInsets(top: below ? 1 : top, left: 1, bottom: 12, right: 1))).cgPath
        plus.bounds = CGRect(x: 0, y: 0, width: 44, height: 44)
        plus.center = below ? CGPoint(x: bounds.midX - 36, y: 35) : CGPoint(x: 36, y: bounds.midY)
        label.frame = below ? CGRect(x: bounds.midX - 6, y: 27, width: 72, height: 16) : CGRect(x: 2, y: bounds.midY + 30, width: 68, height: 16)
    }
}

/// The pages beside each other.
private final class Rail: UIScrollView {
    /// Whether what touches it now may be the hand of someone who writes, or means something else.
    var waits: () -> Bool = { false }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        // A mouse wheel or a trackpad moves them without touching.
        if gesture.view === self, gesture.numberOfTouches > 0, waits() { return false }
        return super.gestureRecognizerShouldBegin(gesture)
    }
}

/// Two fingers: the middle between them, how far they are from each other, and when that was.
private struct Pair {
    var at: CGPoint
    var long: Double
    var time: TimeInterval
}

/// What two fingers do. They hold a place of the page between them, however near it is, or they turn the page. Or the
/// system's own gestures have taken them.
private enum Grip {
    case zoom(on: CGPoint, near: Double)
    case turn(from: CGFloat)
    case given
}

/// Moves something a little further each time the screen is drawn, until it is there.
private final class Coast {
    private var link: CADisplayLink?
    private var begun = 0.0
    private var last = 0.0
    private var step: (Double, Double) -> Bool = { _, _ in false }
    private var ends: () -> Void = {}

    /// It is told how many seconds have gone since it began, and since the last time.
    func go(_ step: @escaping (Double, Double) -> Bool, ends: @escaping () -> Void) {
        stop()
        (self.step, self.ends) = (step, ends)
        begun = CACurrentMediaTime()
        last = begun
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = max(link.targetTimestamp, last)
        let goes = step(now - begun, now - last)
        last = now
        if !goes { stop() }
    }

    /// Whether it was still moving.
    @discardableResult func stop() -> Bool {
        guard let link else { return false }
        link.invalidate()
        self.link = nil
        // A touch that stops it has no time to wait for what comes now.
        DispatchQueue.main.async(execute: ends)
        (step, ends) = ({ _, _ in false }, {})
        return true
    }
}

/// Notices where something touches. It never takes a touch for itself.
private final class Spotter: UIGestureRecognizer {
    var after: () -> Void = {}
    /// Right away with what was touched and whether by a Pencil, and once everyone else has seen the touch.
    var landed: (UIView?, Bool) -> Void = { _, _ in }
    var touched: (CGPoint, Bool) -> Void = { _, _ in }
    /// The Pencil has left the screen.
    var lifted: () -> Void = {}
    /// Whether two things that were touched are on different pages.
    var apart: (UIView?, UIView?) -> Bool = { _, _ in false }
    /// Whether fingers write. Two that land together then mean the page, wherever they are.
    var writes: () -> Bool = { false }
    /// Whether this is the ruler. Two fingers turn it, and one can hold it while another writes.
    var rules: (UIView?) -> Bool = { _ in false }
    /// Two fingers that move and zoom, and when one of them was lifted.
    var spans: (Pair) -> Void = { _ in }
    var parts: (TimeInterval) -> Void = { _ in }
    /// A finger has landed right after another, or beside two that did.
    var paired: () -> Void = {}
    /// So many fingers have landed and left together, and stayed where they were.
    var tapped: (Int) -> Void = { _ in }
    /// A finger on the screen, and what it landed on: a touch that a gesture has taken doesn't say that any more.
    private struct Tip {
        let touch: UITouch, on: UIView?, from: CGPoint, since: TimeInterval
        /// How far it has gone.
        func far(in view: UIView?) -> Double {
            let now = touch.location(in: view)
            return hypot(now.x - from.x, now.y - from.y)
        }
    }
    private var fingers: [Tip] = []
    private var pencils: Set<UITouch> = []
    private var wide = false
    /// The first two landed together. They belong together until all have left the screen.
    private(set) var twins = false
    /// Since the first of them landed: when that was, how many there were at once, and whether none has moved.
    private var since = 0.0
    private var most = 0
    var still = false
    /// What the first of them touched.
    var first: UIView? { fingers.first?.on }
    var pencil: Bool { !pencils.isEmpty }
    var many: Bool { fingers.count > 1 }
    /// Those that leave the notebook. While fingers write, none of them does.
    private var leaves: [ObjectIdentifier] = []

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    /// The first two.
    var pair: Pair? {
        guard many else { return nil }
        let one = fingers[0].touch, other = fingers[1].touch, a = one.location(in: view), b = other.location(in: view)
        return Pair(at: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), long: Double(hypot(a.x - b.x, a.y - b.y)), time: max(one.timestamp, other.timestamp))
    }

    func hold(_ gesture: UIGestureRecognizer) { leaves.append(ObjectIdentifier(gesture)) }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    override func shouldBeRequiredToFail(by other: UIGestureRecognizer) -> Bool { leaves.contains(ObjectIdentifier(other)) && writes() }

    /// The second one belongs to the first if it comes soon after it, or while that one still rests where it landed.
    private var together: Bool {
        let late = fingers[1].since - fingers[0].since
        return (late < StripView.together || late < 0.6 && fingers[0].far(in: view) < 6) && !rules(fingers[0].on) && !rules(fingers[1].on)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            let pencil = touch.type == .pencil
            landed(touch.view, pencil)
            if pencil {
                pencils.insert(touch)
                still = false
                // The Pencil writes, whatever the hand does.
                if wide { end() }
            } else {
                if fingers.isEmpty { (since, most, still) = (touch.timestamp, 0, pencils.isEmpty) }
                fingers.append(Tip(touch: touch, on: touch.view, from: touch.location(in: view), since: touch.timestamp))
                most = max(most, fingers.count)
            }
        }
        if pencils.isEmpty, many {
            if !twins, together { twins = true }
            if twins { paired() }
            if !wide, writes() ? twins : fingers.count == 2 && apart(fingers[0].on, fingers[1].on) {
                wide = true
                say()
            }
        }
        guard let touch = touches.first(where: { $0.type == .pencil }) ?? touches.first else { return }
        let point = touch.location(in: view), pencil = touch.type == .pencil
        DispatchQueue.main.async { self.touched(point, pencil) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if still, fingers.contains(where: { $0.far(in: view) > 14 }) { still = false }
        if wide { say() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        still = false
        lift(touches)
    }

    private func say() { if let pair { spans(pair) } }

    private func lift(_ touches: Set<UITouch>) {
        let time = touches.map(\.timestamp).max() ?? .infinity
        if wide, fingers.prefix(2).contains(where: { touches.contains($0.touch) }) { end(time) }
        fingers.removeAll { touches.contains($0.touch) }
        if fingers.isEmpty { after() }
        if fingers.isEmpty {
            if twins, still, writes(), time - since < 0.5 { tapped(most) }
            (twins, still) = (false, false)
        }
        if !pencils.isDisjoint(with: touches) { lifted() }
        pencils.subtract(touches)
        if fingers.isEmpty, pencils.isEmpty { state = .failed }
    }

    private func end(_ time: TimeInterval = .infinity) {
        wide = false
        parts(time)
    }

    override func reset() {
        super.reset()
        if wide { end() }
        (fingers, pencils, twins, still) = ([], [], false, false)
    }
}

/// A tap with several fingers. The one of the system looks only at the middle between them, which stays where it is
/// when two fingers zoom, so that a zoom would take back what was written.
private final class StillTap: UITapGestureRecognizer {
    private var starts: [ObjectIdentifier: CGPoint] = [:]

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches { starts[ObjectIdentifier(touch)] = touch.location(in: nil) }
        super.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        for touch in touches {
            guard let start = starts[ObjectIdentifier(touch)] else { continue }
            let now = touch.location(in: nil)
            if hypot(now.x - start.x, now.y - start.y) > 14, state == .possible { state = .failed }
        }
    }

    override func reset() {
        super.reset()
        starts = [:]
    }
}
