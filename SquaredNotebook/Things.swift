import UIKit

/// A shape, an arrow, a note or words on a whiteboard, under the ink.
struct Thing: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case box, oval, diamond, arrow, line, note, text
        var id: String { rawValue }
        static let shapes: [Kind] = [.box, .oval, .diamond, .arrow, .line]

        var name: String { String(localized: label) }
        private var label: LocalizedStringResource {
            switch self {
            case .box: "Rectangle"
            case .oval: "Circle"
            case .diamond: "Diamond"
            case .arrow: "Arrow"
            case .line: "Line"
            case .note: "Note"
            case .text: "Text"
            }
        }

        var symbol: String {
            switch self {
            case .box: "rectangle"
            case .oval: "circle"
            case .diamond: "diamond"
            case .arrow: "arrow.up.right"
            case .line: "line.diagonal"
            case .note: "note.text"
            case .text: "textformat"
            }
        }

        /// It has two ends and nothing inside.
        var thin: Bool { self == .arrow || self == .line }
    }

    var id = UUID()
    var kind: Kind
    var box: CGRect
    /// As hex, like the ink.
    var color: String
    var words = ""
    var letters = 24.0
    /// Where a line begins and ends, as parts of the box.
    var from = CGPoint.zero
    var to = CGPoint(x: 1, y: 1)
    /// Only its outline, as in a sketch: what is behind it can be seen.
    var bare: Bool?
    /// It is only a small sign over the page, and opens when it is tapped: see Comment.swift.
    var comment: Comment?
    /// It is a table, and no box: see Cells.swift.
    var table: Cells?

    private static let edge = 14.0
    private static let wide = 3.0

    init(_ kind: Kind, from start: CGPoint, to end: CGPoint, color: String, bare: Bool = false) {
        (self.kind, self.color, self.bare) = (kind, color, bare ? true : nil)
        box = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: max(abs(end.x - start.x), 1), height: max(abs(end.y - start.y), 1))
        guard kind.thin else { return }
        from = CGPoint(x: (start.x - box.minX) / box.width, y: (start.y - box.minY) / box.height)
        to = CGPoint(x: (end.x - box.minX) / box.width, y: (end.y - box.minY) / box.height)
    }

    private func place(_ part: CGPoint) -> CGPoint { CGPoint(x: box.minX + part.x * box.width, y: box.minY + part.y * box.height) }

    /// With the room that thick lines, points of arrows and shadows take.
    var bounds: CGRect { box.insetBy(dx: -14, dy: -14) }

    func holds(_ point: CGPoint) -> Bool {
        guard kind.thin else { return box.insetBy(dx: -4, dy: -4).contains(point) }
        let a = place(from), b = place(to), way = CGPoint(x: b.x - a.x, y: b.y - a.y), long = max(way.x * way.x + way.y * way.y, 1)
        let part = min(max(((point.x - a.x) * way.x + (point.y - a.y) * way.y) / long, 0), 1)
        return hypot(point.x - a.x - part * way.x, point.y - a.y - part * way.y) < (tape.map { max($0 / 2, 12) } ?? 18)
    }

    // MARK: Words

    /// Words on the page without a letter: nothing is seen of them.
    var blank: Bool { kind == .text && words.allSatisfy(\.isWhitespace) }

    /// A note is as light on dark paper as on white.
    func ink(_ dark: Bool) -> UIColor { kind == .note ? UIColor(white: 0.12, alpha: 1) : Ink.color(color, dark: dark) }
    /// Hebrew and Arabic begin on the right, whatever language the app is in.
    var side: NSTextAlignment {
        guard kind == .text else { return .center }
        return words.unicodeScalars.first(where: \.properties.isAlphabetic).map(Letters.backwards) == true ? .right : .left
    }

    /// Where the words may stand.
    var room: CGRect { kind == .text ? box : box.insetBy(dx: min(Self.edge, box.width / 5), dy: min(Self.edge, box.height / 5)) }

    /// Smaller where they would not fit.
    var fitting: Double {
        guard kind != .text, !words.isEmpty else { return letters }
        var size = letters
        while size > 7, high(size) > room.height { size *= 0.92 }
        return size
    }

    private func text(_ size: Double, _ dark: Bool = false) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = side
        return NSAttributedString(string: words, attributes: [.font: UIFont.systemFont(ofSize: size, weight: kind == .text ? .regular : .medium), .foregroundColor: ink(dark), .paragraphStyle: style])
    }

    private func high(_ size: Double) -> Double {
        text(size).boundingRect(with: CGSize(width: room.width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
    }

    /// Words alone take the room they need, and a new line where they would get too long.
    mutating func grow() {
        guard kind == .text else { return }
        let size = text(letters).boundingRect(with: CGSize(width: 640 * max(letters / 24, 1), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).size
        box.size = CGSize(width: max(ceil(size.width) + 4, 40), height: max(ceil(size.height) + 2, letters * 1.3))
    }

    /// Words of a length that nobody knew, such as in another language, get smaller until they fit into the box, and the
    /// box ends where they do.
    mutating func fit() {
        guard kind == .text else { return }
        while letters > 4, high(letters) > box.height { letters *= 0.95 }
        box.size.height = ceil(high(letters)) + 2
    }

    // MARK: Drawing

    /// Without the tape, which lies over the ink: see `cover`. Comments are never on what leaves the app.
    static func draw(_ things: [Thing], in context: CGContext, dark: Bool = false) { for thing in things where thing.tape == nil && thing.comment == nil { thing.draw(in: context, dark: dark) } }

    func draw(in context: CGContext, words: Bool = true, dark: Bool = false, lifted: Bool = false, open: Int? = nil) {
        if tape != nil { return stick(in: context, lifted: lifted) }
        if table != nil { return grid(in: context, dark: dark, open: open) }
        context.saveGState()
        defer { context.restoreGState() }
        let color = Ink.color(color, dark: dark && kind != .note)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(Self.wide)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        switch kind {
        case .box where bare == true, .oval where bare == true, .diamond where bare == true:
            context.addPath(outline)
            context.strokePath()
        case .box, .oval, .diamond:
            context.addPath(outline)
            context.setFillColor((dark ? Tint.dark : .blue).ground.cgColor)
            context.fillPath()
            context.addPath(outline)
            context.setFillColor(color.withAlphaComponent(0.09).cgColor)
            context.drawPath(using: .fillStroke)
        case .arrow, .line:
            let a = place(from), b = place(to)
            context.move(to: a)
            context.addLine(to: b)
            if kind == .arrow {
                let angle = atan2(b.y - a.y, b.x - a.x), long = min(18, hypot(b.x - a.x, b.y - a.y) / 2)
                for turn in [2.6, -2.6] {
                    context.move(to: b)
                    context.addLine(to: CGPoint(x: b.x + long * cos(angle + turn), y: b.y + long * sin(angle + turn)))
                }
            }
            context.strokePath()
        case .note:
            context.setShadow(offset: CGSize(width: 0, height: 2), blur: 6, color: UIColor.black.withAlphaComponent(0.2).cgColor)
            context.addPath(CGPath(roundedRect: box, cornerWidth: min(8, box.width / 2), cornerHeight: min(8, box.height / 2), transform: nil))
            context.setFillColor(Self.pale(color).cgColor)
            context.fillPath()
            context.setShadow(offset: .zero, blur: 0, color: nil)
        case .text: break
        }
        guard words, !self.words.isEmpty, !kind.thin else { return }
        let size = fitting, room = room, high = high(size)
        UIGraphicsPushContext(context)
        text(size, dark).draw(with: CGRect(x: room.minX, y: kind == .text ? room.minY : room.midY - high / 2, width: room.width, height: max(high, room.height)), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        UIGraphicsPopContext()
    }

    private var outline: CGPath {
        switch kind {
        case .oval: return CGPath(ellipseIn: box, transform: nil)
        case .diamond:
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: box.midY), CGPoint(x: box.midX, y: box.maxY), CGPoint(x: box.minX, y: box.midY)])
            path.closeSubpath()
            return path
        default: return CGPath(roundedRect: box, cornerWidth: min(10, box.width / 2), cornerHeight: min(10, box.height / 2), transform: nil)
        }
    }

    /// The colour of the highlighter as paper.
    private static func pale(_ color: UIColor) -> UIColor {
        var red = 0.0 as CGFloat, green = 0.0 as CGFloat, blue = 0.0 as CGFloat
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        return UIColor(red: 0.45 + 0.55 * red, green: 0.45 + 0.55 * green, blue: 0.45 + 0.55 * blue, alpha: 1)
    }
}

/// One of them on the screen.
final class ThingView: UIView {
    private var thing: Thing?
    private var dark = false
    private var lifted = false
    /// While its words are being written, only the writing shows them.
    var writes = false { didSet { if writes != oldValue { setNeedsDisplay() } } }
    /// The same for one cell of a table.
    var open: Int? { didSet { if open != oldValue { setNeedsDisplay() } } }

    init() {
        super.init(frame: .zero)
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// - Parameter lifted: for tape that shows what is under it.
    func show(_ new: Thing, dark: Bool, lifted: Bool = false) {
        guard new != thing || dark != self.dark || lifted != self.lifted else { return }
        (thing, self.dark, self.lifted) = (new, dark, lifted)
        frame = new.bounds
        // Sharp enough to be looked at from close by.
        contentScaleFactor = min(6, 3600 / max(frame.width, frame.height))
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let thing, let context = UIGraphicsGetCurrentContext() else { return }
        context.translateBy(x: -thing.bounds.minX, y: -thing.bounds.minY)
        thing.draw(in: context, words: !writes, dark: dark, lifted: lifted, open: open)
    }
}

/// A page without an end, to think on. One starts in its middle, and its edge is sixty screens
/// away in every direction, too far to be seen or reached by accident.
enum Board {
    static let size = CGSize(width: 100_000, height: 100_000)
    /// The first whiteboards were small. What was on them moves to the middle.
    static let shift = CGPoint(x: 50_000 - 2520, y: 50_000 - 1890)

    /// The part that has something on it, with an edge around.
    static func area(_ ink: CGRect, _ pictures: [Picture], _ things: [Thing]) -> CGRect {
        let whole = CGRect(origin: .zero, size: size)
        var used = (pictures.map(\.box) + things.map(\.bounds)).reduce(CGRect.null) { $0.union($1) }
        if !ink.isEmpty { used = used.union(ink) }
        if used.isNull { used = CGRect(x: whole.midX, y: whole.midY, width: 0, height: 0) }
        used = used.insetBy(dx: -max(50, (900 - used.width) / 2), dy: -max(50, (640 - used.height) / 2))
        return used.intersection(whole).integral
    }
}

/// The dots of a whiteboard: only as many as fit on the screen, moved along with the page.
/// From far away every second one goes, so that they never get dense.
final class Dots: UIView {
    /// One row is a picture that repeats downwards. As layers of their own, the dots would be two thousand.
    private let row = CALayer(), rows = CAReplicatorLayer()
    private var drawn = (step: 0.0, wide: 0.0)
    private static let dot = 2.4, edge = 3.0

    init() {
        super.init(frame: .zero)
        backgroundColor = .white
        isUserInteractionEnabled = false
        clipsToBounds = true
        row.anchorPoint = .zero
        rows.addSublayer(row)
        layer.addSublayer(rows)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    func follow(_ offset: CGPoint, _ zoom: Double) {
        guard bounds.width > 0, zoom > 0 else { return }
        var step = 40 * zoom
        while step < 24 { step *= 2 }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if step != drawn.step || bounds.width != drawn.wide { draw(step) }
        row.position = CGPoint(x: -offset.x.truncatingRemainder(dividingBy: step) - step - Self.edge, y: -offset.y.truncatingRemainder(dividingBy: step) - step - Self.edge)
        rows.instanceCount = Int(bounds.height / step) + 4
        rows.instanceTransform = CATransform3DMakeTranslation(0, step, 0)
        CATransaction.commit()
    }

    /// The distance between them changes only while the page is zoomed.
    private func draw(_ step: Double) {
        drawn = (step, bounds.width)
        let count = Int(bounds.width / step) + 4, sharp = traitCollection.displayScale > 0 ? traitCollection.displayScale : 2
        // Whole pixels, or it would be stretched a little.
        let size = CGSize(width: ceil((Double(count - 1) * step + 2 * Self.edge) * sharp) / sharp, height: 2 * Self.edge)
        let format = UIGraphicsImageRendererFormat()
        format.scale = sharp
        row.contents = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.78, alpha: 1).setFill()
            for index in 0..<count { context.cgContext.fillEllipse(in: CGRect(x: Double(index) * step + Self.edge - Self.dot / 2, y: Self.edge - Self.dot / 2, width: Self.dot, height: Self.dot)) }
        }.cgImage
        row.contentsScale = sharp
        row.bounds.size = size
    }
}

extension Notebook {
    var isBoard: Bool { board == true }
    var isCanvas: Bool { canvas == true }
    func things(_ page: UUID) -> [Thing] { things?[page.uuidString] ?? [] }

    func size(_ page: UUID) -> CGSize { isBoard ? Board.size : wide(page) ? Paper.wide : Paper.size(print(page)) }

    /// What of a page is shown outside the app and in small: all of it, or the used part of a whiteboard.
    func area(_ page: UUID) -> CGRect {
        guard isBoard else { return CGRect(origin: .zero, size: size(page)) }
        return Board.area(Disk.queue.sync { Disk.drawing(id, page) }.bounds, pictures(page), things(page).filter { $0.comment == nil })
    }
}
