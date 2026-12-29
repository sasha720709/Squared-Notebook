import UIKit

/// Where pages are only read: one below the other, as wide as the screen or nearly.
/// Two fingers bring them nearer. Only the pages in sight and their neighbours are alive.
final class Scroll: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    weak var desk: Desk?
    private static let gap = 10.0
    private static let widest = 1100.0
    private let scroll = UIScrollView()
    private let sheet = UIView()
    private var book: Notebook?
    private var at = 0
    /// Where each page lies on the sheet, before it is brought nearer.
    private var places: [CGRect] = []
    private var leaves: [Int: Leaf] = [:]
    private var laid = CGSize.zero
    private var arranging = false

    /// How much of the top lies under the header. While only the page is there, there is no header.
    private var head: CGFloat { desk?.still == true ? 0 : safeAreaInsets.top }

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.alwaysBounceVertical = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 5
        if #available(iOS 26, *) { scroll.topEdgeEffect.isHidden = true }
        scroll.accessibilityIdentifier = "pages"
        scroll.addSubview(sheet)
        addSubview(scroll)
        let near = UITapGestureRecognizer(target: self, action: #selector(twice)), tap = UITapGestureRecognizer(target: self, action: #selector(once))
        near.numberOfTapsRequired = 2
        tap.require(toFail: near)
        scroll.addGestureRecognizer(near)
        scroll.addGestureRecognizer(tap)
        // Here the Pencil has nothing to write: it can be the laser pointer.
        let pen = PenGesture()
        pen.accepts = { [weak self] _ in self?.desk?.points == true }
        pen.begins = { [weak self] touch in if let desk = self?.desk { desk.laser.begin(touch, desk.ink(of: .laser)) } }
        pen.goes = { [weak self] touches, _ in self?.desk?.laser.go(touches) }
        pen.ends = { [weak self] _ in self?.desk?.laser.end() }
        scroll.addGestureRecognizer(pen)
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered))
        hover.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        addGestureRecognizer(hover)
    }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        guard let desk, desk.points else { return }
        desk.laser.hover(at: [.began, .changed].contains(hover.state) ? hover.location(in: nil) : nil, desk.ink(of: .laser))
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    func open(_ book: Notebook, at: Int) {
        close()
        (self.book, self.at) = (book, at)
        setNeedsLayout()
    }

    func close() {
        for leaf in leaves.values { leaf.removeFromSuperview() }
        (book, leaves, laid) = (nil, [:], .zero)
    }

    // MARK: Laying out

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != laid, let book else { return }
        laid = bounds.size
        arranging = true
        scroll.frame = bounds
        scroll.zoomScale = 1
        let wide = min(bounds.width, Self.widest)
        var y = 0.0
        places = book.pages.map { page in
            let size = book.area(page).size, place = CGRect(x: (bounds.width - wide) / 2, y: y, width: wide, height: (wide * size.height / size.width).rounded())
            y = place.maxY + Self.gap
            return place
        }
        sheet.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(y - Self.gap, 1))
        scroll.contentSize = sheet.frame.size
        inset()
        if places.indices.contains(at) { scroll.contentOffset.y = within(places[at].minY - scroll.contentInset.top) }
        arranging = false
        tile()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        headChanged()
    }

    /// The header has gone, to read on the whole screen, or is back. What is read stays where it is.
    func headChanged() {
        guard laid != .zero else { return }
        let old = scroll.contentInset.top, top = scroll.contentOffset.y <= -old + 1
        inset()
        if top { scroll.contentOffset.y = -scroll.contentInset.top }
    }

    private func inset() {
        let foot = max(safeAreaInsets.bottom, 12), room = bounds.height - head - foot - scroll.contentSize.height
        // What is shorter than the screen lies in its middle.
        scroll.contentInset = UIEdgeInsets(top: head + max(room / 2, 0), left: 0, bottom: foot + (room > 0 ? room / 2 : 60), right: 0)
        scroll.verticalScrollIndicatorInsets = UIEdgeInsets(top: head, left: 0, bottom: foot, right: 0)
    }

    private func within(_ y: CGFloat) -> CGFloat {
        let inset = scroll.contentInset
        return min(max(y, -inset.top), max(-inset.top, scroll.contentSize.height + inset.bottom - bounds.height))
    }

    /// Brings the pages in sight to life, and what is right above and below them.
    private func tile() {
        guard let book, laid != .zero else { return }
        let zoom = scroll.zoomScale, seen = CGRect(x: 0, y: scroll.contentOffset.y / zoom, width: bounds.width, height: bounds.height / zoom)
        let near = seen.insetBy(dx: 0, dy: -0.6 * bounds.height), wanted = Set(places.indices.filter { places[$0].intersects(near) })
        for (index, leaf) in leaves where !wanted.contains(index) {
            leaf.removeFromSuperview()
            leaves[index] = nil
        }
        for index in wanted {
            let leaf = leaves[index] ?? Leaf(book, book.pages[index], places[index])
            if leaves[index] == nil {
                leaves[index] = leaf
                sheet.addSubview(leaf)
            }
            // As sharp as it is near, but only what is looked at.
            leaf.show(places[index].intersects(seen) ? zoom : 1, traitCollection.displayScale)
        }
    }

    // MARK: Moving

    func go(to index: Int, animated: Bool = true) {
        guard places.indices.contains(index) else { return }
        if scroll.zoomScale != 1 { scroll.zoomScale = 1 }
        scroll.setContentOffset(CGPoint(x: 0, y: within(places[index].minY - scroll.contentInset.top)), animated: animated && abs(index - at) < 3)
        if index != at { turned(index) }
        tile()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { sheet }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !arranging, laid != .zero, !places.isEmpty else { return }
        // The page a little above the middle is the one that is read. At the end it is the last one.
        let zoom = scroll.zoomScale, line = (scroll.contentOffset.y + head + (bounds.height - head) * 0.4) / zoom
        let end = scroll.contentOffset.y + bounds.height >= scroll.contentSize.height + scroll.contentInset.bottom - 2 && scroll.isTracking || scroll.isDecelerating && scroll.contentOffset.y >= within(.infinity) - 1
        let index = end && places.count > 1 ? places.count - 1 : places.lastIndex { $0.minY <= line } ?? 0
        if index != at, scroll.isTracking || scroll.isDecelerating || scroll.isDragging { turned(index) }
        if !scroll.isZooming { tile() }
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { tile() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { desk?.rested() } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { desk?.rested() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        tile()
        desk?.rested()
    }

    private func turned(_ index: Int) {
        at = index
        desk?.turned(to: index)
    }

    @objc private func once() { if desk?.still == true { desk?.toggleStill() } else { desk?.closePanel() } }

    /// Two taps bring it nearer, right there, or back.
    @objc private func twice(_ tap: UITapGestureRecognizer) {
        guard scroll.zoomScale < 1.05 else { return scroll.setZoomScale(1, animated: true) }
        let spot = tap.location(in: sheet), size = CGSize(width: bounds.width / 2.2, height: bounds.height / 2.2)
        scroll.zoom(to: CGRect(x: spot.x - size.width / 2, y: spot.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }
}

/// One page: paper with squares, and a picture of what is on it.
private final class Leaf: UIView {
    private let book: Notebook, page: UUID, size: CGSize
    private let squares = CAShapeLayer(), picture = UIImageView()
    /// How many dots of the picture there are for a point of the paper.
    private var sharp = 0.0
    private var drawing: Task<Void, Never>?

    init(_ book: Notebook, _ page: UUID, _ place: CGRect) {
        (self.book, self.page, size) = (book, page, book.area(page).size)
        super.init(frame: place)
        backgroundColor = .white
        overrideUserInterfaceStyle = .light
        clipsToBounds = true
        isUserInteractionEnabled = false
        if book.print(page) == nil, !book.isBoard {
            let (thin, strong) = book.sheet(page).paths(size), filled = CAShapeLayer()
            (squares.path, filled.path) = (thin, strong)
            let gray = book.gray(page)
            squares.strokeColor = Sheet.thin(gray).cgColor
            squares.lineWidth = 0.5 * size.width / place.width
            filled.fillColor = Sheet.strong(gray).cgColor
            for one in [squares, filled] {
                one.anchorPoint = .zero
                one.setAffineTransform(CGAffineTransform(scaleX: place.width / size.width, y: place.width / size.width))
            }
            layer.addSublayer(filled)
            layer.addSublayer(squares)
        }
        picture.frame = bounds
        addSubview(picture)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }
    deinit { drawing?.cancel() }

    func show(_ zoom: CGFloat, _ screen: CGFloat) {
        let want = min(frame.width * zoom * screen / size.width, 3.6)
        // A sharper one is kept while the page is in sight; far away it would only take up room.
        guard abs(want - sharp) > 0.15 else { return }
        sharp = want
        drawing?.cancel()
        drawing = Task { [weak self, book, page] in
            let new = await Studio.picture(book, page, scale: want)
            if let self, let new, !Task.isCancelled { picture.image = new }
        }
    }
}
