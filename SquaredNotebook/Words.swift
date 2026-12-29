import PDFKit

/// The printed words of a page, for the finger that selects them. They are counted as in the text of the page.
final class Words {
    private struct Row {
        let box: CGRect
        let range: NSRange
        /// Hebrew and Arabic begin on the right.
        let fromRight: Bool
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
            guard let first = words.first, let last = words.last else { return Row(box: box, range: range, fromRight: false) }
            return Row(box: box, range: range, fromRight: self.box(first).midX > self.box(last).midX)
        }
        if rows.isEmpty { return nil }
    }

    /// The word at a place. Nil, if none is that near.
    func word(at point: CGPoint, within reach: Double) -> NSRange? {
        guard let row = row(at: point), row.box.insetBy(dx: -reach, dy: -reach).contains(point) else { return nil }
        let near = words(in: row.range).map { ($0, away(box($0), point.x)) }.min { $0.1 < $1.1 }
        return near.flatMap { $0.1 <= reach ? $0.0 : nil }
    }

    /// The word that is nearest to a place, wherever that is.
    func word(near point: CGPoint) -> NSRange? {
        guard let row = row(at: point) else { return nil }
        return words(in: row.range).min { away(box($0), point.x) < away(box($1), point.x) }
    }

    /// The letter that is nearest to a place.
    func letter(near point: CGPoint) -> Int? {
        guard let row = row(at: point) else { return nil }
        return (row.range.location..<row.range.upperBound).min { far($0, point.x) < far($1, point.x) }
    }

    /// Where the text is, line by line.
    func boxes(_ range: NSRange) -> [CGRect] {
        rows.compactMap { row in
            guard let part = row.range.intersection(range), part.length > 0 else { return nil }
            let box = part == row.range ? row.box : box(part)
            return box.width > 0 ? CGRect(x: box.minX, y: row.box.minY, width: box.width, height: row.box.height) : nil
        }
    }

    /// The edges where a text begins and ends.
    func ends(_ range: NSRange) -> (CGRect, CGRect)? {
        let boxes = boxes(range)
        guard let first = boxes.first, let last = boxes.last,
              let top = rows.first(where: { $0.range.intersection(range) != nil }), let low = rows.last(where: { $0.range.intersection(range) != nil }) else { return nil }
        return (CGRect(x: top.fromRight ? first.maxX : first.minX, y: first.minY, width: 0, height: first.height),
                CGRect(x: low.fromRight ? last.minX : last.maxX, y: last.minY, width: 0, height: last.height))
    }

    func string(_ range: NSRange) -> String { page.selection(for: range)?.string ?? text.substring(with: range) }

    /// On the same height, or else the nearest one.
    private func row(at point: CGPoint) -> Row? {
        rows.min { far($0.box, point) < far($1.box, point) }
    }

    private func far(_ box: CGRect, _ point: CGPoint) -> Double {
        max(box.minY - point.y, point.y - box.maxY, 0) * 4 + away(box, point.x)
    }

    private func far(_ letter: Int, _ x: Double) -> Double {
        let box = box(NSRange(location: letter, length: 1))
        return box.width > 0 ? abs(box.midX - x) : .infinity
    }

    private func away(_ box: CGRect, _ x: Double) -> Double { max(box.minX - x, x - box.maxX, 0) }

    private func box(_ range: NSRange) -> CGRect { page.selection(for: range)?.bounds(for: page).applying(turn) ?? .zero }

    private func words(in range: NSRange) -> [NSRange] {
        var words: [NSRange] = []
        text.enumerateSubstrings(in: range, options: [.byWords, .substringNotRequired]) { _, word, _, _ in words.append(word) }
        return words
    }
}
