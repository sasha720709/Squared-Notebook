import PencilKit
import SwiftUI

/// What the AI was shown of a page: which part of it, and how it counts places there.
struct Sight: Codable {
    let page: UUID
    let area: CGRect
    /// How large the picture is, in pixels. Google's and OpenAI's models count every picture as 1000 by 1000.
    let size: CGSize

    /// How large a page is drawn for the AI. Claude makes a picture smaller if it has more than 4784 squares of 28
    /// pixels, and then counts in that smaller one: every place it names would be shifted.
    static func scale(_ area: CGRect) -> CGFloat {
        min(1.6, 2300 / max(area.width, area.height), (4500 * 784 / max(area.width * area.height, 1)).squareRoot())
    }

    init(page: UUID, area: CGRect, thousand: Bool = false) {
        let scale = Self.scale(area)
        (self.page, self.area) = (page, area)
        size = thousand ? CGSize(width: 1000, height: 1000) : CGSize(width: (area.width * scale).rounded(), height: (area.height * scale).rounded())
    }

    /// For a picture that was made smaller than that.
    init(page: UUID, area: CGRect, size: CGSize) { (self.page, self.area, self.size) = (page, area, size) }

    /// Said with the picture.
    var words: String { "\(Int(size.width)) × \(Int(size.height))" }

    /// A place in the picture as a place on the page. Nothing if it isn't one.
    func place(left: Double, top: Double, right: Double, bottom: Double) -> CGRect? {
        let across = area.width / size.width, down = area.height / size.height
        let box = CGRect(x: area.minX + min(left, right) * across, y: area.minY + min(top, bottom) * down, width: abs(right - left) * across, height: abs(bottom - top) * down)
        let inside = box.intersection(area)
        return inside.isNull || inside.width < 1 && inside.height < 1 ? nil : inside
    }
}

/// A place on a page that the AI points at, with a few words about it. It lies over the page and is no part of it:
/// it is never exported, and undo knows nothing of it.
struct Remark: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case mistake, right, note
        var color: UIColor {
            switch self {
            case .mistake: UIColor(red: 0.85, green: 0.33, blue: 0.27, alpha: 1)
            case .right: UIColor(red: 0.13, green: 0.6, blue: 0.34, alpha: 1)
            case .note: UIColor(red: 0.2, green: 0.45, blue: 0.88, alpha: 1)
            }
        }
    }

    var id = UUID()
    let page: UUID
    let kind: Kind
    let words: String
    let box: CGRect
    /// The ink that was there. Once it is another, the user has done something about it.
    let ink: [Int]

    /// The model points roughly. What is written there says exactly where it is.
    init(_ kind: Kind, _ words: String, near rough: CGRect, page: UUID, on drawing: PKDrawing) {
        (self.page, self.kind, self.words) = (page, kind, words)
        let wide = rough.insetBy(dx: -5, dy: -5)
        let meant = drawing.strokes.lazy.filter { $0.ink.inkType != .marker }.map(\.renderBounds).filter {
            // Not the ring or the line around it all.
            wide.contains(CGPoint(x: $0.midX, y: $0.midY)) && $0.width < rough.width * 1.5 + 14 && $0.height < rough.height * 1.5 + 14
        }
        box = (meant.reduce(nil as CGRect?) { $0?.union($1) ?? $1 } ?? rough).insetBy(dx: -5, dy: -5)
        ink = Self.ink(Self.places(drawing), in: box)
    }

    /// Where each stroke is, and when it was written: that tells one from another.
    static func places(_ drawing: PKDrawing) -> [(box: CGRect, time: Int)] {
        drawing.strokes.map { ($0.renderBounds, Int(($0.path.creationDate.timeIntervalSinceReferenceDate * 100).rounded())) }
    }

    static func ink(_ strokes: [(box: CGRect, time: Int)], in box: CGRect) -> [Int] { strokes.filter { $0.box.intersects(box) }.map(\.time).sorted() }

    // MARK: Kept beside the notebook, on this device alone

    private static func file(_ notebook: UUID) -> URL { Disk.folder(notebook).appending(path: "remarks.json") }

    static func kept(_ notebook: UUID) -> [Remark] {
        Disk.queue.sync { try? Data(contentsOf: file(notebook)) }.flatMap { try? JSONDecoder().decode([Remark].self, from: $0) } ?? []
    }

    static func keep(_ all: [Remark], _ notebook: UUID) {
        let data = all.isEmpty ? nil : try? JSONEncoder().encode(all)
        Disk.queue.async {
            // The notebook may have been deleted in the meantime.
            let file = file(notebook)
            guard FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path) else { return }
            if let data { try? Disk.write(data, to: file) } else { try? FileManager.default.removeItem(at: file) }
        }
    }
}

/// How one of them is drawn: light and words under the ink, so that they never hide what is written, and the pen writes
/// over them as over anything else. Only the arrow is above it. The words are as large at every zoom, or nearly.
@MainActor
final class RemarkSign {
    let remark: Remark
    let light = CAShapeLayer(), arrow = CAShapeLayer()
    let words: RemarkWords
    /// Where the words are on the page.
    private(set) var place = CGRect.zero
    /// Where they begin, and how far they may go.
    private var corner = CGPoint.zero, room = CGRect.zero

    init(_ remark: Remark, dark: Bool, gone: @escaping () -> Void) {
        self.remark = remark
        words = RemarkWords(remark, gone: gone)
        words.wear(dark)
        let color = remark.kind.color
        light.path = CGPath(roundedRect: remark.box, cornerWidth: min(9, remark.box.height / 2), cornerHeight: min(9, remark.box.height / 2), transform: nil)
        (light.fillColor, light.strokeColor, light.lineWidth) = (color.withAlphaComponent(0.17).cgColor, color.withAlphaComponent(0.75).cgColor, 1.4)
        (light.shadowColor, light.shadowOpacity, light.shadowRadius, light.shadowOffset) = (color.cgColor, 0.55, 6, .zero)
        (arrow.fillColor, arrow.strokeColor, arrow.lineCap, arrow.lineJoin) = (nil, color.cgColor, .round, .round)
    }

    static let most = 1.2
    /// How large the words are for each point of the page. They have to be readable where the whole width of the page
    /// is seen, in a small window beside another app too, and get smaller only from further away.
    private func part(_ zoom: Double, _ fit: Double) -> Double { min(max(zoom, 0.6, 0.8 * min(zoom / max(fit, 0.01), 1)), Self.most) / max(zoom, 0.01) }
    /// How much of the page the words take.
    private func size(_ part: Double) -> CGSize { CGSize(width: words.bounds.width * part, height: words.bounds.height * part) }

    /// Looks for a place near it where the words hide as little as possible.
    /// - Parameter taken: what is written on the page.
    /// - Parameter others: where nothing at all may be hidden.
    /// - Parameter fit: the zoom at which the page is as wide as the window.
    func settle(on page: CGRect, zoom: Double, fit: Double, taken: [CGRect], others: [CGRect]) -> CGRect {
        let size = size(part(zoom, fit)), box = remark.box, gap = 24.0
        room = page.insetBy(dx: 6, dy: 6)
        var best = (cost: Double.infinity, at: CGPoint.zero)
        for x in [box.maxX + gap, room.maxX - size.width, box.midX - size.width / 2, box.minX - gap - size.width, room.minX] {
            for step in -10...10 {
                let y = box.midY - size.height / 2 + Double(step) * 22
                let at = CGPoint(x: max(min(x, room.maxX - size.width), room.minX), y: max(min(y, room.maxY - size.height), room.minY)), here = CGRect(origin: at, size: size)
                func hidden(_ all: [CGRect]) -> Double {
                    all.reduce(0) { sum, one in
                        let both = here.intersection(one)
                        return both.isNull ? sum : sum + max(both.width, 2) * max(both.height, 2)
                    }
                }
                let cost = hidden(taken) + 40 * hidden(others + [box.insetBy(dx: -6, dy: -6)]) + 3 * hypot(here.midX - box.midX, here.midY - box.midY)
                if cost < best.cost { best = (cost, at) }
            }
        }
        corner = best.at
        return CGRect(origin: corner, size: size)
    }

    func lay(_ zoom: Double, fit: Double) {
        let part = part(zoom, fit), size = size(part)
        // From further away they take more of the page, and stay on it.
        place = CGRect(origin: CGPoint(x: max(min(corner.x, room.maxX - size.width), room.minX), y: max(min(corner.y, room.maxY - size.height), room.minY)), size: size)
        words.transform = CGAffineTransform(scaleX: part, y: part)
        words.center = CGPoint(x: place.midX, y: place.midY)
        arrow.lineWidth = 2 * part
        arrow.path = way(place, 9 * part)
    }

    private func way(_ from: CGRect, _ tip: Double) -> CGPath? {
        let box = remark.box.insetBy(dx: -3, dy: -3)
        func near(_ point: CGPoint, _ box: CGRect) -> CGPoint { CGPoint(x: min(max(point.x, box.minX), box.maxX), y: min(max(point.y, box.minY), box.maxY)) }
        let start = near(CGPoint(x: box.midX, y: box.midY), from), end = near(start, box), long = hypot(end.x - start.x, end.y - start.y)
        guard long > tip else { return nil }
        // A little bent, as if drawn by hand.
        let bend = CGPoint(x: (start.x + end.x) / 2 + (end.y - start.y) * 0.16, y: (start.y + end.y) / 2 - (end.x - start.x) * 0.16)
        let path = CGMutablePath()
        path.move(to: start)
        path.addQuadCurve(to: end, control: bend)
        let angle = atan2(end.y - bend.y, end.x - bend.x)
        path.move(to: CGPoint(x: end.x - tip * cos(angle - 0.5), y: end.y - tip * sin(angle - 0.5)))
        path.addLine(to: end)
        path.addLine(to: CGPoint(x: end.x - tip * cos(angle + 0.5), y: end.y - tip * sin(angle + 0.5)))
        return path
    }

    func appear() {
        for layer in [light, arrow] { layer.add(Self.fade(0, 1), forKey: nil) }
        words.alpha = 0
        UIView.animate(withDuration: 0.35, delay: 0, options: .allowUserInteraction) { self.words.alpha = 1 }
    }

    func leave(slowly: Bool) {
        guard slowly else { return remove() }
        for layer in [light, arrow] {
            layer.add(Self.fade(layer.opacity, 0), forKey: nil)
            layer.opacity = 0
        }
        UIView.animate(withDuration: 0.35) { self.words.alpha = 0 } completion: { _ in self.remove() }
    }

    private func remove() {
        light.removeFromSuperlayer()
        arrow.removeFromSuperlayer()
        words.removeFromSuperview()
    }

    private static func fade(_ from: Float, _ to: Float) -> CABasicAnimation {
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue, fade.duration) = (from, to, 0.35)
        return fade
    }
}

/// The words of it. They lie below the canvas: the page hears of a tap on them (`PageView.putAway`).
final class RemarkWords: UIView {
    private let gone: () -> Void
    private let label = UILabel()

    init(_ remark: Remark, gone: @escaping () -> Void) {
        self.gone = gone
        super.init(frame: .zero)
        let edge = 10.0
        label.numberOfLines = 0
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.text = remark.words
        // Hebrew and Arabic begin on the right, whatever language the app is in.
        label.textAlignment = remark.words.unicodeScalars.first(where: \.properties.isAlphabetic).map(Letters.backwards) == true ? .right : .left
        let size = label.sizeThatFits(CGSize(width: 190, height: CGFloat.greatestFiniteMagnitude))
        label.frame = CGRect(x: edge, y: edge - 2, width: ceil(size.width), height: ceil(size.height))
        bounds = CGRect(x: 0, y: 0, width: label.frame.width + 2 * edge, height: label.frame.height + 2 * edge - 4)
        addSubview(label)
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        (layer.borderWidth, layer.borderColor) = (1, remark.kind.color.withAlphaComponent(0.45).cgColor)
        (layer.shadowColor, layer.shadowOpacity, layer.shadowRadius, layer.shadowOffset) = (UIColor.black.cgColor, 0.14, 8, CGSize(width: 0, height: 3))
        layer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: 12, cornerHeight: 12, transform: nil)
        isAccessibilityElement = true
        accessibilityLabel = remark.words
        accessibilityTraits = .button
        accessibilityHint = String(localized: "Removes this mark")
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }
    override func accessibilityActivate() -> Bool {
        gone()
        return true
    }

    /// The page may be shown larger than it is, and the words with it, up to `RemarkSign.most`.
    override func layoutSubviews() {
        super.layoutSubviews()
        label.contentScaleFactor = traitCollection.displayScale * RemarkSign.most
    }

    /// On dark paper the ink is light: over white words it couldn't be seen.
    func wear(_ dark: Bool) {
        backgroundColor = dark ? UIColor(white: 0.23, alpha: 1) : .white
        label.textColor = UIColor(white: dark ? 0.95 : 0.13, alpha: 1)
    }
}

/// How many there are on the open page, and the way to put them all away.
struct RemarkBar: View {
    let desk: Desk
    /// The answers lie there, and what was marked for the last one can be taken back in them.
    let covered: Bool

    var body: some View {
        let count = covered ? 0 : desk.remarksHere
        ZStack {
            if count > 0 {
                HStack(spacing: 2) {
                    Text("Marks on the page: \(count)").foregroundStyle(.secondary)
                    Button { desk.clearRemarks() } label: { Text("Clear").fontWeight(.semibold).padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(.tint)
                }
                .font(.subheadline)
                .padding(.leading, 16).padding(.trailing, 6)
                .modifier(Glass(shape: Capsule(), steady: true))
                .asRead()
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                .accessibilityIdentifier("remarks")
            }
        }
        .animation(.smooth(duration: 0.3), value: count > 0)
    }
}
