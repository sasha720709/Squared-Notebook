import PDFKit
import SwiftUI
import UIKit

/// A PDF on the whole screen, to read. Without the tools that Apple's own viewer brings along.
struct DocumentView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Sheets(file: url)
                .ignoresSafeArea()
                .navigationTitle(url.deletingPathExtension().lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) { ShareLink(item: url) }
                }
        }
    }
}

/// The pages of a PDF, one below the other.
struct Sheets: View {
    let file: URL
    @State private var found: Found?

    private enum Found {
        case pages([Papers.Leaf], URL), locked(PDFDocument), nothing
    }

    var body: some View {
        ZStack {
            Color.desk
            switch found {
            case .pages(let pages, let file): Pages(pages: pages, file: file)
            case .locked(let document): Locked(document: document)
            case .nothing: ContentUnavailableView("“\(file.lastPathComponent)” can't be opened. It may have a password.", systemImage: "doc")
            case nil: EmptyView()
            }
        }
        .task(id: file) {
            let (pages, locked) = await Studio.ask { [file] in (Papers.leaves(file) ?? [], CGPDFDocument(file as CFURL)?.isUnlocked == false) }
            guard !Task.isCancelled else { return }
            if !pages.isEmpty { found = .pages(pages, file) } else if locked, let document = PDFDocument(url: file) { found = .locked(document) } else { found = .nothing }
        }
    }

    private struct Pages: UIViewRepresentable {
        let pages: [Papers.Leaf]
        let file: URL
        func makeUIView(context: Context) -> ReaderView { ReaderView() }
        func updateUIView(_ view: ReaderView, context: Context) { view.show(pages, file) }
    }

    /// Apple's own view asks for the password.
    private struct Locked: UIViewRepresentable {
        let document: PDFDocument
        func makeUIView(context: Context) -> PDFView {
            let view = PDFView()
            view.displayMode = .singlePageContinuous
            view.backgroundColor = UIColor(Color.desk)
            view.autoScales = true
            view.document = document
            return view
        }
        func updateUIView(_ view: PDFView, context: Context) {}
    }
}

/// Shows the pages of a PDF, drawn like those in a notebook. Apple's own view for that closes the app on iPadOS 26 while one
/// scrolls through tables or a large file, and never gives back the memory for a document that it has shown.
///
/// The pages lie on a sheet that is always equally wide. That it fits into the window is only a matter of the zoom: nothing has
/// to be laid out or drawn anew when the window gets another size.
final class ReaderView: UIScrollView, UIScrollViewDelegate, UIEditMenuInteractionDelegate {
    private static let wide = 1000.0, gap = 12.0
    private let sheet = UIView()
    private var pages: [Papers.Leaf] = [], words: Words?
    private var places: [CGRect] = []
    /// Those near the screen.
    private var near: [Int: Side] = [:]
    /// The zoom at which the sheet is as wide as the window, and the room that this was for.
    private var fit = 1.0, room = CGSize.zero
    /// Until somebody has moved it, it stays at its beginning, whatever comes in above it meanwhile.
    private var moved = false
    private lazy var menu = UIEditMenuInteraction(delegate: self)
    /// Where words are selected.
    private weak var marked: Side?
    private let pull = UIPanGestureRecognizer(), knob = Knob()
    /// Counts what fingers did. Words that were read while something else happened aren't selected any more.
    private var touches = 0

    /// A finger that lands on the knob of selected words pulls it, and doesn't move the pages.
    private final class Knob: NSObject, UIGestureRecognizerDelegate {
        var grabs: (UITouch) -> Bool = { _ in false }
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { grabs(touch) }
    }

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(Color.desk)
        delegate = self
        alwaysBounceVertical = true
        // Not only where there is something to scroll: then the room would depend on the zoom, and the zoom on the room, without end.
        contentInsetAdjustmentBehavior = .always
        addSubview(sheet)
        addInteraction(menu)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped)), twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
        twice.numberOfTapsRequired = 2
        tap.require(toFail: twice)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
        hold.minimumPressDuration = 0.35
        pull.addTarget(self, action: #selector(pulled))
        pull.maximumNumberOfTouches = 1
        pull.delegate = knob
        knob.grabs = { [weak self] touch in self?.marked.map { $0.chosen.grabs(touch.location(in: $0)) } ?? false }
        for gesture in [tap, twice, hold, pull] { addGestureRecognizer(gesture) }
        for other in [panGestureRecognizer, hold, tap, twice] { other.require(toFail: pull) }
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// Another version of the same document stays at the page that was being read.
    func show(_ new: [Papers.Leaf], _ file: URL) {
        guard new.first !== pages.first else { return }
        let at = moved ? reading : nil
        drop()
        near.values.forEach { $0.removeFromSuperview() }
        (near, pages, words) = ([:], new, Words(file))
        // The widest one is as wide as the sheet.
        func good(_ size: CGSize) -> Bool { size.width > 0 && size.height > 0 && size.width.isFinite && size.height.isFinite }
        let widest = new.map(\.shown).filter(good).map(\.width).max() ?? 1
        var y = 0.0
        places = new.map { page in
            let shown = good(page.shown) ? page.shown : Paper.size, wide = min(max(Self.wide * shown.width / widest, 40), Self.wide)
            let high = wide * min(max(shown.height / shown.width, 0.01), 200)
            defer { y += high + Self.gap }
            return CGRect(x: (Self.wide - wide) / 2, y: y, width: wide, height: high)
        }
        (minimumZoomScale, maximumZoomScale) = (0.01, 100)
        zoomScale = 1
        sheet.frame = CGRect(x: 0, y: 0, width: Self.wide, height: max(y - Self.gap, 1))
        contentSize = sheet.bounds.size
        room = .zero
        setNeedsLayout()
        layoutIfNeeded()
        if let at { go(to: min(at.page, new.count - 1), at.part) }
    }

    // MARK: Where the pages are

    override func layoutSubviews() {
        super.layoutSubviews()
        fitWindow()
        let inside = bounds.inset(by: adjustedContentInset).size
        sheet.center = CGPoint(x: max(sheet.frame.width, inside.width) / 2, y: max(sheet.frame.height, inside.height) / 2)
        fill()
    }

    private func fitWindow() {
        let new = bounds.inset(by: adjustedContentInset).size
        guard !places.isEmpty, new.width > 1, new.height > 1, abs(new.width - room.width) > 0.5 || abs(new.height - room.height) > 0.5 else { return }
        let first = room == .zero, at = reading, nearer = first ? 1 : zoomScale / fit
        (fit, room) = (new.width / Self.wide, new)
        // As far away as it takes to see a whole page.
        let tallest = places.map(\.height).max() ?? 1
        minimumZoomScale = max(min(fit, new.height / (tallest + 2 * Self.gap)), fit / 6)
        maximumZoomScale = fit * 8
        zoomScale = min(max(fit * nearer, minimumZoomScale), maximumZoomScale)
        if moved, !first { go(to: at.page, at.part) } else { contentOffset = CGPoint(x: -adjustedContentInset.left, y: -adjustedContentInset.top) }
    }

    /// The page at the top of the window, and how much of it is above.
    private var reading: (page: Int, part: Double) {
        let y = sheet.convert(CGPoint(x: 0, y: bounds.minY + adjustedContentInset.top), from: self).y, page = first(below: y)
        return (page, places.indices.contains(page) ? (y - places[page].minY) / places[page].height : 0)
    }

    private func go(to page: Int, _ part: Double = 0, animated: Bool = false) {
        guard places.indices.contains(page) else { return }
        moved = true
        let top = -adjustedContentInset.top, last = max(contentSize.height - bounds.height + adjustedContentInset.bottom, top)
        let y = min(max((places[page].minY + places[page].height * part) * zoomScale + top, top), last)
        // Going far, all pages on the way would be drawn.
        setContentOffset(CGPoint(x: contentOffset.x, y: y), animated: animated && abs(y - contentOffset.y) < bounds.height * 3)
    }

    /// The first page that ends below this line.
    private func first(below y: Double) -> Int {
        var low = 0, high = max(places.count - 1, 0)
        while low < high {
            let middle = (low + high) / 2
            if places[middle].maxY < y { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private func page(at point: CGPoint) -> Side? { near.values.first { $0.frame.contains(point) } }

    private func fill() {
        guard !places.isEmpty, let words else { return }
        let seen = sheet.convert(bounds, from: self), wanted = seen.insetBy(dx: 0, dy: -seen.height * 0.6), kept = seen.insetBy(dx: 0, dy: -seen.height * 1.5)
        for (index, page) in near where places[index].maxY < kept.minY || places[index].minY > kept.maxY {
            if page === marked { drop() }
            page.removeFromSuperview()
            near[index] = nil
        }
        var index = first(below: wanted.minY)
        while index < places.count, places[index].minY < wanted.maxY {
            if near[index] == nil {
                let new = Side(pages[index], index, pages.count, places[index], words)
                new.chosen.zoom = zoomScale
                near[index] = new
                sheet.addSubview(new)
            }
            index += 1
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { sheet }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { for page in near.values { page.chosen.zoom = zoomScale } }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { begin() }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { begin() }

    private func begin() {
        moved = true
        touches += 1
        menu.dismissMenu()
    }

    // MARK: Touches

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        touches += 1
        if let marked {
            let point = tap.location(in: marked)
            return marked.chosen.holds(point) ? offer() : drop()
        }
        guard let page = page(at: tap.location(in: sheet)) else { return }
        let point = tap.location(in: page), reach = 8 / zoomScale
        Task {
            guard let goal = await page.link(at: point, within: reach) else { return }
            switch goal {
            case .web(let url): _ = await UIApplication.shared.open(url)
            case .page(let index, let part): go(to: index, part, animated: true)
            }
        }
    }

    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {
        drop()
        begin()
        guard zoomScale < fit * 1.1 else { return setZoomScale(fit, animated: true) }
        let point = tap.location(in: sheet), size = CGSize(width: bounds.width / (fit * 2.2), height: bounds.height / (fit * 2.2))
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }

    /// A finger is held: words are selected.
    @objc private func held(_ hold: UILongPressGestureRecognizer) {
        switch hold.state {
        case .began:
            drop()
            menu.dismissMenu()
            guard let page = page(at: hold.location(in: sheet)) else { return }
            let point = hold.location(in: page), mine = touches, began = Date()
            Task {
                // On a page with very many words that takes a moment. The finger may be gone by then.
                await page.readsWords()
                let still = hold.state == .began || hold.state == .changed
                guard mine == touches, page.superview != nil, still || -began.timeIntervalSinceNow < 1.5, page.selects(at: still ? hold.location(in: page) : point) else { return }
                marked = page
                if !still { offer() }
            }
        case .changed: if let marked { marked.chosen.go(to: hold.location(in: marked)) }
        default: offer()
        }
    }

    @objc private func pulled() {
        guard let marked else { return }
        let point = pull.location(in: marked), way = pull.translation(in: marked)
        switch pull.state {
        case .began:
            menu.dismissMenu()
            marked.chosen.grab(CGPoint(x: point.x - way.x, y: point.y - way.y))
            marked.chosen.pull(to: point)
        case .changed: marked.chosen.pull(to: point)
        default: offer()
        }
    }

    private func drop() {
        touches += 1
        marked?.chosen.drop()
        marked = nil
    }

    private func offer() {
        guard let marked, case let box = marked.chosen.box, !box.isNull else { return }
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: marked.convert(CGPoint(x: box.midX, y: box.midY), to: self)))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard marked != nil else { return nil }
        return UIMenu(children: [UIAction(title: String(localized: "Copy")) { [weak self] _ in
            guard let self, let marked = self.marked else { return }
            UIPasteboard.general.string = marked.chosen.text
            self.drop()
        }])
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        guard let marked, case let box = marked.chosen.box, !box.isNull else { return CGRect(origin: configuration.sourcePoint, size: .zero) }
        let seen = marked.convert(box, to: self).intersection(bounds.inset(by: adjustedContentInset))
        return seen.isNull ? CGRect(origin: configuration.sourcePoint, size: .zero) : seen
    }

    // MARK: One page

    private enum Goal { case web(URL), page(Int, Double) }

    /// The same file once more, for its words and links. It is only used beside the main thread, for one thing after the other.
    private final class Words: @unchecked Sendable {
        let file: URL
        private lazy var document = PDFDocument(url: file)
        init(_ file: URL) { self.file = file }

        func text(_ index: Int) -> String? { document?.page(index)?.string }

        func links(_ index: Int, _ leaf: Papers.Leaf, _ size: CGSize) -> [(box: CGRect, goal: Goal)] {
            guard let document, let page = document.page(index) else { return [] }
            let turn = Papers.turn(leaf, filling: size)
            return page.annotations.compactMap { one -> (box: CGRect, goal: Goal)? in
                guard one.type == "Link" else { return nil }
                let box = one.bounds.applying(turn)
                if let url = one.url ?? (one.action as? PDFActionURL)?.url {
                    return ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") ? (box, .web(url)) : nil
                }
                guard let goal = one.destination ?? (one.action as? PDFActionGoTo)?.destination, let there = goal.page else { return nil }
                let index = document.index(for: there), paper = there.bounds(for: .cropBox), y = goal.point.y
                guard index >= 0, index < document.pageCount else { return nil }
                // It may not say how far down.
                return (box, .page(index, there.rotation == 0 && y > paper.minY && y < paper.maxY ? (paper.maxY - y) / paper.height : 0))
            }
        }
    }

    private final class Side: UIView {
        let chosen = Chosen()
        private let page: Papers.Leaf, index: Int, words: Words, tiles = PrintView()
        private var links: [(box: CGRect, goal: Goal)]?

        init(_ page: Papers.Leaf, _ index: Int, _ count: Int, _ place: CGRect, _ words: Words) {
            (self.page, self.index, self.words) = (page, index, words)
            super.init(frame: place)
            backgroundColor = .white
            layer.shadowOpacity = 0.14
            layer.shadowRadius = 5
            layer.shadowOffset = CGSize(width: 0, height: 1)
            layer.shadowPath = CGPath(rect: bounds, transform: nil)
            tiles.show(page, bounds.size)
            addSubview(tiles)
            layer.addSublayer(chosen.layer)
            isAccessibilityElement = true
            accessibilityTraits = .staticText
            accessibilityLabel = String(localized: "Page \(index + 1) of \(count)")
            guard UIAccessibility.isVoiceOverRunning else { return }
            Task { [weak self] in
                let text = await Studio.ask { words.text(index) }
                self?.accessibilityValue = text
            }
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        /// Where a link there leads to.
        func link(at point: CGPoint, within reach: Double) async -> Goal? {
            if links == nil {
                let (words, index, page, size) = (words, index, page, bounds.size)
                links = await Studio.ask { words.links(index, page, size) }
            }
            return links?.first { $0.box.insetBy(dx: -reach, dy: -reach).contains(point) }?.goal
        }

        func readsWords() async {
            guard !chosen.looked else { return }
            let (file, index, size) = (words.file, index, bounds.size), found = await Studio.ask { Wording(file, index, filling: size) }
            if !chosen.looked { chosen.know(found) }
        }

        func selects(at point: CGPoint) -> Bool { chosen.begin(at: point, words.file, index, filling: bounds.size) }
    }
}
