import UniformTypeIdentifiers
import PencilKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The pages side by side. A finger slides them one at a time; pulling past the
/// last one adds a page. Only the open page and its neighbours are alive.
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
    /// How long it takes to make room for the answers.
    static let glide = 0.42
    /// Holds the pages, so that they can glide aside as one.
    private let mover = UIView()
    private let scroll = UIScrollView()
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
        let spotter = Spotter()
        spotter.touched = { [weak self] point, pencil in
            guard let self else { return }
            self.desk?.closeMenu()
            self.page?.touched(self.convert(point, to: nil))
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
        for name in [Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoChanged), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// From the first touch of a Pencil on, fingers no longer write: as soon as this first line is done.
    private func pencilOnly() {
        guard resting else { return useTool() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.pencilOnly() }
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        // It may be the end of the touch that has selected something.
        guard !selecting, Date.now.timeIntervalSince(selected) > 0.2 else { return }
        if let page, page.tapsWords(at: page.spot(from: self, tap.location(in: self))) { return }
        if desk?.still == true { desk?.toggleStill() } else { desk?.closePanel() }
    }

    /// When the Pencil last touched the page: right after it, fingers are a resting hand.
    private var wrote = Date.distantPast
    private var resting: Bool { desk?.writing == true || Date.now.timeIntervalSince(wrote) < 0.7 }
    static var gestures: Bool { UserDefaults.standard.object(forKey: "gestures") as? Bool ?? true }
    /// Once there is a Pencil, only it writes, and a hand can rest on the page. Turned off, fingers write too.
    static var palm: Bool { UserDefaults.standard.object(forKey: "palm") as? Bool ?? true }
    /// Pulling past the last page adds one.
    static var pulls: Bool { UserDefaults.standard.object(forKey: "pull.adds") as? Bool ?? true }

    /// Two fingers take back, three bring again.
    @objc private func tappedWithMore(_ tap: UITapGestureRecognizer) {
        guard Self.gestures, !resting, let desk, !desk.reading, !desk.still else { return }
        if tap.numberOfTouchesRequired == 2 { desk.undo() } else { desk.redo() }
    }

    /// Twice with one finger makes the page as wide as the screen again.
    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {
        guard Self.gestures, !fingers, !resting, let desk, let page, !desk.still, !page.holds(from: self, tap.location(in: self)) else { return }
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
        guard let desk, let page else { return }
        let point = press.location(in: self), spot = page.spot(from: self, point)
        switch press.state {
        case .began:
            guard !fingers, !resting, !page.holds(from: self, point) else { return }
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
        guard let page else { return }
        desk?.take(session.items.map(\.itemProvider), at: page.spot(from: self, session.location(in: self)), else: "This picture couldn't be read.")
    }

    /// What a pen that writes means by a tap, the page finds out: it could be a dot.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.type != .pencil || desk?.still == true || desk.map { $0.tool.writes || $0.tool == .laser } != true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    @objc private func undoChanged() { DispatchQueue.main.async { self.desk?.undoChanged() } }

    var page: PageView? { pages.indices.contains(at) ? views[pages[at]] : nil }
    private var step: CGFloat { room.width + Self.gap }

    func open(_ book: UUID, pages: [UUID], at: Int) {
        self.book = book
        self.pages = pages
        self.at = at
        for view in views.values { retire(view) }
        views = [:]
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
        if let page { hand(page) }
        // The neighbours wait until what opens or closes with this has come to rest.
        others?.cancel()
        let work = DispatchWorkItem { [weak self] in if let self { self.views.values.forEach(self.hand) } }
        others = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Puts the tool into the hand of a page.
    private func hand(_ view: PageView) {
        guard let desk else { return }
        view.use(desk.reading || desk.still ? nil : desk.tool, color: Ink.color(desk.ink(of: desk.tool)), eraser: desk.eraser, ruled: desk.ruled && !desk.still && view === page)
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
    func holding(_ on: Bool) { scroll.isScrollEnabled = !on && !board }

    /// Nothing slides under a resting hand while the pen is down.
    func hold(_ on: Bool) {
        desk?.touching(on)
        release?.cancel()
        if on {
            scroll.panGestureRecognizer.isEnabled = false
        } else {
            let work = DispatchWorkItem { [weak self] in if self?.board == false { self?.scroll.panGestureRecognizer.isEnabled = true } }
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
        for view in views.values { view.head = head }
    }

    private func frame(_ index: Int) -> CGRect {
        CGRect(x: step * CGFloat(index) + Self.gap / 2, y: 0, width: room.width, height: bounds.height)
    }

    /// Puts everything where it belongs, with the open page in view.
    private func place(staying: Bool = false) {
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
        scroll.addSubview(view)
        view.layoutIfNeeded()
        let print = desk?.print(id)
        view.load(id, Disk.queue.sync { Disk.drawing(book, id) }, print, Papers.page(book, print), desk?.sheet(id) ?? .squares, desk?.gray(id) == true, desk?.pictures(id) ?? [], desk?.things(id) ?? [], board: board)
        views[id] = view
        useTool()
        zoomed(view)
    }

    private func retire(_ view: PageView) {
        view.finish()
        desk?.save()
        view.removeFromSuperview()
        if spare.count < 2 { spare.append(view) }
    }

    // MARK: Adding and removing

    func insert(_ id: UUID, at index: Int) {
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
        self.pages = pages
        self.at = at
        guard laid != .zero else { return }
        place()
        tile()
    }

    /// Slides to a neighbour. To a page further away it fades.
    func go(to index: Int) {
        guard pages.indices.contains(index), index != at else { return }
        page?.deselect()
        if abs(index - at) == 1 { return glide(to: index) }
        UIView.transition(with: self, duration: 0.22, options: .transitionCrossDissolve) {
            self.at = index
            self.place()
            self.tile()
        }
        desk?.turned(to: index)
        desk?.rested()
    }

    func glide(to index: Int) {
        scroll.setContentOffset(CGPoint(x: step * CGFloat(index), y: 0), animated: true)
    }

    // MARK: Sliding

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        alone = false
        tile()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !arranging, laid != .zero else { return }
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
        label.text = "New page"
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        addSubview(plus)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func layoutSubviews() {
        super.layoutSubviews()
        sheet.path = UIBezierPath(rect: bounds.inset(by: UIEdgeInsets(top: top, left: 1, bottom: 12, right: 1))).cgPath
        plus.bounds = CGRect(x: 0, y: 0, width: 44, height: 44)
        plus.center = CGPoint(x: 36, y: bounds.midY)
        label.frame = CGRect(x: 2, y: bounds.midY + 30, width: 68, height: 16)
    }
}

/// Notices where something touches, and does nothing else.
private final class Spotter: UIGestureRecognizer {
    var touched: (CGPoint, Bool) -> Void = { _, _ in }

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .failed
        guard let touch = touches.first else { return }
        let point = touch.location(in: view), pencil = touch.type == .pencil
        DispatchQueue.main.async { self.touched(point, pencil) }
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
