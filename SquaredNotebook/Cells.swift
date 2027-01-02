import UIKit

/// A table on a page. For everything else it is an outlined box that also has all of its words as one text: versions
/// that don't know tables show that, and keep it.
struct Cells: Codable, Hashable {
    /// Row by row, all of them as long.
    var cells: [[String]]
    /// The first row says what is below it.
    var head: Bool
    /// How much of the box each column and each row takes.
    var widths: [Double]
    var heights: [Double]

    /// Hebrew and Arabic have the first column on the right. The first letter in it decides, and then it stays so, also
    /// while other words are typed.
    private var mirrored: Bool?

    var columns: Int { widths.count }
    var rows: Int { heights.count }
    var right: Bool { mirrored == true }
    var words: String { cells.map { $0.joined(separator: " | ") }.joined(separator: "\n") }

    /// What is written in a cell.
    func words(_ row: Int, _ column: Int) -> String {
        cells.indices.contains(row) && cells[row].indices.contains(column) ? cells[row][column] : ""
    }

    /// Nothing if there is no cell. What is too much for a page is left out.
    init?(_ rows: [[String]], head: Bool) {
        let rows = rows.prefix(60), wide = min(rows.map(\.count).max() ?? 0, 16)
        guard wide > 0 else { return nil }
        cells = rows.map { Array($0.prefix(wide)) + Array(repeating: "", count: max(wide - $0.count, 0)) }
        self.head = head
        widths = Array(repeating: 1 / Double(wide), count: wide)
        heights = Array(repeating: 1 / Double(rows.count), count: rows.count)
        turn()
    }

    mutating func turn() {
        guard mirrored == nil else { return }
        for words in cells.joined() {
            if let letter = words.unicodeScalars.first(where: \.properties.isAlphabetic) { return mirrored = Letters.backwards(letter) }
        }
    }
}

extension Cells {
    private enum CodingKeys: String, CodingKey { case cells, head, widths, heights, mirrored }

    /// From a file. In a damaged one the widths and heights may not fit to the cells.
    init(from decoder: Decoder) throws {
        let kept = try decoder.container(keyedBy: CodingKeys.self)
        let rows = try kept.decode([[String]].self, forKey: .cells), head = try kept.decode(Bool.self, forKey: .head)
        // Without any cell it gets an empty one: the notebook isn't lost because of that.
        guard var table = Cells(rows, head: head) ?? Cells([[""]], head: head) else {
            throw DecodingError.dataCorruptedError(forKey: .cells, in: kept, debugDescription: "no cell")
        }
        let widths = try kept.decode([Double].self, forKey: .widths), heights = try kept.decode([Double].self, forKey: .heights)
        if widths.count >= table.columns, heights.count >= table.rows, (widths + heights).allSatisfy({ $0.isFinite && $0 > 0 }) {
            // More rows than a new table may have: they were added by hand.
            table.cells = heights.indices.map { row in widths.indices.map { column in rows.indices.contains(row) && rows[row].indices.contains(column) ? rows[row][column] : "" } }
            (table.widths, table.heights) = (widths, heights)
        }
        table.mirrored = try kept.decodeIfPresent(Bool.self, forKey: .mirrored) ?? table.mirrored
        self = table
    }
}

extension Thing {
    /// - Parameter wide: how wide it should be. Without that, as its words need it.
    /// - Parameter most: wider it must not get.
    init(_ table: Cells, at corner: CGPoint, wide: Double?, most: Double, letters: Double, color: String) {
        self.init(.box, from: corner, to: corner, color: color, bare: true)
        (self.table, self.letters, words) = (table, letters, table.words)
        box.size = CGSize(width: min(max(wide ?? wishes.reduce(0, +), letters * 2 * Double(table.columns)), most), height: 1)
        share()
        arrange()
    }

    /// Between the words of a cell and its edge.
    private var gap: Double { letters * 0.4 }

    /// How much each column would like to have, at least enough to write something in it by hand.
    private var wishes: [Double] {
        guard let table else { return [] }
        return (0..<table.columns).map { column in max((0..<table.rows).map { ceil(cellText($0, column).size().width) }.max() ?? 0, letters * 2.4) + 2 * gap }
    }

    /// Each column gets as much of the width as its words need. If that is too much, narrow ones keep what they need, and
    /// the wide ones share the rest.
    private mutating func share() {
        let wishes = wishes, whole = wishes.reduce(0, +), room = box.width
        var widths = wishes.map { $0 + max(room - whole, 0) / Double(wishes.count) }
        if whole > room {
            var left = room, open = wishes.count
            for (index, wish) in wishes.enumerated().sorted(by: { $0.element < $1.element }) {
                widths[index] = min(wish, left / Double(open))
                left -= widths[index]
                open -= 1
            }
        }
        table?.widths = widths.map { $0 / room }
    }

    /// The same table with other words in it.
    func filled(_ cells: [[String]]) -> Thing {
        var new = self
        new.table?.cells = cells
        new.share()
        new.arrange()
        return new
    }

    private func cellText(_ row: Int, _ column: Int, _ dark: Bool = false) -> NSAttributedString {
        let style = NSMutableParagraphStyle(), words = table?.words(row, column) ?? ""
        style.alignment = cellSide(words)
        return NSAttributedString(string: words, attributes: [.font: cellFont(row), .foregroundColor: ink(dark), .paragraphStyle: style])
    }

    func cellSide(_ words: String) -> NSTextAlignment { (words.unicodeScalars.first(where: \.properties.isAlphabetic).map(Letters.backwards) ?? (table?.right == true)) ? .right : .left }
    func cellFont(_ row: Int, _ zoom: Double = 1) -> UIFont { .systemFont(ofSize: letters * zoom, weight: table?.head == true && row == 0 ? .semibold : .regular) }

    /// Each row gets as high as its words need, and never lower than it was.
    /// - Parameter only: the one row whose words have changed, so that typing stays quick in a large table.
    mutating func arrange(_ only: Int? = nil) {
        guard var table else { return }
        table.turn()
        let squared = table.heights.allSatisfy { abs(($0 * box.height).remainder(dividingBy: Self.paper)) < 0.01 }
        var highs = (0..<table.rows).map { row -> Double in
            let now = max(table.heights[row] * box.height, letters * 2)
            if let only, only != row { return now }
            return (0..<table.columns).map { column in
                let room = max(table.widths[column] * box.width - 2 * gap, 1)
                return ceil(cellText(row, column).boundingRect(with: CGSize(width: room, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height) + 2 * gap
            }.reduce(now) { max($0, $1) }
        }
        if squared { highs = highs.map(Self.whole) }
        box.size.height = highs.reduce(0, +)
        table.heights = highs.map { $0 / box.height }
        (self.table, words) = (table, table.words)
    }

    /// How large the squares of the paper are.
    private static let paper = 20.0
    private static func whole(_ high: Double) -> Double { ((high - 0.5) / paper).rounded(.up) * paper }

    /// Rows that are whole squares of the paper, so that one can go on writing in it by hand. They stay so from then on.
    mutating func square() {
        guard var table else { return }
        let highs = table.heights.map { Self.whole($0 * box.height) }
        box.size.height = highs.reduce(0, +)
        table.heights = highs.map { $0 / box.height }
        self.table = table
    }

    /// Where a cell is. They are counted row by row.
    func cell(_ index: Int) -> CGRect {
        guard let table, table.columns > 0 else { return box }
        let row = min(index / table.columns, table.rows - 1), column = index % table.columns
        let before = table.widths.prefix(column).reduce(0, +) * box.width, wide = table.widths[column] * box.width
        return CGRect(x: table.right ? box.maxX - before - wide : box.minX + before, y: box.minY + table.heights.prefix(row).reduce(0, +) * box.height, width: wide, height: table.heights[row] * box.height)
    }

    /// Where its words may stand.
    func cellRoom(_ index: Int) -> CGRect { cell(index).insetBy(dx: gap, dy: gap) }

    func cell(at point: CGPoint) -> Int {
        guard let table else { return 0 }
        return (0..<table.rows * table.columns).first { cell($0).contains(point) } ?? 0
    }

    /// Another row at its end.
    mutating func addRow() {
        guard var table else { return }
        let last = (table.heights.last ?? 1) * box.height, highs = table.heights.map { $0 * box.height } + [last]
        table.cells.append(Array(repeating: "", count: table.columns))
        box.size.height += last
        table.heights = highs.map { $0 / box.height }
        self.table = table
        arrange()
    }

    /// Another column at its end. The table stays as wide as it is.
    mutating func addColumn() {
        guard var table else { return }
        let part = 1 / Double(table.columns + 1)
        table.widths = table.widths.map { $0 * (1 - part) } + [part]
        for row in table.cells.indices { table.cells[row].append("") }
        self.table = table
        arrange()
    }

    /// - Parameter open: the cell that is being written in, whose words the writing shows.
    func grid(in context: CGContext, dark: Bool, open: Int?) {
        guard let table else { return }
        context.saveGState()
        defer { context.restoreGState() }
        let color = ink(dark), lines = CGMutablePath(), thin = max(letters / 18, 0.6)
        if table.head {
            context.setFillColor(color.withAlphaComponent(0.08).cgColor)
            context.fill(CGRect(x: box.minX, y: box.minY, width: box.width, height: table.heights[0] * box.height))
        }
        lines.addRect(box)
        var x = table.right ? box.maxX : box.minX, y = box.minY
        for wide in table.widths.dropLast() {
            x += (table.right ? -1 : 1) * wide * box.width
            lines.move(to: CGPoint(x: x, y: box.minY))
            lines.addLine(to: CGPoint(x: x, y: box.maxY))
        }
        for high in table.heights.dropLast() {
            y += high * box.height
            lines.move(to: CGPoint(x: box.minX, y: y))
            lines.addLine(to: CGPoint(x: box.maxX, y: y))
        }
        context.addPath(lines)
        context.setStrokeColor(color.withAlphaComponent(0.55).cgColor)
        context.setLineWidth(thin)
        context.strokePath()
        UIGraphicsPushContext(context)
        for index in 0..<table.rows * table.columns where index != open {
            let text = cellText(index / table.columns, index % table.columns, dark), room = cellRoom(index)
            guard text.length > 0 else { continue }
            let high = text.boundingRect(with: CGSize(width: room.width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
            text.draw(with: CGRect(x: room.minX, y: room.midY - high / 2, width: room.width, height: high + 1), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
        UIGraphicsPopContext()
    }
}
