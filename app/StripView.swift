import UniformTypeIdentifiers
import PencilKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The pages of a notebook, side by side or below each other. Side by side, a finger slides them one at a time. Below
/// each other they are one long sheet. Pulling past the first or the last one adds a page there. Only the open page and
/// its neighbours are alive.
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
    /// The same before the first page.
    private let early = NewPageHint(early: true)
    private var book = UUID()
    private var pages: [UUID] = []
    private var views: [UUID: PageView] = [:]
    private var spare: [PageView] = []
    private var laid = CGSize.zero
    private var arranging = false
    private var release: DispatchWorkItem?
    private var others: DispatchWorkItem?
    /// How much of the right side the answers take. The page makes room for them. Where they are there from the start, it
    /// needn't glide.
    var side = 0.0 { didSet { if side != oldValue, laid != .zero { if wanted == nil { makeRoom() } else { setNeedsLayout() } } } }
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
    /// Two fingers that landed on two pages: where they were, and once they move, which place of the sheet stays between
    /// them and how near it was.
    private var span: (at: CGPoint, long: Double)?
    private var grip: (on: CGPoint, near: Double)?
    /// How near the sheet was when a finger began to move it. Whoever zooms it means no new page.
    private var since = 1.0
    private var zooms: Bool { abs(near / since - 1) > 0.08 }
    /// When a touch last stopped the pages. It was no tap.
    private var caught = Date.distantPast
    /// How a notebook was left: its open page, how near that was, and which point of it was at the upper left of what is
    /// seen, where a page begins.
    struct Look {
        var page: UUID
        var near: Double
        var corner: CGPoint
    }
    var look: Look? { laid == .zero ? wanted : page.map { Look(page: $0.id, near: down ? near : $0.near, corner: $0.corner) } }
    /// It is to be seen like this again. The header and the answers get their sizes a moment later: until then it counts,
    /// unless the page is touched before.
    var wanted: Look?
    /// Ink that will be needed soon. It is read beside the main thread.
    private var ready: [UUID: PKDrawing] = [:]
    private var fetching: Set<UUID> = []
    private var fetched: [Int] = []

    /// How much of the top lies under the header. While it is only read, there is no header.
    private var head: CGFloat { desk?.still == true ? 0 : safeAreaInsets.top + (desk?.bar ?? 0) }
    /// How much of that are glasses that float over the paper: a page begins behind them, and can be pulled down until its
    /// first line is clear of them. Without a bar of tabs it begins at the very top of the screen. A whiteboard is behind
    /// everything anyway.
    private var lap: CGFloat {
        guard let desk, !desk.still, !board, desk.afloat > 0 else { return 0 }
        return desk.afloat < desk.bar ? desk.afloat : head
    }
    /// The same, as the pages were laid out with it.
    private var lapped = 0.0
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
        scroll.waits = { [weak self] in self.map { $0.fingers && ($0.rests || $0.spotter.many && !$0.turns) } ?? false }
        if #available(iOS 26, *) { scroll.topEdgeEffect.isHidden = true }
        scroll.panGestureRecognizer.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        scroll.addSubview(ghost)
        scroll.addSubview(early)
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
        spotter.spans = { [weak self] in self?.zoom($0) }
        spotter.paired = { [weak self] in
            self?.paired()
            // A gesture that hears of this finger only now takes it for the first one.
            DispatchQueue.main.async { if self?.spotter.twins == true { self?.paired() } }
        }
        spotter.lifted = { [weak self] in if self?.fingers == true { self?.wrote = .now } }
        spotter.emptied = { [weak self] in self?.emptied() }
        spotter.touched = { [weak self] point, pencil in
            guard let self else { return }
            self.desk?.closeMenu()
            for view in self.down || self.gripped ? Array(self.views.values) : [self.page].compactMap({ $0 }) { view.touched(self.convert(point, to: nil)) }
            guard pencil else { return }
            self.tip = point
            self.wrote = .now
            if !UserDefaults.standard.bool(forKey: "pencil") {
                UserDefaults.standard.set(true, forKey: "pencil")
                self.pencilOnly()
            }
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
        Task { await Nib.learn() }
        for name in [Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(closed), name: UIScene.didDisconnectNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// Going to the right turns a page back. It never leaves the notebook, except where that is only read.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let here = window?.windowScene { scene = here }
        guard window != nil, UIDevice.current.userInterfaceIdiom == .pad else { return }
        desk?.shown()
        var part = next
        while let one = part, !(one is UINavigationController) { part = one.next }
        guard let stack = part as? UINavigationController else { return }
        stack.interactivePopGestureRecognizer?.require(toFail: scroll.panGestureRecognizer)
        if #available(iOS 26, *) { stack.interactiveContentPopGestureRecognizer?.require(toFail: scroll.panGestureRecognizer) }
    }

    /// The app's window in which it was seen last.
    private weak var scene: UIWindowScene?

    /// The whole window was closed. If it was the last one, SwiftUI tells nobody that its pages have gone
    /// (https://developer.apple.com/forums/thread/759488). The notebook would count as open until the app is started anew:
    /// nothing new from another device would come into it, and its pages would stay in the memory.
    @objc private func closed(_ note: Notification) {
        if let scene, scene === note.object as AnyObject? { desk?.close() }
    }

    /// From the first touch of a Pencil on, fingers no longer write: as soon as this first line is done.
    private func pencilOnly() {
        guard resting else { return useTool() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.pencilOnly() }
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        // It may be the end of the touch that has selected something.
        guard !selecting, !waits, Date.now.timeIntervalSince(selected) > 0.2, Date.now.timeIntervalSince(caught) > 0.5 else { return }
        let point = tap.location(in: self)
        if hints(at: point) { return desk?.addPage(.last) ?? () }
        let pages = down ? Array(views.values) : [page].compactMap { $0 }
        // Where fingers write, this was a dot, and the page knows what that means.
        if !fingers || desk?.tool.writes != true || desk?.still == true || desk?.reading == true, pages.contains(where: { $0.putAway(at: $0.spot(from: self, point)) || $0.peel(at: $0.spot(from: self, point)) }) { return }
        if pages.contains(where: { $0.tapsWords(at: $0.spot(from: self, point)) }) { return }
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
    func paired() {
        guard fingers else { return }
        for view in views.values { view.giveUp() }
        hold(false, meant: false)
    }

    /// Two fingers go sideways together, and the page under them can't go any further that way: they turn it. Often the
    /// second lands when the first is on its way already, and for a moment only that one moves on. It is no zoom as long as
    /// they don't go against each other. When one of them rests, they come apart by twice as much as their middle moves: that
    /// is one. Less than that is two fingers that aren't equally fast yet, and iPadOS asks only once.
    private var turns: Bool {
        guard fingers, !down, !board, !gripped, spotter.twins, let way = spotter.way else { return false }
        let lead = spotter.lead, late = abs(lead.dx) > 12 && abs(lead.dx) > 2 * abs(lead.dy) && lead.dx * way.x > 0
        return abs(way.x) > abs(way.y) && abs(way.apart) < abs(way.x) * (late ? 2.2 : 1.2) && page?.ends(way.x) != false
    }

    /// Whether fingers can move or zoom a page now. Not while one of them is at work with a tool, nor when they turn it.
    func moves(_ view: PageView) -> Bool { !fingers || !turns && !scroll.isDragging && (spotter.twins || !view.works) }
    static var gestures: Bool { UserDefaults.standard.object(forKey: "gestures") as? Bool ?? true }
    /// Once there is a Pencil, only it writes, and a hand can rest on the page. Turned off, fingers write too.
    static var palm: Bool { UserDefaults.standard.object(forKey: "palm") as? Bool ?? true }
    /// Whether fingers write, here or on any other paper.
    static var byFinger: Bool {
        let penOnly = palm && (UIPencilInteraction.prefersPencilOnlyDrawing || UserDefaults.standard.bool(forKey: "pencil"))
        return !(penOnly && UIDevice.current.userInterfaceIdiom == .pad)
    }
    /// Pulling past the first or the last page adds one there.
    static var pulls: Bool { UserDefaults.standard.object(forKey: "pull.adds") as? Bool ?? true }

    /// Two fingers take back, three bring again.
    @objc private func tappedWithMore(_ tap: UITapGestureRecognizer) {
        guard Self.gestures, !rests, let desk, !desk.reading, !desk.still else { return }
        if tap.numberOfTouchesRequired == 2 { desk.undo() } else { desk.redo() }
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
    /// On this page.
    private weak var chooser: PageView?
    /// Counts the fingers that were held. The words under this one are still being read.
    private var presses = 0
    private var waits = false

    /// Where fingers don't write, one that is held selects the printed word under it. Where there is none, it opens the
    /// menu that a squeezed Pencil Pro opens.
    @objc private func pressed(_ press: UILongPressGestureRecognizer) {
        let point = press.location(in: self)
        switch press.state {
        case .began:
            guard desk != nil, let page = page(at: point), !fingers, !resting, !page.holds(from: self, point) else { return }
            take(page)
            presses += 1
            guard let reading = page.readsWords(in: book) else { return held(page, at: point, still: true) }
            waits = true
            let mine = presses, id = page.id, began = Date()
            Task { [weak self, weak page] in
                await reading.value
                guard let self, mine == self.presses else { return }
                self.waits = false
                guard let page, page === self.page, page.id == id, !self.fingers, !self.resting, !page.holds(from: self, point) else { return }
                // By now the finger may have moved on, to turn the page, or be gone for long.
                let still = press.state == .began || press.state == .changed, now = press.location(in: self)
                guard still ? hypot(now.x - point.x, now.y - point.y) < 30 : -began.timeIntervalSinceNow < 1 else { return }
                self.held(page, at: point, still: still)
            }
        case .changed: if selecting, let chooser { chooser.selects(to: chooser.spot(from: self, point)) }
        default:
            if waits { (waits, selected) = (false, .now) }
            guard selecting else { return }
            (selecting, selected) = (false, .now)
            hold(false)
            chooser?.selected()
        }
    }

    /// - Parameter still: the finger is still there.
    private func held(_ page: PageView, at point: CGPoint, still: Bool) {
        let spot = page.spot(from: self, point)
        if page.selects(at: spot, in: book) {
            guard still else {
                selected = .now
                return page.selected()
            }
            (selecting, chooser) = (true, page)
            hold(true)
        } else if Self.gestures {
            desk?.holdDown(at: convert(point, to: nil), on: spot)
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
        for view in views.values { retire(view) }
        views = [:]
        self.book = book
        self.pages = pages
        self.at = at
        down = desk?.down == true && !board
        (places, near, top, lead, goal, written) = ([], 1, .zero, nil, nil, nil)
        lapped = lap
        (ready, fetching, fetched) = ([:], [], [])
        scroll.isScrollEnabled = !board && !down
        (ghost.below, early.below) = (down, down)
        useTool()
        if wanted != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.wanted = nil } }
        if laid != .zero {
            place()
            comeBack()
            tile()
        }
    }

    /// Shows the open page as it was left, if it is that one.
    private func comeBack() {
        guard let wanted, laid != .zero, pages.indices.contains(at), pages[at] == wanted.page else { return }
        guard down else { return page?.look(wanted) ?? () }
        guard places.indices.contains(at), let size = desk?.size(wanted.page) else { return }
        near = min(max(wanted.near, least), Self.most)
        let zoom = places[at].width / size.width * near
        top = CGPoint(x: wanted.corner.x * zoom, y: places[at].minY * near + wanted.corner.y * zoom + lap)
        spread()
    }

    // MARK: Tools

    func useTool() {
        let reading = desk.map { $0.reading || $0.still } ?? false
        fingers = !reading && Self.byFinger
        for hint in [ghost, early] { hint.isHidden = reading || board || !Self.pulls }
        if board { scroll.isScrollEnabled = false }
        // Two fingers on a page zoom it; they don't slide it away.
        scroll.panGestureRecognizer.minimumNumberOfTouches = fingers ? 2 : 1
        scroll.panGestureRecognizer.maximumNumberOfTouches = fingers ? .max : 1
        scroll.shares = fingers && !down && !board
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

    /// What the AI points at has changed.
    func layRemarks() { for (id, view) in views { view.show(desk?.remarks(id) ?? []) } }

    /// Other shapes, notes and comments for a page. False, if it isn't there just now.
    func lay(_ things: [Thing], on page: UUID) -> Bool {
        views[page].map { $0.lay(things) } != nil
    }

    /// A page, if it is there just now.
    func view(_ page: UUID) -> PageView? { views[page] }

    /// Whether it is the open one, or one of several in sight.
    func opens(_ view: PageView) -> Bool { down || view === page }

    /// Keeps what is being typed on a page as it is now.
    func note() { for view in views.values { view.note() } }

    /// The pages have another template.
    func layPaper() { for (id, view) in views { view.lay(desk?.sheet(id) ?? .squares, desk?.tint(id) ?? .blue) } }

    /// The header has gone, to read on the whole screen, or is back.
    func stillChanged() {
        page?.deselect()
        useTool()
        UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction) { self.layOver() }
    }

    /// A picture is in the hand: the pages stay where they are.
    func holding(_ on: Bool, _ view: PageView) {
        // The page that was open until now puts down what it has in the hand.
        if on { take(view) }
        gripped = on
        scroll.isScrollEnabled = !on && !board && !down
        guard down else { return }
        for view in views.values { view.slides(!on) }
        // What reaches over the edge of its page lies over the next one.
        if on { scroll.bringSubviewToFront(view) }
    }

    /// The last touch has left the pages. What is still held then was held for one that never came to its end: its page
    /// may have gone away under it. Otherwise no page would turn any more, and half of the buttons would stay away.
    private func emptied() {
        calming?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.spotter.free, !self.traced else { return }
            if self.gripped, !self.views.values.contains(where: \.grips), let view = self.views.values.first { self.holding(false, view) }
            let stuck = !self.gripped && self.grip == nil && !self.down && !self.board && !self.scroll.panGestureRecognizer.isEnabled
            if self.desk?.writing == true || stuck { self.hold(false) }
        }
        calming = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }
    private var calming: DispatchWorkItem?
    /// The Pencil writes through the window for questions: that touch isn't one of these.
    var traced = false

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
        comeBack()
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
        for hint in [ghost, early] { hint.top = safeAreaInsets.top + 10 }
        arranging = true
        for view in views.values { view.cover(head, lap) }
        arranging = false
        // What was at the top stays there, also if that is now behind glasses.
        top.y = far + lap
        lapped = lap
        if down { spread() }
        guard wanted != nil else { return }
        comeBack()
        tile()
    }

    /// Below each other, all of them are where the window is.
    private func frame(_ index: Int) -> CGRect {
        CGRect(x: (down ? 0 : step * CGFloat(index)) + Self.gap / 2, y: 0, width: room.width, height: bounds.height)
    }

    /// Puts everything where it belongs, with the open page in view.
    private func place(staying: Bool = false) {
        if down { return stack(part) }
        arranging = true
        scroll.contentSize = CGSize(width: step * CGFloat(pages.count), height: bounds.height)
        for (index, id) in pages.enumerated() { views[id]?.frame = frame(index) }
        ghost.frame = frame(pages.count)
        early.frame = frame(-1)
        if !staying { scroll.contentOffset = CGPoint(x: step * CGFloat(at), y: 0) }
        arranging = false
    }

    /// Brings the open page and its neighbours to life and rests the others.
    private func tile() {
        guard laid != .zero, desk != nil else { return }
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
        let begun = CACurrentMediaTime()
        defer { (Leaf.times, Leaf.spent) = (Leaf.times + 1, Leaf.spent + CACurrentMediaTime() - begun) }
        let print = desk?.print(id), ink = ready.removeValue(forKey: id) ?? Disk.queue.sync { Disk.drawing(book, id) }
        fetching.remove(id)
        let view = canvas(for: ink)
        view.strip = self
        view.alpha = 1
        view.transform = .identity
        view.frame = frame(index)
        view.cover(head, lap)
        view.lie(above: down ? places[index].minY : 0, beyond: down ? sheet - places[index].maxY : 0)
        scroll.addSubview(view)
        view.layoutIfNeeded()
        if down { arranging = true }
        view.load(id, ink, print, Papers.page(book, print), desk?.size(id) ?? Paper.size, desk?.sheet(id) ?? .squares, desk?.tint(id) ?? .blue, desk?.pictures(id) ?? [], desk?.things(id) ?? [], board: board, at: down ? (near, offset(index)) : nil, as: id == wanted?.page ? wanted : nil)
        if down { arranging = false }
        view.show(desk?.remarks(id) ?? [], slowly: false)
        view.slides(true)
        views[id] = view
        if down { hand(view) } else { useTool() }
        zoomed(view)
    }

    /// An empty page gets a canvas that never had ink. Any other one could show what was written on it before.
    private func canvas(for ink: PKDrawing) -> PageView {
        if Leaf.mode == 0 { return spare.popLast() ?? made() }
        let empty = ink.strokes.isEmpty
        // One that was put away this very moment can still have a step for undo that iOS closes only at the end of its turn.
        // Wiped before that, there would be nothing to close, and iOS can stop an app for it.
        let free = spare.indices.filter { spare[$0].canvas.undo.groupingLevel == 0 }
        guard let index = free.last(where: { spare[$0].inked != empty }) ?? (empty ? nil : free.last) else { return made() }
        return spare.remove(at: index)
    }

    private func made() -> PageView {
        let begun = CACurrentMediaTime()
        defer { (Leaf.made, Leaf.making) = (Leaf.made + 1, Leaf.making + CACurrentMediaTime() - begun) }
        return PageView()
    }

    /// The next page needs no new canvas in the middle of a movement, also if it is empty.
    private func prepare() {
        DispatchQueue.main.async {
            guard self.lead == nil, !self.scroll.isDragging, !self.scroll.isDecelerating, !self.spare.contains(where: { !$0.inked }) else { return }
            self.spare.append(PageView())
        }
    }

    /// Memory is short: what only waits for its turn goes.
    func slim() { spare = [] }

    /// The notebook is closed, and everything in it is saved. Its pages go, whatever becomes of the rest.
    func empty() {
        desk = nil
        others?.cancel()
        for view in views.values {
            view.putAway()
            view.removeFromSuperview()
        }
        (views, spare, ready, fetching, fetched) = ([:], [], [:], [], [])
    }

    private func retire(_ view: PageView) {
        if view === written { written = nil }
        view.finish()
        desk?.save()
        view.putAway()
        view.removeFromSuperview()
        if down { ready[view.id] = view.canvas.drawing }
        if !view.worn, spare.filter({ $0.inked == view.inked }).count < (down ? 4 : 2) { spare.append(view) }
    }

    // MARK: Adding and removing

    func insert(_ id: UUID, at index: Int) {
        if down {
            halt()
            // Pulled past the first page, the open one stays under the finger.
            let part = part(at: top.y - lapped)
            pages.insert(id, at: index)
            if index <= at { at += 1 }
            stack(part)
            tile()
            return abs(index - at) > 1 ? go(to: index) : glide(to: index)
        }
        // It may be on its way back from beyond the first page.
        if index <= at, scroll.isDecelerating { scroll.setContentOffset(scroll.contentOffset, animated: false) }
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
            UIView.transition(with: self, duration: 0.3, options: Self.fade) {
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
        UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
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
        UIView.transition(with: self, duration: 0.3, options: Self.fade) { self.open(self.book, pages: self.pages, at: self.at) }
    }

    /// A page has another shape. Its place in the window stays the same.
    func reshaped() { if laid != .zero { place() } }

    /// A line that is begun meanwhile counts. The system would drop every touch that lands on something that is moving.
    static let fade: UIView.AnimationOptions = [.transitionCrossDissolve, .allowUserInteraction]

    /// Slides to a neighbour. To a page further away it fades.
    func go(to index: Int) {
        wanted = nil
        guard pages.indices.contains(index), index != at else { return }
        page?.leave()
        if abs(index - at) == 1 { return glide(to: index) }
        halt()
        UIView.transition(with: self, duration: 0.22, options: Self.fade) {
            self.at = index
            if self.down { self.stack(0) } else { self.place() }
            self.tile()
        }
        desk?.turned(to: index)
        desk?.rested()
    }

    func glide(to index: Int) {
        guard down else { return scroll.setContentOffset(CGPoint(x: step * CGFloat(index), y: 0), animated: true) }
        guard places.indices.contains(index), places.indices.contains(at), pages.indices.contains(index), let page else { return }
        halt()
        let end = within(CGPoint(x: top.x, y: places[index].minY * near + lap)).y, here = at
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
        guard !arranging, !down, laid != .zero else { return }
        let index = min(max(Int((scroll.contentOffset.x / step).rounded()), 0), pages.count - 1)
        if index != at {
            page?.leave()
            at = index
            if page == nil { tile() }
            desk?.turned(to: index)
        }
        ghost.pull = scroll.contentOffset.x - step * CGFloat(pages.count - 1)
        early.pull = -scroll.contentOffset.x
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard let end = pulledEnd else { return }
        targetContentOffset.pointee = scroll.contentOffset
        DispatchQueue.main.async { self.desk?.addPage(end) }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { rest() } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { rest() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { rest() }

    private func rest() {
        tile()
        prepare()
        // A touch may have stopped the pages on the way to a new one before the open one.
        if let desk, desk.at != at { desk.turned(to: at) }
        desk?.rested()
    }

    // MARK: Below each other

    /// How high the whole sheet is.
    private var sheet: Double { places.last.map { Double($0.maxY) } ?? 0 }

    /// How far the sheet is from where it begins. Below zero, it lies in the middle of the height, and nothing was scrolled.
    private var far: Double { top.y < 0 ? 0 : top.y - lapped }

    /// Where the top of what is seen is on the open page, as a part of its width: at 0 the page is where it begins.
    private var part: Double { part(at: far) }
    private func part(at far: Double) -> Double { places.indices.contains(at) ? (far / near - places[at].minY) / places[at].width : 0 }

    /// How far away the sheet can go: until the highest page is seen as a whole.
    var least: Double {
        // A window can be lower than that for a moment.
        let whole = max((bounds.height - head - 24) / tallest, 0.05)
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
        top.y = min((places[at].minY + part * wide) * near + lap, sheet * near)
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
        page?.leave()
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
    }

    /// They stop moving by themselves, right where they are.
    private func halt() {
        guard down else { return }
        for view in views.values { view.stop(within: false) }
        if goal != nil, let lead { lead.canvas.setContentOffset(lead.canvas.contentOffset, animated: false) }
        (lead, goal) = (nil, nil)
    }

    /// A touch stops the pages, also when it is on another one than the one that takes them along.
    private func landed(on part: UIView?, pencil: Bool) {
        wanted = nil
        guard down else { return }
        let page = home(part), moves = goal != nil || views.values.contains { $0.canvas.isDecelerating }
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
        since = near
        others?.perform()
        others?.cancel()
        others = nil
        guard views.values.contains(where: { $0 !== view && $0.canvas.isDragging }) else { return }
        view.slides(false)
        view.slides(true)
    }

    /// Two fingers on two pages. Neither of them would know that they zoom.
    private func zoom(_ now: (at: CGPoint, long: Double)?) {
        guard let now else {
            let zoomed = grip != nil
            (span, grip) = (nil, nil)
            guard zoomed else { return }
            if !gripped, desk?.writing != true { for view in views.values { view.slides(true) } }
            return rest()
        }
        guard let start = span else {
            guard !rests, !gripped else { return }
            return span = now
        }
        guard let grip else {
            // The hand of someone who writes touches here and there. Only what moves is meant.
            guard !rests, abs(now.long - start.long) > 10 || hypot(now.at.x - start.at.x, now.at.y - start.at.y) > 10 else { return }
            for view in views.values { view.slides(false) }
            page?.deselect()
            span = now
            return self.grip = (CGPoint(x: (top.x + now.at.x) / near, y: (top.y - head + now.at.y) / near), near)
        }
        near = min(max(grip.near * now.long / max(start.long, 1), least), Self.most)
        top = CGPoint(x: grip.on.x * near - now.at.x, y: grip.on.y * near - now.at.y + head)
        spread()
        if !sight(0).contains(at) { choose(read) }
        tile()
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
        return pages.indices.contains(index) ? views[pages[index]] : page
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

    // MARK: A new page at either end

    /// Lets the hints for a new page go along, below the last one and above the first.
    private func hint() {
        guard let first = places.first, let last = places.last else { return }
        ghost.frame = CGRect(x: Self.gap / 2 - top.x, y: (last.maxY + Self.slit) * near - top.y + head, width: last.width * near, height: last.height * near)
        early.frame = CGRect(x: Self.gap / 2 - top.x, y: head - top.y - Self.slit - first.height * near, width: first.width * near, height: first.height * near)
        let pull = zooms ? 0 : top.y - within(top).y
        (ghost.pull, early.pull) = (pull, -pull)
    }

    /// Below the last page a tap adds one.
    func hints(at point: CGPoint) -> Bool { down && !ghost.isHidden && ghost.spot.contains(ghost.convert(point, from: self)) }

    /// The end past which the pages are pulled far enough for a new one.
    private var pulledEnd: Desk.Spot? {
        guard !ghost.isHidden else { return nil }
        return ghost.armed ? .last : early.armed ? .first : nil
    }

    /// The pages were let go. Far enough past an end, that adds one there.
    func pulled(_ view: PageView) -> Bool {
        guard down, view === lead, let end = pulledEnd else { return false }
        DispatchQueue.main.async {
            // Low pages, like slides: another one than the first may be the open one.
            if end == .first { self.choose(0) }
            self.desk?.addPage(end)
        }
        return true
    }

    /// A line that was written over a window goes onto the page below it.
    func write(_ touches: [Touched]) {
        guard let first = touches.first, let page = page(at: convert(first.at, from: nil)) else { return }
        take(page)
        page.write(touches)
    }
}

/// Waits past the last page, or before the first: a dashed sheet with a plus that fills when letting go adds a page.
private final class NewPageHint: UIView {
    private let sheet = CAShapeLayer()
    private let plus = UIImageView(image: UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)))
    private let label = UILabel()
    private static var blue: UIColor { ColorTheme.now.shades.onPaper }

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
    /// It waits before the first page. There it is only seen while it is pulled.
    private let early: Bool
    /// The pages are below each other, and so it isn't beside them.
    var below = false { didSet { setNeedsLayout() } }

    /// The plus and its words, below the last page.
    var spot: CGRect { CGRect(x: bounds.midX - 76, y: 0, width: 152, height: 72) }

    /// How far it is pulled into view.
    var pull = 0.0 {
        didSet {
            armed = pull > 66
            if early { alpha = min(max(pull / 40, 0), 1) }
        }
    }

    init(early: Bool = false) {
        self.early = early
        super.init(frame: .zero)
        if early { alpha = 0 }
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
        sheet.path = UIBezierPath(rect: bounds.inset(by: UIEdgeInsets(top: below ? 1 : top, left: 1, bottom: below && early ? 1 : 12, right: 1))).cgPath
        plus.bounds = CGRect(x: 0, y: 0, width: 44, height: 44)
        plus.center = below ? CGPoint(x: bounds.midX - 36, y: early ? bounds.maxY - 30 : 35) : CGPoint(x: early ? bounds.maxX - 36 : 36, y: bounds.midY)
        label.frame = below ? CGRect(x: bounds.midX - 6, y: plus.center.y - 8, width: 72, height: 16) : CGRect(x: plus.center.x - 34, y: bounds.midY + 30, width: 68, height: 16)
    }
}

/// The pages beside each other.
private final class Rail: UIScrollView, UIGestureRecognizerDelegate {
    /// Whether what touches it now may be the hand of someone who writes, or means something else.
    var waits: () -> Bool = { false }
    /// Where fingers write, the line that the first of two begins doesn't keep them from turning the page.
    var shares = false

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === panGestureRecognizer, waits() { return false }
        return super.gestureRecognizerShouldBegin(gesture)
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        shares && gesture === panGestureRecognizer
    }
}

/// Notices where something touches. It never takes a touch for itself.
private final class Spotter: UIGestureRecognizer {
    /// Right away with what was touched and whether by a Pencil, and once everyone else has seen the touch.
    var landed: (UIView?, Bool) -> Void = { _, _ in }
    var touched: (CGPoint, Bool) -> Void = { _, _ in }
    /// The Pencil has left the screen.
    var lifted: () -> Void = {}
    /// Nothing touches it any more.
    var emptied: () -> Void = {}
    /// Whether two things that were touched are on different pages.
    var apart: (UIView?, UIView?) -> Bool = { _, _ in false }
    /// The middle between two fingers that are apart, and how far they are from each other. Nil once one is lifted.
    var spans: ((at: CGPoint, long: Double)?) -> Void = { _ in }
    /// A finger has landed right after another, or beside two that did.
    var paired: () -> Void = {}
    /// The fingers on the screen, in their order, and what each of them landed on. A touch that a gesture has taken
    /// doesn't say that any more.
    private var fingers: [(touch: UITouch, on: UIView?, since: TimeInterval, from: CGPoint)] = []
    private var pencils: Set<UITouch> = []
    private var wide = false
    /// The first two landed together. They belong together until all have left the screen.
    private(set) var twins = false
    /// Where the first two were when they came together.
    private var starts: [CGPoint] = []
    /// How far the first had gone by then.
    private(set) var lead = CGVector.zero
    /// What the first of them touched.
    var first: UIView? { fingers.first?.on }
    var pencil: Bool { !pencils.isEmpty }
    var free: Bool { fingers.isEmpty && pencils.isEmpty }
    var many: Bool { fingers.count > 1 }

    private var places: [CGPoint] { fingers.prefix(2).map { $0.touch.location(in: view) } }

    /// How far the middle between the first two has gone since then, and how much further apart they are.
    var way: (x: Double, y: Double, apart: Double)? {
        let now = places
        guard now.count == 2, starts.count == 2 else { return nil }
        func long(_ two: [CGPoint]) -> Double { hypot(two[0].x - two[1].x, two[0].y - two[1].y) }
        return ((now[0].x + now[1].x - starts[0].x - starts[1].x) / 2, (now[0].y + now[1].y - starts[0].y - starts[1].y) / 2, long(now) - long(starts))
    }

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            let pencil = touch.type == .pencil
            landed(touch.view, pencil)
            if pencil { pencils.insert(touch) } else { fingers.append((touch, touch.view, touch.timestamp, touch.location(in: view))) }
            // The Pencil writes, whatever the hand does.
            if pencil, wide { end() }
        }
        if pencils.isEmpty, fingers.count > 1 {
            let soon = fingers[1].since - fingers[0].since < StripView.together
            if soon { twins = true }
            starts = places
            if fingers.count == 2 { lead = soon ? CGVector(dx: starts[0].x - fingers[0].from.x, dy: starts[0].y - fingers[0].from.y) : .zero }
            if twins { paired() }
        }
        if !wide, pencils.isEmpty, fingers.count == 2, apart(fingers[0].on, fingers[1].on) {
            wide = true
            say()
        }
        guard let touch = touches.first(where: { $0.type == .pencil }) ?? touches.first else { return }
        let point = touch.location(in: view), pencil = touch.type == .pencil
        DispatchQueue.main.async { self.touched(point, pencil) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { if wide { say() } }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

    private func say() {
        let one = places[0], other = places[1]
        spans((at: CGPoint(x: (one.x + other.x) / 2, y: (one.y + other.y) / 2), long: Double(hypot(one.x - other.x, one.y - other.y))))
    }

    private func lift(_ touches: Set<UITouch>) {
        if wide, fingers.prefix(2).contains(where: { touches.contains($0.touch) }) { end() }
        fingers.removeAll { touches.contains($0.touch) }
        starts = places
        if fingers.isEmpty { (twins, lead) = (false, .zero) }
        if !pencils.isDisjoint(with: touches) { lifted() }
        pencils.subtract(touches)
        guard free else { return }
        state = .failed
        emptied()
    }

    private func end() {
        wide = false
        spans(nil)
    }

    override func reset() {
        super.reset()
        if wide { end() }
        let some = !free
        (fingers, pencils, twins, starts, lead) = ([], [], false, [], .zero)
        if some { emptied() }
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

extension StripView {
    var hands: [PageView] { views.values.filter(\.clasps) }
    var locks: [String] {
        var all: [String] = []
        if desk?.writing == true { all.append("the buttons stay away") }
        if gripped, hands.isEmpty { all.append("something seems to be in the hand") }
        if !gripped, !hands.isEmpty { all.append("what is in the hand doesn't hold the pages") }
        if hands.count > 1 { all.append("two pages have something in the hand") }
        if let one = hands.first, one !== page { all.append("the page with something in the hand isn't the open one") }
        if !gripped, !down, !board {
            if !scroll.isScrollEnabled { all.append("the pages can't be turned") }
            if !scroll.panGestureRecognizer.isEnabled { all.append("no swipe turns the pages") }
        }
        return all + Set(views.values.flatMap { $0.leftovers(gripped) }).sorted()
    }
}
