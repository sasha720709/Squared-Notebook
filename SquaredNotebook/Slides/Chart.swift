import CoreGraphics
import CoreText
import Foundation

/// A chart, drawn from the numbers that PowerPoint left in the file. Columns, bars, lines,
/// areas, points and pies.
struct Chart {
    private struct Series {
        var name = "", names: [String] = [], values: [Double?] = [], xs: [Double?] = []
        var kind = "", node: Node, index = 0
        var hue = Hue.black, second = false
    }

    private let size: CGSize, scope: Scope, top: Node, plot: Node?
    private var all: [Series] = []

    init(_ top: Node, size: CGSize, scope: Scope) {
        (self.top, self.size, self.scope) = (top, size, scope)
        plot = top.at("chart", "plotArea")
        // The second axis is the one of a later kind that stands on the right.
        let right = Set((plot?.all("valAx") ?? []).filter { $0["crosses"]?.value == "max" }.compactMap { $0["axId"]?.value })
        for group in plot?.kids ?? [] where group.name.hasSuffix("Chart") {
            let second = group.all("axId").contains { right.contains($0.value ?? "") }
            for node in group.all("ser") {
                var one = Series(kind: group.name.replacingOccurrences(of: "3D", with: ""), node: node, index: node["idx"]?.whole("val") ?? all.count)
                one.name = node["tx"].map { Self.texts($0).first ?? $0["v"]?.text ?? "" } ?? ""
                one.names = node["cat"].map(Self.texts) ?? []
                one.values = Self.numbers(node["val"] ?? node["yVal"])
                one.xs = Self.numbers(node["xVal"])
                one.second = second
                let about = node["spPr"], line = one.kind == "lineChart" || one.kind == "scatterChart" || one.kind == "radarChart"
                one.hue = (line ? scope.paint(in: about?["ln"])?.hue ?? scope.paint(in: node.at("marker", "spPr"))?.hue : scope.paint(in: about)?.hue) ?? color(one.index)
                all.append(one)
            }
        }
    }

    private func color(_ index: Int) -> Hue {
        let base = scope.scheme("accent\(index % 6 + 1)")
        return index < 6 ? base : base.mixed(index / 6 % 2 == 1 ? .black : .white, 0.3)
    }

    private static func points(_ node: Node?) -> [(Int, String)] {
        guard let cache = node.flatMap({ $0.deep("strCache") ?? $0.deep("numCache") ?? $0.deep("strLit") ?? $0.deep("numLit") ?? $0.deep("lvl") }) else { return [] }
        return cache.all("pt").compactMap { point in point.whole("idx").map { ($0, point["v"]?.text ?? "") } }.filter { (0..<20_000).contains($0.0) }
    }
    private static func texts(_ node: Node) -> [String] {
        let all = points(node)
        var out = [String](repeating: "", count: (all.map(\.0).max() ?? -1) + 1)
        for (index, text) in all { out[index] = text }
        return out
    }
    private static func numbers(_ node: Node?) -> [Double?] {
        let all = points(node)
        var out = [Double?](repeating: nil, count: (all.map(\.0).max() ?? -1) + 1)
        for (index, text) in all { out[index] = Double(text).flatMap { abs($0) < 1e200 ? $0 : nil } }
        return out
    }

    // MARK: Drawing

    private func write(_ text: String, _ size: Double, _ hue: Hue, bold: Bool = false) -> (line: CTLine, wide: Double) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): Letters.font(scope.theme.minor.latin, size, bold: bold), NSAttributedString.Key(kCTForegroundColorAttributeName as String): hue.cg,
        ]))
        return (line, CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    func draw(_ slides: Slides) {
        let context = slides.context, whole = CGRect(origin: .zero, size: size), chart = top["chart"]
        slides.fill(CGPath(rect: whole, transform: nil), scope.paint(in: top["spPr"]) ?? .none, whole)
        if let line = top["spPr"]?["ln"].flatMap({ Border([$0], reference: nil, in: scope) }) { slides.stroke(CGPath(rect: whole, transform: nil), line, whole) }
        let about = top.at("txPr")?.deep("defRPr"), letters = min(max((about?.number("sz") ?? 1000) / 100, 6), 40), hue = scope.paint(in: about)?.hue ?? scope.scheme("tx1").mixed(.white, 0.25)
        var area = whole.insetBy(dx: min(10, size.width * 0.03), dy: min(10, size.height * 0.03))

        // The title.
        if let title = chart?["title"], chart?["autoTitleDeleted"]?.value != "1" {
            let own = title.at("tx", "rich"), text = own.map { $0.all("p").map { $0.all("r").map { $0["t"]?.text ?? "" }.joined() }.joined(separator: " ") } ?? (all.count == 1 ? all[0].name : "")
            let style = own?.deep("rPr") ?? own?.deep("defRPr") ?? title.at("txPr")?.deep("defRPr"), points = (style?.number("sz") ?? own?.deep("defRPr")?.number("sz") ?? letters * 120) / 100
            if !text.isEmpty {
                let line = write(text, points, scope.paint(in: style)?.hue ?? hue, bold: style?.flag("b") ?? own?.deep("defRPr")?.flag("b") ?? false)
                Box.line(line.line, context, CGPoint(x: size.width / 2 - line.wide / 2, y: area.minY + points))
                area = CGRect(x: area.minX, y: area.minY + points * 1.6, width: area.width, height: max(area.height - points * 1.6, 10))
            }
        }
        let round = all.first.map { $0.kind == "pieChart" || $0.kind == "doughnutChart" || $0.kind == "ofPieChart" } ?? false

        // What the colours mean.
        if let legend = chart?["legend"], !all.isEmpty {
            let hidden = Set(legend.all("legendEntry").filter { $0["delete"]?.value != "0" }.compactMap { $0["idx"]?.whole("val") })
            let entries: [(String, Hue)] = round ? all[0].names.enumerated().map { ($1, slice(all[0], $0)) } : all.map { ($0.name, $0.hue) }
            let lines = entries.enumerated().filter { !hidden.contains($0.offset) }.prefix(40).map { (write($1.0, letters, hue), $1.1) }, box = letters * 0.7
            let place = legend["legendPos"]?.value ?? "r"
            func entry(_ line: ((line: CTLine, wide: Double), Hue), _ x: Double, _ y: Double) {
                context.setFillColor(line.1.cg)
                context.fill(CGRect(x: x, y: y - box, width: box, height: box))
                Box.line(line.0.line, context, CGPoint(x: x + box * 1.6, y: y))
            }
            if place == "b" || place == "t" {
                var rows: [[((line: CTLine, wide: Double), Hue)]] = [[]], wide = 0.0
                for line in lines {
                    let need = line.0.wide + box * 3.4
                    if wide + need > area.width, wide > 0 { (rows, wide) = (rows + [[]], 0) }
                    rows[rows.count - 1].append(line)
                    wide += need
                }
                let high = Double(rows.count) * letters * 1.5
                for (index, row) in rows.enumerated() {
                    var x = area.midX - row.reduce(0) { $0 + $1.0.wide + box * 3.4 } / 2
                    for line in row {
                        entry(line, x, (place == "b" ? area.maxY - high : area.minY) + letters * (1.1 + 1.5 * Double(index)))
                        x += line.0.wide + box * 3.4
                    }
                }
                area = CGRect(x: area.minX, y: place == "t" ? area.minY + high + 4 : area.minY, width: area.width, height: max(area.height - high - 6, 10))
            } else {
                let wide = min((lines.map(\.0.wide).max() ?? 0) + box * 2.4, area.width * 0.45), high = Double(lines.count) * letters * 1.5, x = place == "l" ? area.minX : area.maxX - wide
                for (index, line) in lines.enumerated() { entry(line, x, area.midY - high / 2 + letters * (1.1 + 1.5 * Double(index))) }
                area = CGRect(x: place == "l" ? area.minX + wide + 8 : area.minX, y: area.minY, width: max(area.width - wide - 10, 10), height: area.height)
            }
        }
        guard area.width > 12, area.height > 12, !all.isEmpty else { return }
        if round { pie(slides, area, letters, hue) } else { graph(slides, area, letters, hue) }
    }

    // MARK: Pies

    private func slice(_ one: Series, _ index: Int) -> Hue {
        one.node.all("dPt").first { $0["idx"]?.whole("val") == index }.flatMap { scope.paint(in: $0["spPr"])?.hue } ?? (one.values.count == 1 ? one.hue : color(index))
    }

    private func pie(_ slides: Slides, _ area: CGRect, _ letters: Double, _ hue: Hue) {
        let context = slides.context, hole = plot?["doughnutChart"].map { min(max(($0["holeSize"]?.number("val") ?? 50) / 100, 0), 0.9) } ?? 0
        let middle = CGPoint(x: area.midX, y: area.midY), reach = min(area.width, area.height) / 2 * 0.94, rings = hole > 0 ? all : [all[0]]
        let start = ((plot?["pieChart"] ?? plot?["doughnutChart"])?["firstSliceAng"]?.number("val") ?? 0) * .pi / 180 - .pi / 2
        for (ring, one) in rings.enumerated() {
            let sum = one.values.reduce(0) { $0 + abs($1 ?? 0) }, deep = reach * (1 - hole) / Double(rings.count), inner = reach * hole + deep * Double(ring), outer = inner + deep
            guard sum > 0 else { continue }
            var angle = start
            let labels = one.node["dLbls"] ?? plot?.kids.first { $0.name.hasSuffix("Chart") }?["dLbls"]
            for (index, value) in one.values.enumerated() {
                let part = abs(value ?? 0) / sum, sweep = part * 2 * .pi, path = CGMutablePath()
                path.addArc(center: middle, radius: outer, startAngle: angle, endAngle: angle + sweep, clockwise: false)
                if inner > 0 { path.addArc(center: middle, radius: inner, startAngle: angle + sweep, endAngle: angle, clockwise: true) } else { path.addLine(to: middle) }
                path.closeSubpath()
                context.setFillColor(slice(one, index).cg)
                context.addPath(path)
                context.fillPath()
                context.setStrokeColor(Hue.white.cg)
                context.setLineWidth(1)
                context.addPath(path)
                context.strokePath()
                if part > 0.02, let text = label(labels, one, index, part) {
                    let line = write(text, letters, scope.paint(in: labels?["txPr"]?.deep("defRPr"))?.hue ?? hue), far = inner + (outer - inner) * (inner > 0 ? 0.5 : 0.66), half = angle + sweep / 2
                    Box.line(line.line, context, CGPoint(x: middle.x + cos(half) * far - line.wide / 2, y: middle.y + sin(half) * far + letters * 0.35))
                }
                angle += sweep
            }
        }
    }

    private func label(_ labels: Node?, _ one: Series, _ index: Int, _ part: Double?) -> String? {
        guard let labels, labels["delete"]?.value != "1" else { return nil }
        func on(_ key: String) -> Bool { labels[key]?.value == "1" }
        var parts: [String] = []
        if on("showSerName") { parts.append(one.name) }
        if on("showCatName"), one.names.indices.contains(index) { parts.append(one.names[index]) }
        if on("showVal"), let value = one.values[index] { parts.append(Self.text(value, labels["numFmt"]?.string("formatCode") ?? one.node["val"]?.deep("formatCode")?.text)) }
        if on("showPercent"), let part { parts.append("\(Int((part * 100).rounded()))%") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private static func text(_ value: Double, _ format: String?) -> String {
        let format = format?.components(separatedBy: ";").first ?? "General", percent = format.contains("%")
        var places = format.firstIndex(of: ".").map { format[format.index(after: $0)...].prefix { $0 == "0" || $0 == "#" }.count }
        if places == nil, format == "General" || format.isEmpty { places = nil } else if places == nil { places = 0 }
        let shown = percent ? value * 100 : value
        let number = NumberFormatter()
        number.locale = Locale(identifier: "en_US")
        number.usesGroupingSeparator = format.contains(",")
        number.numberStyle = .decimal
        number.maximumFractionDigits = places ?? 6
        number.minimumFractionDigits = places ?? 0
        let front = format.contains("$") ? "$" : format.contains("€") ? "€" : format.contains("₪") ? "₪" : ""
        return front + (number.string(from: NSNumber(value: shown)) ?? "") + (percent ? "%" : "")
    }

    // MARK: Everything with two axes

    private struct Scale {
        var low = 0.0, high = 1.0, step = 0.2

        init(_ values: [Double], _ axis: Node?, close: Bool) {
            let least = values.min() ?? 0, most = values.max() ?? 1, node = axis?["scaling"]
            // Zero is part of it, unless the values lie far from it and close together.
            let near = close && least > 0 && (most - least) < most / 6
            low = node?["min"]?.number("val") ?? (near ? least - (most - least) / 2 : min(least, 0))
            high = node?["max"]?.number("val") ?? max(most, near ? most : 0)
            if high <= low { high = low + max(abs(low) / 10, 1) }
            let raw = (high - low) / 6, power = pow(10, floor(log10(raw))), part = raw / power
            step = axis?["majorUnit"]?.number("val") ?? (part <= 1 ? 1 : part <= 2 ? 2 : part <= 5 ? 5 : 10) * power
            if step <= 0 || (high - low) / step > 60 { step = (high - low) / 5 }
            if node?["max"] == nil { high = (high / step + (high > 0 && (high / step).rounded(.up) - high / step < 0.05 ? 0.5 : 0)).rounded(.up) * step }
            if node?["min"] == nil { low = (low / step).rounded(.down) * step }
        }

        func part(_ value: Double) -> Double { (value - low) / (high - low) }
        var marks: [Double] {
            let count = (high - low) / step + 0.001
            return (0...(count > 0 ? Int(min(count, 80)) : 0)).map { low + Double($0) * step }
        }
    }

    private func graph(_ slides: Slides, _ full: CGRect, _ letters: Double, _ hue: Hue) {
        let context = slides.context, bars = plot?["barChart"] ?? plot?["bar3DChart"], lying = bars?["barDir"]?.value == "bar"
        let points = all.allSatisfy { $0.kind == "scatterChart" || $0.kind == "bubbleChart" }
        let axes = plot?.all("valAx") ?? [], count = max(all.map(\.values.count).max() ?? 0, 1), names = all.first { !$0.names.isEmpty }?.names ?? []
        func grouping(_ kind: String) -> String { (plot?[kind] ?? plot?[kind.replacingOccurrences(of: "Chart", with: "3DChart")])?["grouping"]?.value ?? "" }

        // Where each value begins and ends, one on top of the other if that is how it is.
        var spans = all.map { $0.values.map { value in value.map { (0.0, $0) } } }
        for kind in Set(all.map(\.kind)) {
            let way = grouping(kind)
            guard way == "stacked" || way == "percentStacked" else { continue }
            for index in 0..<count {
                let mine = all.indices.filter { all[$0].kind == kind && all[$0].values.indices.contains(index) }
                let sum = way == "percentStacked" ? max(mine.reduce(0) { $0 + abs(all[$1].values[index] ?? 0) }, 1e-9) : 1
                var (up, down) = (0.0, 0.0)
                for one in mine {
                    guard let value = all[one].values[index].map({ $0 / sum }) else { continue }
                    if value >= 0 { (spans[one][index], up) = ((up, up + value), up + value) } else { (spans[one][index], down) = ((down, down + value), down + value) }
                }
            }
        }
        func values(_ second: Bool) -> [Double] { zip(all, spans).filter { $0.0.second == second }.flatMap { $0.1.compactMap { $0?.1 } } }
        let main = axes.first { $0["crosses"]?.value != "max" && (!points || ["l", "r"].contains($0["axPos"]?.value ?? "")) } ?? axes.last, other = axes.first { $0["crosses"]?.value == "max" }
        let close = all.allSatisfy { $0.kind == "lineChart" || $0.kind == "scatterChart" }
        let scale = Scale(values(false).isEmpty ? values(true) : values(false), main, close: close), scale2 = Scale(values(true), other, close: close)
        let across = axes.first { ["b", "t"].contains($0["axPos"]?.value ?? "") }, wide = points ? Scale(all.flatMap { $0.xs.compactMap { $0 } }, across, close: true) : nil
        let format = main?["numFmt"]?.string("formatCode"), percent = all.contains { grouping($0.kind) == "percentStacked" }
        func mark(_ value: Double, _ format: String?) -> String { Self.text((value * 1e9).rounded() / 1e9, percent && format == nil ? "0%" : format) }
        func gone(_ axis: Node?) -> Bool { axis?["delete"]?.value == "1" || axis?["tickLblPos"]?.value == "none" }

        // Room for what stands beside the axes.
        let numbers = scale.marks.map { write(mark($0, format), letters, hue) }, titles = names.map { write($0, letters, hue) }
        let names1 = plot?["catAx"] ?? plot?["dateAx"], widest = numbers.map(\.wide).max() ?? 0
        var area = full.insetBy(dx: 2, dy: letters * 0.5)
        let side = lying ? (gone(names1) ? 0 : min((titles.map(\.wide).max() ?? 0) + 8, full.width * 0.4)) : gone(main) ? 0 : widest + 8
        area = CGRect(x: area.minX + side, y: area.minY, width: max(area.width - side - (scale2.high > 1 || other != nil ? widest + 8 : 4), 10), height: area.height)
        for axis in [main, across, names1].compactMap({ $0 }) {
            guard let title = axis["title"], let text = title.at("tx", "rich")?.all("p").map({ $0.all("r").map { $0["t"]?.text ?? "" }.joined() }).joined(separator: " "), !text.isEmpty else { continue }
            let line = write(text, letters, hue), upright = ["l", "r"].contains(axis["axPos"]?.value ?? "")
            if upright {
                context.saveGState()
                context.translateBy(x: full.minX + letters * 0.9, y: area.midY + line.wide / 2)
                context.rotate(by: -.pi / 2)
                Box.line(line.line, context, .zero)
                context.restoreGState()
                area = CGRect(x: area.minX + letters * 1.4, y: area.minY, width: max(area.width - letters * 1.4, 10), height: area.height)
            } else {
                Box.line(line.line, context, CGPoint(x: area.midX - line.wide / 2, y: full.maxY - letters * 0.3))
                area.size.height = max(area.height - letters * 1.5, 10)
            }
        }
        let low = (lying ? gone(main) : gone(names1 ?? across)) ? 0 : letters * 1.6
        area.size.height = max(area.height - low, 10)

        func height(_ value: Double, _ second: Bool = false) -> Double { let part = min(max((second ? scale2 : scale).part(value), 0), 1); return lying ? area.minX + part * area.width : area.maxY - part * area.height }
        let pale = scope.scheme("tx1").mixed(scope.scheme("bg1"), 0.82)
        func rule(_ from: CGPoint, _ to: CGPoint, _ hue: Hue, _ width: Double = 0.75) {
            context.setStrokeColor(hue.cg)
            context.setLineWidth(width)
            context.move(to: from)
            context.addLine(to: to)
            context.strokePath()
        }
        for (value, text) in zip(scale.marks, numbers) {
            let at = height(value)
            if main?["majorGridlines"] != nil { lying ? rule(CGPoint(x: at, y: area.minY), CGPoint(x: at, y: area.maxY), pale) : rule(CGPoint(x: area.minX, y: at), CGPoint(x: area.maxX, y: at), pale) }
            if !gone(main) { Box.line(text.line, context, lying ? CGPoint(x: at - text.wide / 2, y: area.maxY + letters * 1.3) : CGPoint(x: area.minX - text.wide - 5, y: at + letters * 0.35)) }
        }
        if let other, !gone(other), all.contains(where: \.second) {
            for value in scale2.marks { Box.line(write(mark(value, other["numFmt"]?.string("formatCode")), letters, hue).line, context, CGPoint(x: area.maxX + 5, y: height(value, true) + letters * 0.35)) }
        }
        let turned = names1?["scaling"]?["orientation"]?.value == "maxMin"
        let step = (lying ? area.height : area.width) / Double(count)
        /// The middle of a place along the axis with the names.
        func along(_ index: Int) -> Double { lying ? (turned ? area.minY + step * (Double(index) + 0.5) : area.maxY - step * (Double(index) + 0.5)) : turned ? area.maxX - step * (Double(index) + 0.5) : area.minX + step * (Double(index) + 0.5) }
        if let wide {
            for value in wide.marks {
                let x = area.minX + wide.part(value) * area.width, text = write(Self.text((value * 1e9).rounded() / 1e9, across?["numFmt"]?.string("formatCode")), letters, hue)
                if across?["majorGridlines"] != nil { rule(CGPoint(x: x, y: area.minY), CGPoint(x: x, y: area.maxY), pale) }
                if !gone(across) { Box.line(text.line, context, CGPoint(x: x - text.wide / 2, y: area.maxY + letters * 1.3)) }
            }
        } else if !gone(names1) {
            // Not all of them if they would run into each other.
            let every = lying ? max(Int((letters * 1.2 / step).rounded(.up)), 1) : max(Int(((titles.map(\.wide).max() ?? 0) * 0.8 / step).rounded(.up)), 1)
            for (index, text) in titles.enumerated() where index % every == 0 && index < count {
                let line = text.wide > side && lying ? CTLineCreateTruncatedLine(text.line, side, .end, nil) ?? text.line : text.line
                Box.line(line, context, lying ? CGPoint(x: area.minX - min(text.wide, side) - 5, y: along(index) + letters * 0.35) : CGPoint(x: along(index) - text.wide / 2, y: area.maxY + letters * 1.3))
            }
        }

        // The values: areas behind, lines and points in front.
        context.saveGState()
        let columns = all.indices.filter { all[$0].kind == "barChart" }, piled = grouping("barChart").contains("tacked"), gap = (bars?["gapWidth"]?.number("val") ?? 150) / 100, over = (bars?["overlap"]?.number("val") ?? 0) / 100
        let places = piled ? 1 : Double(max(columns.count, 1)), thick = step / (places - (places - 1) * over + gap)
        for (one, series) in all.enumerated() where series.kind == "areaChart" {
            let path = CGMutablePath(), seen = spans[one].enumerated().compactMap { index, span in span.map { (index, $0) } }
            guard let first = seen.first else { continue }
            func x(_ index: Int) -> Double { count > 1 ? area.minX + area.width * Double(index) / Double(count - 1) : area.midX }
            path.move(to: CGPoint(x: x(first.0), y: height(first.1.0)))
            for (index, span) in seen { path.addLine(to: CGPoint(x: x(index), y: height(span.1))) }
            for (index, span) in seen.reversed() { path.addLine(to: CGPoint(x: x(index), y: height(span.0))) }
            path.closeSubpath()
            context.setFillColor(series.hue.cg)
            context.addPath(path)
            context.fillPath()
        }
        for (order, one) in columns.enumerated() {
            let labels = all[one].node["dLbls"] ?? bars?["dLbls"]
            for (index, span) in spans[one].enumerated() {
                guard let span else { continue }
                let a = height(max(span.0, scale.low), all[one].second), b = height(span.1, all[one].second), shift = piled ? 0 : (Double(order) - (places - 1) / 2) * thick * (1 - over)
                let at = along(index) + (lying && !turned ? -shift : shift) - thick / 2
                let rect = lying ? CGRect(x: min(a, b), y: at, width: abs(b - a), height: thick) : CGRect(x: at, y: min(a, b), width: thick, height: abs(b - a))
                let own = all[one].node.all("dPt").first { $0["idx"]?.whole("val") == index }, paint = scope.paint(in: own?["spPr"]) ?? scope.paint(in: all[one].node["spPr"]) ?? .solid(bars?["varyColors"]?.value == "1" && all.count == 1 ? color(index) : all[one].hue)
                slides.fill(CGPath(rect: rect, transform: nil), paint, rect)
                if let text = label(labels, all[one], index, nil) {
                    let inside = piled || ["ctr", "inEnd", "inBase"].contains(labels?["dLblPos"]?.value ?? ""), line = write(text, letters, scope.paint(in: labels?["txPr"]?.deep("defRPr"))?.hue ?? hue)
                    Box.line(line.line, context, inside ? CGPoint(x: rect.midX - line.wide / 2, y: rect.midY + letters * 0.35)
                        : lying ? CGPoint(x: b + 4, y: rect.midY + letters * 0.35) : CGPoint(x: rect.midX - line.wide / 2, y: span.1 < 0 ? b + letters : b - 3))
                }
            }
        }
        for (one, series) in all.enumerated() where ["lineChart", "scatterChart", "bubbleChart"].contains(series.kind) {
            let about = series.node["spPr"]?["ln"], width = (about?.number("w") ?? 28_575) / 12_700, line = about?["noFill"] == nil && series.kind != "bubbleChart" && !(series.kind == "scatterChart" && plot?["scatterChart"]?["scatterStyle"]?.value == "marker")
            var spots: [(Int, CGPoint)] = []
            for (index, span) in spans[one].enumerated() {
                guard let span else { continue }
                let x: Double
                if let wide { x = area.minX + wide.part((series.xs.indices.contains(index) ? series.xs[index] : nil) ?? Double(index + 1)) * area.width } else { x = along(index) }
                spots.append((index, CGPoint(x: x, y: height(span.1, series.second))))
            }
            if line, spots.count > 1 {
                let path = CGMutablePath(), soft = series.node["smooth"]?.value == "1"
                for (at, spot) in spots.enumerated() {
                    // A hole in the numbers is a hole in the line.
                    if at == 0 || spot.0 != spots[at - 1].0 + 1 { path.move(to: spot.1) } else if soft {
                        let a = spots[at - 1].1, b = spot.1, before = at > 1 ? spots[at - 2].1 : a, after = at + 1 < spots.count ? spots[at + 1].1 : b
                        path.addCurve(to: b, control1: CGPoint(x: a.x + (b.x - before.x) / 6, y: a.y + (b.y - before.y) / 6), control2: CGPoint(x: b.x - (after.x - a.x) / 6, y: b.y - (after.y - a.y) / 6))
                    } else { path.addLine(to: spot.1) }
                }
                var stroke = Border(series.hue, width)
                stroke.dash = about?["prstDash"]?.value ?? "solid"
                stroke.cap = .round
                slides.stroke(path, stroke, area)
            }
            let sign = series.node.at("marker", "symbol")?.value, shown = sign.map { $0 != "none" } ?? (series.kind != "lineChart" || plot?["lineChart"]?["marker"]?.value == "1")
            if shown {
                let reach = min((series.node.at("marker", "size")?.number("val") ?? 5), 30) / 2 + 0.5
                context.setFillColor((scope.paint(in: series.node.at("marker", "spPr"))?.hue ?? series.hue).cg)
                for (_, spot) in spots {
                    let rect = CGRect(x: spot.x - reach, y: spot.y - reach, width: 2 * reach, height: 2 * reach)
                    if sign == "square" { context.fill(rect) } else { context.fillEllipse(in: rect) }
                }
            }
            for (index, spot) in spots { if let text = label(series.node["dLbls"], series, index, nil) { let line = write(text, letters, hue); Box.line(line.line, context, CGPoint(x: spot.x - line.wide / 2, y: spot.y - letters * 0.6)) } }
        }
        context.restoreGState()
        let zero = height(min(max(0, scale.low), scale.high)), dark = scope.scheme("tx1").mixed(scope.scheme("bg1"), 0.6)
        if (names1 ?? across)?["delete"]?.value != "1" { lying ? rule(CGPoint(x: zero, y: area.minY), CGPoint(x: zero, y: area.maxY), dark) : rule(CGPoint(x: area.minX, y: zero), CGPoint(x: area.maxX, y: zero), dark) }
    }
}
