import UIKit
import os

/// A page of a PDF, sharp however near it is. It is drawn in pieces, beside the main thread, and only where it is seen.
///
/// Not with Apple's `CATiledLayer`: since iPadOS 26 the thread that draws its pieces can come to lay out what SwiftUI has just
/// changed in the same window, and that closes the app or makes it stand still.
class PrintView: UIView {
    /// How many pixels a piece has on each side.
    private static let side = 1024.0
    private static let drawing = DispatchQueue(label: "print", qos: .userInitiated)
    private static var all: [Open] = []
    private struct Open { weak var view: PrintView? }

    /// The page cut into pieces, for one nearness. The thread that draws asks it what is still wanted.
    private final class Net: Sendable {
        /// Pixels for a point of the page.
        let scale: Double
        let wide: Double, high: Double, columns: Int
        private let wanted = OSAllocatedUnfairLock(initialState: Set<Int>())

        init(_ size: CGSize, _ scale: Double) {
            self.scale = scale
            (wide, high) = (max((size.width * scale).rounded(), 1), max((size.height * scale).rounded(), 1))
            columns = Int((wide / PrintView.side).rounded(.up))
        }

        func want(_ spots: [Int]) { wanted.withLock { $0 = Set(spots) } }
        func wants(_ spot: Int) -> Bool { wanted.withLock { $0.contains(spot) } }

        /// Where a piece lies, in pixels and on the page.
        func pixels(_ spot: Int) -> CGRect {
            let x = Double(spot % columns) * PrintView.side, y = Double(spot / columns) * PrintView.side
            return CGRect(x: x, y: y, width: min(PrintView.side, wide - x), height: min(PrintView.side, high - y))
        }
        func place(_ spot: Int) -> CGRect { pixels(spot).applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)) }

        /// The pieces that a part of the page needs.
        func spots(_ part: CGRect) -> [Int] {
            func range(_ from: Double, _ to: Double, _ end: Double) -> Range<Int> {
                let last = Int((end / PrintView.side).rounded(.up)), first = min(max(Int(from * scale / PrintView.side), 0), last)
                return first..<min(max(Int((to * scale / PrintView.side).rounded(.up)), first), last)
            }
            let across = range(part.minX, part.maxX, wide)
            return range(part.minY, part.maxY, high).flatMap { row in across.map { row * columns + $0 } }
        }
    }

    private var page: Papers.Leaf?, size = CGSize.zero
    private var net: Net?, pieces: [Int: CALayer] = [:]
    /// Those of another nearness stay until the new ones are there.
    private var old: [CALayer] = []
    /// The pieces to be drawn, the first one first, those at which somebody is at work, and those that can't be drawn.
    private var wishes: [Int] = [], busy: Set<Int> = [], spoiled: Set<Int> = []
    /// What of the page is in the window, and how near it is: pixels for a point.
    private var seen = CGRect.null, near = 0.0
    /// When it last came nearer or went further away, and since when nothing of it is seen.
    private var changed = 0.0, gone: Double?
    private var later: DispatchWorkItem?

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        _ = Self.watch
        Self.all.removeAll { $0.view == nil }
        Self.all.append(Open(view: self))
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    func show(_ page: Papers.Leaf?, _ size: CGSize) {
        clear()
        (self.page, self.size) = (page, size)
        (seen, near, gone) = (.null, 0, nil)
        frame = CGRect(origin: .zero, size: size)
    }

    /// Memory is short: only what is seen stays.
    static func slim() {
        for one in all { if let view = one.view { view.keep(view.seen) } }
    }

    private func clear() {
        net?.want([])
        (net, wishes, busy, spoiled) = (nil, [], [], [])
        keep(.null)
    }

    /// Lets go of every piece beyond a part of the page.
    private func keep(_ part: CGRect) {
        let pieces = pieces.filter { !part.intersects($0.value.frame) }, old = old.filter { !part.intersects($0.frame) }
        guard !pieces.isEmpty || !old.isEmpty else { return }
        still {
            for (spot, piece) in pieces {
                piece.removeFromSuperlayer()
                self.pieces[spot] = nil
            }
            for piece in old { piece.removeFromSuperlayer() }
        }
        self.old.removeAll { one in old.contains { $0 === one } }
    }

    private func still(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    // MARK: What is seen

    /// Before the app goes to rest, after everything was laid out, each page looks whether it was moved or zoomed. So nobody who
    /// moves one has to think of it.
    private static let watch: Void = {
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 3_000_000) { _, _ in
            MainActor.assumeIsolated { for one in all { one.view?.look() } }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }()

    private func look(again: Bool = false) {
        guard page != nil, size.width > 0, size.height > 0 else { return }
        var seen = CGRect.null, around = CGRect.null, near = near
        if let window, !isHidden {
            around = convert(window.bounds, from: window)
            seen = around.intersection(CGRect(origin: .zero, size: size))
            near = min(convert(CGRect(x: 0, y: 0, width: 100, height: 100), to: window).width / 100 * window.traitCollection.displayScale, 64)
            let sound = [seen.minX, seen.minY, seen.width, seen.height, near].allSatisfy(\.isFinite)
            if !sound || seen.width < 0.5 || seen.height < 0.5 || near < 0.01 { (seen, near) = (.null, self.near) }
        }
        let zoomed = abs(near - self.near) > self.near * 1e-6
        guard again || zoomed || seen != self.seen else { return }
        let now = CACurrentMediaTime()
        if zoomed { (self.near, changed) = (near, now) }
        self.seen = seen
        guard !seen.isNull else { return rest(now) }
        gone = nil
        if let net, abs(near / net.scale - 1) > 0.002 {
            // Between two fingers it changes all the time. Until it rests, the pieces that are there do.
            if now - changed < 0.15, near / net.scale > 0.6, near / net.scale < 1.7 { wake(0.16) } else { begin() }
        } else if net == nil { begin() }
        guard let net else { return }
        // A little around it too, the nearest first.
        let edge = 160 / near, middle = CGPoint(x: seen.midX, y: seen.midY)
        func far(_ spot: Int) -> Double {
            let place = net.place(spot)
            return hypot(place.midX - middle.x, place.midY - middle.y) + (place.intersects(seen) ? 0 : 1e6)
        }
        wishes = net.spots(seen.insetBy(dx: -edge, dy: -edge)).map { ($0, far($0)) }.sorted { $0.1 < $1.1 }.map(\.0)
        net.want(wishes)
        keep(around.insetBy(dx: -around.width / 2, dy: -around.height / 2))
        settle()
        next()
    }

    /// Nothing of it is seen. Somebody may turn back at once, so it is only put away after a moment. While something else
    /// covers the whole window, it stays.
    private func rest(_ now: Double) {
        net?.want([])
        wishes = []
        guard window != nil, !pieces.isEmpty || !old.isEmpty else { return }
        if let gone, now - gone > 2 { return clear() }
        gone = gone ?? now
        wake(2.1)
    }

    private func wake(_ time: Double) {
        later?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.look(again: true) }
        later = work
        DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: work)
    }

    // MARK: The pieces

    private func begin() {
        net?.want([])
        old += pieces.values
        (pieces, busy, spoiled) = ([:], [], [])
        net = Net(size, near)
    }

    private func next() {
        guard let page, let net else { return }
        while busy.count < 2, let spot = wishes.first(where: { pieces[$0] == nil && !busy.contains($0) && !spoiled.contains($0) }) {
            busy.insert(spot)
            let size = size
            // A view must never go away beside the main thread, as it would if this had it last.
            Self.drawing.async { [weak self] in
                var whole = true
                // By the time it is its turn, the page may have been turned.
                func wanted() -> Bool {
                    whole = whole && net.wants(spot)
                    return whole
                }
                let image = wanted() ? autoreleasepool { Papers.piece(page, size, net.pixels(spot), net.scale, wanted: wanted) } : nil
                let drawn = whole
                DispatchQueue.main.async { self?.lay(drawn ? image : nil, spot, net, spoiled: drawn && image == nil) }
            }
        }
    }

    private func lay(_ image: CGImage?, _ spot: Int, _ net: Net, spoiled: Bool) {
        guard net === self.net else { return }
        busy.remove(spot)
        if spoiled { self.spoiled.insert(spot) }
        if let image, pieces[spot] == nil {
            still {
                let piece = CALayer()
                (piece.contents, piece.isOpaque, piece.frame) = (image, true, net.place(spot))
                // Over the small picture of the page it comes gently. In place of one that was sharp, at once.
                if old.isEmpty {
                    let fade = CABasicAnimation(keyPath: "opacity")
                    (fade.fromValue, fade.duration) = (0, 0.1)
                    piece.add(fade, forKey: nil)
                }
                layer.addSublayer(piece)
                pieces[spot] = piece
            }
        }
        settle()
        next()
    }

    /// Once everything that is seen is there, the pieces of another nearness go.
    private func settle() {
        guard !old.isEmpty, let net, !seen.isNull, net.spots(seen).allSatisfy({ pieces[$0] != nil }) else { return }
        still { for piece in old { piece.removeFromSuperlayer() } }
        old = []
    }
}

extension PrintView {
    static func made() -> PrintView { CommandLine.arguments.contains("apple") ? OldPrint() : PrintView() }
    static var living: Int { all.filter { $0.view != nil }.count }
    /// Whether everything that is seen is there, as sharp as it has to be.
    var sharp: Bool {
        guard let net, !seen.isNull else { return false }
        return abs(near / net.scale - 1) < 0.003 && old.isEmpty && net.spots(seen).allSatisfy { pieces[$0] != nil }
    }
    var parts: Int { pieces.count + old.count }
}
