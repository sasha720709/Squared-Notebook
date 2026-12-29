import CoreGraphics
import Foundation

/// A table: its rows grow with their text.
struct Table {
    private struct Cell {
        let node: Node
        let row: Int, column: Int, rows: Int, columns: Int
        var looks: [Node] = []
        var tint: Hue?, bold: Bool?
    }

    private let scope: Scope, back: Bool
    private var widths: [Double] = [], heights: [Double] = [], cells: [Cell] = []
    private let ground: Node?

    init(_ table: Node, wide: Double, scope: Scope, styles: Node?) {
        self.scope = scope
        let about = table["tblPr"], rows = table.all("tr")
        back = about?.flag("rtl") ?? false
        widths = (table["tblGrid"]?.all("gridCol") ?? []).map { max(($0.number("w") ?? 0) / 12_700, 1) }
        heights = rows.map { max(($0.number("h") ?? 0) / 12_700, 1) }
        let id = about?["tableStyleId"]?.text ?? "", style = styles?.all("tblStyle").first { $0.string("styleId") == id } ?? Self.usual[id]
        ground = style?["tblBg"]
        func on(_ key: String) -> Bool { about?.flag(key) ?? false }
        for (row, node) in rows.enumerated() {
            for (column, cell) in node.all("tc").enumerated() where column < widths.count {
                if cell.flag("hMerge") == true || cell.flag("vMerge") == true { continue }
                var new = Cell(node: cell, row: row, column: column, rows: min(max(cell.whole("rowSpan") ?? 1, 1), rows.count - row), columns: min(max(cell.whole("gridSpan") ?? 1, 1), widths.count - column))
                // The closest first.
                var names: [String] = []
                if on("firstRow"), row == 0 { names.append("firstRow") }
                if on("lastRow"), row == rows.count - 1 { names.append("lastRow") }
                if on("firstCol"), column == 0 { names.append("firstCol") }
                if on("lastCol"), column + new.columns == widths.count { names.append("lastCol") }
                let plain = names.isEmpty || !names.contains { $0.hasSuffix("Row") }
                if plain, on("bandRow") { names.append((row - (on("firstRow") ? 1 : 0)) % 2 == 0 ? "band1H" : "band2H") }
                if plain, on("bandCol") { names.append((column - (on("firstCol") ? 1 : 0)) % 2 == 0 ? "band1V" : "band2V") }
                new.looks = (names + ["wholeTbl"]).compactMap { style?[$0] }
                let texts = new.looks.compactMap { $0["tcTxStyle"] }
                new.tint = texts.lazy.compactMap { scope.hue($0) }.first
                new.bold = texts.lazy.compactMap { $0.string("b") }.first.map { $0 == "on" || $0 == "1" }
                cells.append(new)
            }
        }
    }

    private func words(_ cell: Cell, _ slides: Slides) -> Words? {
        guard let body = cell.node["txBody"] else { return nil }
        let base = [slides.usualText, body["lstStyle"]].compactMap { $0 }
        return Words(body, styles: base, scope: scope, tint: cell.tint, bold: cell.bold)
    }

    private func margins(_ cell: Cell) -> (left: Double, right: Double, top: Double, low: Double) {
        let about = cell.node["tcPr"]
        return ((about?.number("marL") ?? 91_440) / 12_700, (about?.number("marR") ?? 91_440) / 12_700, (about?.number("marT") ?? 45_720) / 12_700, (about?.number("marB") ?? 45_720) / 12_700)
    }

    func draw(_ slides: Slides) {
        var heights = heights, laid: [(Words.Laid, Bool)?] = []
        for cell in cells {
            let wide = widths[cell.column..<(cell.column + cell.columns)].reduce(0, +), edge = margins(cell), way = cell.node["tcPr"]?.string("vert") ?? "horz"
            guard let words = words(cell, slides) else {
                laid.append(nil)
                continue
            }
            let turned = way != "horz", tall = heights[cell.row..<(cell.row + cell.rows)].reduce(0, +)
            let text = words.lay(max((turned ? tall - edge.top - edge.low : wide - edge.left - edge.right), 4))
            laid.append((text, words.isEmpty))
            let need = (turned ? text.wide : text.high) + edge.top + edge.low
            // A cell over several rows makes the last of them higher.
            if need > tall { heights[cell.row + cell.rows - 1] += need - tall }
        }
        let whole = widths.reduce(0, +)
        func place(_ cell: Cell) -> CGRect {
            let x = widths[..<cell.column].reduce(0, +), wide = widths[cell.column..<(cell.column + cell.columns)].reduce(0, +)
            return CGRect(x: back ? whole - x - wide : x, y: heights[..<cell.row].reduce(0, +), width: wide, height: heights[cell.row..<(cell.row + cell.rows)].reduce(0, +))
        }
        if let paint = scope.paint(in: ground?["fill"]) ?? scope.paint(reference: ground?["fillRef"]) {
            let all = CGRect(x: 0, y: 0, width: whole, height: heights.reduce(0, +))
            slides.fill(CGPath(rect: all, transform: nil), paint, all)
        }
        for cell in cells {
            let styles = cell.looks.compactMap { $0["tcStyle"] }
            let paint = scope.paint(in: cell.node["tcPr"]) ?? styles.lazy.compactMap { scope.paint(in: $0["fill"]) ?? scope.paint(reference: $0["fillRef"]) }.first
            let rect = place(cell)
            if let paint { slides.fill(CGPath(rect: rect, transform: nil), paint, rect) }
        }
        for cell in cells {
            let rect = place(cell), about = cell.node["tcPr"], borders = cell.looks.map { $0.at("tcStyle", "tcBdr") }
            func side(_ own: String, _ outer: String, _ inner: String, _ edge: Bool, _ from: CGPoint, _ to: CGPoint) {
                var line = about?[own].map { Stroke([$0], reference: nil, in: scope) }
                if line == nil {
                    for (look, border) in zip(cell.looks, borders) {
                        // Inside a part of the table its inner lines count, at its edge the outer ones.
                        let across = ["firstRow", "lastRow", "band1H", "band2H"].contains(look.name) && (own == "lnT" || own == "lnB"), along = ["firstCol", "lastCol", "band1V", "band2V"].contains(look.name) && (own == "lnL" || own == "lnR")
                        guard let node = border?[edge || across || along ? outer : inner] else { continue }
                        line = Stroke([node["ln"]], reference: node["lnRef"], in: scope)
                        break
                    }
                }
                guard let line = line ?? nil else { return }
                let path = CGMutablePath()
                path.move(to: from)
                path.addLine(to: to)
                slides.stroke(path, line, rect)
            }
            let a = CGPoint(x: rect.minX, y: rect.minY), b = CGPoint(x: rect.maxX, y: rect.minY), c = CGPoint(x: rect.minX, y: rect.maxY), d = CGPoint(x: rect.maxX, y: rect.maxY)
            let first = cell.column == 0, last = cell.column + cell.columns == widths.count
            side(back ? "lnR" : "lnL", "left", "insideV", first, back ? b : a, back ? d : c)
            side(back ? "lnL" : "lnR", "right", "insideV", last, back ? a : b, back ? c : d)
            side("lnT", "top", "insideH", cell.row == 0, a, b)
            side("lnB", "bottom", "insideH", cell.row + cell.rows == heights.count, c, d)
            if about?["lnTlToBr"] != nil { side("lnTlToBr", "tl2br", "tl2br", false, a, d) }
            if about?["lnBlToTr"] != nil { side("lnBlToTr", "tr2bl", "tr2bl", false, c, b) }
        }
        for (cell, text) in zip(cells, laid) {
            guard let (text, empty) = text, !empty else { continue }
            let rect = place(cell), edge = margins(cell), about = cell.node["tcPr"], way = about?.string("vert") ?? "horz"
            var area = CGRect(x: rect.minX + edge.left, y: rect.minY + edge.top, width: rect.width - edge.left - edge.right, height: rect.height - edge.top - edge.low)
            slides.context.saveGState()
            if way != "horz" {
                slides.context.translateBy(x: area.midX, y: area.midY)
                slides.context.rotate(by: way == "vert270" ? -.pi / 2 : .pi / 2)
                area = CGRect(x: -area.height / 2, y: -area.width / 2, width: area.height, height: area.width)
            }
            let spare = area.height - text.high, down = about?.string("anchor") == "ctr" ? spare / 2 : about?.string("anchor") == "b" ? spare : 0
            Words.draw(text, at: CGPoint(x: area.minX, y: area.minY + down), in: slides.context)
            slides.context.restoreGState()
        }
    }

    /// The styles that files name without bringing them along: the usual one, in the colours of
    /// the theme, and the plain grid.
    private static let usual: [String: Node] = {
        func hue(_ name: String, _ tint: Int? = nil) -> Node { Node("solidFill", [:], [Node("schemeClr", ["val": name], tint.map { [Node("tint", ["val": String($0)])] } ?? [])]) }
        func edge(_ side: String, _ width: Int, _ name: String) -> Node { Node(side, [:], [Node("ln", ["w": String(width)], [hue(name)])]) }
        func look(_ name: String, fill: Node?, text: String, bold: Bool = false, _ edges: [Node]) -> Node {
            Node(name, [:], [
                Node("tcTxStyle", bold ? ["b": "on"] : [:], [Node("schemeClr", ["val": text])]),
                Node("tcStyle", [:], [Node("tcBdr", [:], edges)] + (fill.map { [Node("fill", [:], [$0])] } ?? [])),
            ])
        }
        var all: [String: Node] = [:]
        let sides = ["left", "right", "top", "bottom", "insideH", "insideV"]
        for (id, name) in [("{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}", "accent1"), ("{21E4AEA4-8DFA-4A89-87EB-49C32662AFE0}", "accent2"), ("{F5AB1C69-6EDB-4FF4-983F-18BD219EF322}", "accent3"),
                           ("{00A15C55-8517-42AA-B614-E9B94910E393}", "accent4"), ("{7DF18680-E054-41AD-8BC1-D1AEF772440D}", "accent5"), ("{93296810-A885-4BE3-A3E7-6D5BEEA58F35}", "accent6"), ("{073A0DAA-6AF3-43AB-8588-CEC1D06C72B9}", "dk1")] {
            all[id] = Node("tblStyle", [:], [
                look("wholeTbl", fill: hue(name, 20_000), text: "dk1", sides.map { edge($0, 12_700, "lt1") }),
                Node("band1H", [:], [Node("tcStyle", [:], [Node("fill", [:], [hue(name, 40_000)])])]),
                look("firstRow", fill: hue(name), text: "lt1", bold: true, [edge("bottom", 38_100, "lt1")]),
                look("lastRow", fill: hue(name), text: "lt1", bold: true, [edge("top", 38_100, "lt1")]),
                look("firstCol", fill: hue(name), text: "lt1", bold: true, []), look("lastCol", fill: hue(name), text: "lt1", bold: true, []),
            ])
        }
        all["{5940675A-B579-460E-94D1-54222C63F5DA}"] = Node("tblStyle", [:], [look("wholeTbl", fill: nil, text: "tx1", sides.map { edge($0, 12_700, "tx1") })])
        return all
    }()
}
