import PDFKit
import UIKit

/// The printed words of a page, for the finger that selects them. They are counted as in the text of the page.
final class Wording {
    private struct Row {
        let box: CGRect
        let range: NSRange
        /// It is read downwards or upwards, on a page that lies on its side.
        var sideways = false
        /// Hebrew and Arabic begin on the right.
        var backwards = false
    }

    /// Where a text begins or ends, from the top of its line to the bottom.
    struct Edge {
        let top: CGPoint, low: CGPoint
        var middle: CGPoint { CGPoint(x: (top.x + low.x) / 2, y: (top.y + low.y) / 2) }
    }

    /// A page doesn't keep its document.
    private let document: PDFDocument
    private let page: PDFPage
    private let text: NSString
    /// From the paper in the file to the page as it is shown.
    private let turn: CGAffineTransform
    private var rows: [Row] = []

    /// Nil, if nothing is printed that is text. A photo of a page has none.
    init?(_ file: URL, _ index: Int, filling size: CGSize) {
        guard let document = PDFDocument(url: file) else { return nil }
        if document.isLocked { document.unlock(withPassword: "") }
        guard let page = document.page(index), let paper = page.pageRef, let text = page.string, page.numberOfCharacters > 0 else { return nil }
        (self.document, self.page, self.text, turn) = (document, page, text as NSString, Papers.turn(Papers.Leaf(paper), filling: size))
        let all = NSRange(location: 0, length: min(page.numberOfCharacters, self.text.length))
        rows = (page.selection(for: all)?.selectionsByLine() ?? []).compactMap { line in
            // Never further than the text goes: asked for letters behind its end, it would close the app.
            guard line.numberOfTextRanges(on: page) > 0, case let own = line.range(at: 0, on: page), own.location < self.text.length,
                  let range = own.intersection(all), range.length > 0 else { return nil }
            let box = line.bounds(for: page).applying(turn)
            guard box.width > 0, box.height > 0 else { return nil }
            let words = self.words(in: range)
            guard let first = words.first, let last = words.last, first != last else { return Row(box: box, range: range, backwards: Self.fromRight(text, range)) }
            let sideways = box.height > box.width, from = self.box(first), to = self.box(last)
            return Row(box: box, range: range, sideways: sideways, backwards: sideways ? from.midY > to.midY : from.midX > to.midX)
        }
        if rows.isEmpty { return nil }
    }

    /// The word at a place. Nil, if none is that near.
    func word(at point: CGPoint, within reach: Double) -> NSRange? {
        guard let word = word(near: point), away(box(word), point) <= reach else { return nil }
        return word
    }

    /// The word that is nearest to a place, wherever that is.
    func word(near point: CGPoint) -> NSRange? {
        guard let row = row(at: point) else { return nil }
        return words(in: row.range).map { ($0, away(box($0), point)) }.min { $0.1 < $1.1 }?.0
    }

    /// The letter that is nearest to a place.
    func letter(near point: CGPoint) -> Int? {
        guard let row = row(at: point) else { return nil }
        return (row.range.location..<row.range.upperBound).map { letter -> (Int, Double) in
            let box = box(NSRange(location: letter, length: 1))
            return (letter, box.width > 0 ? abs(row.sideways ? box.midY - point.y : box.midX - point.x) : .infinity)
        }.min { $0.1 < $1.1 }?.0
    }

    /// Where the text is, line by line.
    func boxes(_ range: NSRange) -> [CGRect] {
        rows.compactMap { row in
            guard let part = row.range.intersection(range), part.length > 0 else { return nil }
            let box = part == row.range ? row.box : box(part)
            guard box.width > 0 else { return nil }
            return row.sideways ? CGRect(x: row.box.minX, y: box.minY, width: row.box.width, height: box.height) : CGRect(x: box.minX, y: row.box.minY, width: box.width, height: row.box.height)
        }
    }

    /// Where a text begins and where it ends.
    func ends(_ range: NSRange) -> (Edge, Edge)? {
        let boxes = boxes(range), rows = rows.filter { ($0.range.intersection(range)?.length ?? 0) > 0 }
        guard let first = boxes.first, let last = boxes.last, let top = rows.first, let low = rows.last else { return nil }
        return (edge(first, top, atEnd: false), edge(last, low, atEnd: true))
    }

    private func edge(_ box: CGRect, _ row: Row, atEnd: Bool) -> Edge {
        let far = row.backwards != atEnd
        guard row.sideways else {
            let x = far ? box.maxX : box.minX
            return Edge(top: CGPoint(x: x, y: box.minY), low: CGPoint(x: x, y: box.maxY))
        }
        let y = far ? box.maxY : box.minY
        return Edge(top: CGPoint(x: row.backwards ? box.minX : box.maxX, y: y), low: CGPoint(x: row.backwards ? box.maxX : box.minX, y: y))
    }

    func string(_ range: NSRange) -> String { page.selection(for: range)?.string ?? text.substring(with: range) }

    /// The line at this height, or else the nearest one.
    private func row(at point: CGPoint) -> Row? {
        rows.map { row -> (Row, Double) in
            let x = max(row.box.minX - point.x, point.x - row.box.maxX, 0), y = max(row.box.minY - point.y, point.y - row.box.maxY, 0)
            return (row, row.sideways ? 4 * x + y : 4 * y + x)
        }.min { $0.1 < $1.1 }?.0
    }

    private func away(_ box: CGRect, _ point: CGPoint) -> Double {
        hypot(max(box.minX - point.x, point.x - box.maxX, 0), max(box.minY - point.y, point.y - box.maxY, 0))
    }

    private static func fromRight(_ text: String, _ range: NSRange) -> Bool {
        (text as NSString).substring(with: range).unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) }
    }

    private func box(_ range: NSRange) -> CGRect { page.selection(for: range)?.bounds(for: page).applying(turn) ?? .zero }

    private func words(in range: NSRange) -> [NSRange] {
        var words: [NSRange] = []
        text.enumerateSubstrings(in: range, options: [.byWords, .substringNotRequired]) { _, word, _, _ in words.append(word) }
        return words
    }
}

/// The printed words that are selected on a page, with a knob at both ends. All places are those of the page.
final class Chosen {
    let layer = CALayer()
    private let shade = CAShapeLayer(), knobs = CAShapeLayer()
    private var words: Wording?
    private(set) var looked = false
    private(set) var range: NSRange?
    /// The word that was held first, or the letter at the end that stays while the other one is pulled.
    private var first = NSRange()
    /// From the finger on a knob to the line it stands for.
    private var shift = CGVector.zero
    /// The knobs are as large on the screen however near the page is.
    var zoom = 1.0 { didSet { if zoom != oldValue, range != nil { show() } } }

    init() {
        let blue = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1)
        shade.fillColor = blue.withAlphaComponent(0.2).cgColor
        knobs.fillColor = blue.cgColor
        for part in [shade, knobs] { layer.addSublayer(part) }
    }

    /// The words of this page, which were read beside the main thread.
    func know(_ words: Wording?) { (self.words, looked) = (words, true) }

    /// Another page is here.
    func forget() {
        (words, looked) = (nil, false)
        drop()
    }

    func drop() {
        guard range != nil else { return }
        range = nil
        show()
    }

    /// A finger is held there. False, if no printed word is under it.
    func begin(at point: CGPoint, _ file: URL, _ page: Int, filling size: CGSize) -> Bool {
        if !looked { (words, looked) = (Wording(file, page, filling: size), true) }
        guard let word = words?.word(at: point, within: 8 / zoom) else { return false }
        (first, range) = (word, word)
        show()
        return true
    }

    /// It goes on, and takes along the words on its way.
    func go(to point: CGPoint) { if let word = words?.word(near: point) { take(NSUnionRange(first, word)) } }

    /// Whether a knob is there.
    func grabs(_ point: CGPoint) -> Bool { knob(at: point) != nil }

    func grab(_ point: CGPoint) {
        guard let range, let end = knob(at: point) else { return }
        first = NSRange(location: end.last ? range.location : range.upperBound - 1, length: 1)
        shift = CGVector(dx: end.edge.middle.x - point.x, dy: end.edge.middle.y - point.y)
    }

    func pull(to point: CGPoint) {
        guard let letter = words?.letter(near: CGPoint(x: point.x + shift.dx, y: point.y + shift.dy)) else { return }
        take(NSUnionRange(first, NSRange(location: letter, length: 1)))
    }

    var text: String { range.flatMap { words?.string($0) } ?? "" }
    var lines: [CGRect] { range.flatMap { words?.boxes($0) } ?? [] }
    var box: CGRect { lines.reduce(.null) { $0.union($1) } }
    func holds(_ point: CGPoint) -> Bool { lines.contains { $0.insetBy(dx: -8 / zoom, dy: -4 / zoom).contains(point) } }

    private func take(_ new: NSRange) {
        guard new != range else { return }
        range = new
        show()
    }

    /// The knob of the beginning is above its line, the other one below.
    private func knob(at point: CGPoint) -> (edge: Wording.Edge, last: Bool)? {
        guard let range, let ends = words?.ends(range) else { return nil }
        let near = [(ends.0, false), (ends.1, true)].map { edge, last -> (Wording.Edge, Bool, Double) in
            let spots = [edge.top, edge.middle, edge.low, middle(edge, last)]
            return (edge, last, spots.map { hypot($0.x - point.x, $0.y - point.y) * zoom }.min() ?? .infinity)
        }.min { $0.2 < $1.2 }
        return near.flatMap { $0.2 < 20 ? ($0.0, $0.1) : nil }
    }

    /// The middle of the round part of a knob.
    private func middle(_ edge: Wording.Edge, _ last: Bool) -> CGPoint {
        let end = last ? edge.low : edge.top, long = max(hypot(edge.low.x - edge.top.x, edge.low.y - edge.top.y), 0.1), out = (last ? 5 : -5) / zoom / long
        return CGPoint(x: end.x + (edge.low.x - edge.top.x) * out, y: end.y + (edge.low.y - edge.top.y) * out)
    }

    private func show() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let range, let words, let ends = words.ends(range) else { return (shade.path, knobs.path) = (nil, nil) }
        let boxes = CGMutablePath(), both = CGMutablePath(), point = 1 / zoom
        for line in words.boxes(range) { boxes.addRect(line) }
        for (edge, last) in [(ends.0, false), (ends.1, true)] {
            both.addRect(CGRect(origin: edge.top, size: .zero).union(CGRect(origin: edge.low, size: .zero)).insetBy(dx: -point, dy: -point))
            let round = middle(edge, last)
            both.addEllipse(in: CGRect(x: round.x - 6 * point, y: round.y - 6 * point, width: 12 * point, height: 12 * point))
        }
        (shade.path, knobs.path) = (boxes, both)
    }
}
