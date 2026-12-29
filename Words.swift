import PDFKit

/// The printed words of a page, for the finger that selects them. They are counted as in the text of the page.
final class Words {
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
        guard let page = document.page(at: index), let paper = page.pageRef, let text = page.string, page.numberOfCharacters > 0 else { return nil }
        (self.document, self.page, self.text, turn) = (document, page, text as NSString, Papers.turn(paper, filling: size))
        let all = NSRange(location: 0, length: min(page.numberOfCharacters, self.text.length))
        rows = (page.selection(for: all)?.selectionsByLine() ?? []).compactMap { line in
            guard line.numberOfTextRanges(on: page) > 0 else { return nil }
            let range = line.range(at: 0, on: page), box = line.bounds(for: page).applying(turn)
            guard range.length > 0, box.width > 0, box.height > 0 else { return nil }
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

