import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// Turns a PowerPoint file into a PDF, one page for each slide. iOS can show such files, but
/// its picture of them is often wrong; this one is drawn here, from the file itself.
final class Slides {
    let package: Package
    /// The size of a slide, in points.
    private let size: CGSize
    private let main: String
    var context: CGContext
    private var pictures: [String: CGImage] = [:]
    /// Already inside a chart, a drawing or a group: not for ever.
    private var depth = 0

    /// Where the shapes of a group really are.
    struct Spot {
        var x = 0.0, y = 0.0, wide = 1.0, high = 1.0
        /// The group is mirrored: its text isn't.
        var mirrored = false

        func rect(_ node: Node?) -> CGRect? {
            guard let off = node?["off"], let ext = node?["ext"] else { return nil }
            let left = off.number("x") ?? 0, top = off.number("y") ?? 0, w = max(ext.number("cx") ?? 0, 0), h = max(ext.number("cy") ?? 0, 0)
            var (sw, sh) = (wide, high)
            let turn = abs((node?.number("rot") ?? 0) / 60_000).truncatingRemainder(dividingBy: 180)
            let middle = CGPoint(x: x + (left + w / 2) * wide, y: y + (top + h / 2) * high)
            // What lies on its side is stretched the other way.
            if turn > 45, turn < 135 { (sw, sh) = (sh, sw) }
            let all = [middle.x - w * sw / 2, middle.y - h * sh / 2, w * sw, h * sh]
            // Numbers without end, from a damaged file, are no place.
            guard all.allSatisfy({ abs($0) < 1e9 }) else { return nil }
            return CGRect(x: all[0], y: all[1], width: all[2], height: all[3])
        }

        static let page = Spot(x: 0, y: 0, wide: 1 / 12_700, high: 1 / 12_700)
    }

    /// `most`: how many slides, from the first one on.
    static func pdf(_ data: Data, most: Int = .max) throws -> Data {
        guard !data.starts(with: [0xD0, 0xCF, 0x11, 0xE0]) else { throw Trouble(text: "It has a password, or it is in the old .ppt format. Save it as .pptx without a password and import it again.") }
        let out = NSMutableData()
        try Slides(data, into: out).draw(most)
        return out as Data
    }

    private init(_ data: Data, into out: NSMutableData) throws {
        package = try Package(data)
        main = package.links("").values.first { $0.kind == "officeDocument" }?.target ?? "ppt/presentation.xml"
        guard let top = package.xml(main), top.name == "presentation" else { throw Trouble(text: "It isn't a PowerPoint file, or it is damaged.") }
        let wide = (top["sldSz"]?.number("cx") ?? 9_144_000) / 12_700, high = (top["sldSz"]?.number("cy") ?? 6_858_000) / 12_700
        size = CGSize(width: min(max(wide, 72), 5000), height: min(max(high, 72), 5000))
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: out), let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw Trouble(text: "There isn't enough room for it.") }
        self.context = context
    }

    private func draw(_ most: Int) throws {
        let links = package.links(main), slides = (package.xml(main)?["sldIdLst"]?.all("sldId") ?? []).compactMap { $0.link("id").flatMap { links[$0]?.target } }
        guard !slides.isEmpty else { throw Trouble(text: "There are no slides in it.") }
        let from = package.xml(main)?.whole("firstSlideNum") ?? 1
        for (index, slide) in slides.prefix(most).enumerated() {
            autoreleasepool {
                context.beginPDFPage(nil)
                context.saveGState()
                context.translateBy(x: 0, y: size.height)
                context.scaleBy(x: 1, y: -1)
                context.clip(to: CGRect(origin: .zero, size: size))
                draw(slide, number: from + index)
                context.restoreGState()
                context.endPDFPage()
            }
            package.forget(slide)
        }
        context.closePDF()
    }

    // MARK: One slide

    private var layout: Node?, master: Node?

    private func draw(_ part: String, number: Int) {
        context.setFillColor(Hue.white.cg)
        context.fill(CGRect(origin: .zero, size: size))
        guard let slide = package.xml(part) else { return }
        let layoutPart = package.target(part, kind: "slideLayout"), masterPart = layoutPart.flatMap { package.target($0, kind: "slideMaster") }
        (layout, master) = (layoutPart.flatMap(package.xml), masterPart.flatMap(package.xml))
        let themePart = masterPart.flatMap { package.target($0, kind: "theme") }, theme = Theme(themePart, themePart.flatMap(package.xml))
        let plain = master?["clrMap"]?.marks ?? ["bg1": "lt1", "tx1": "dk1", "bg2": "lt2", "tx2": "dk2"]
        func own(_ node: Node?) -> [String: String]? { node?.at("clrMapOvr", "overrideClrMapping")?.marks }
        let layoutMap = own(layout) ?? plain
        let here = Scope(part: part, theme: theme, map: own(slide) ?? layoutMap, number: number)
        let there = Scope(part: layoutPart ?? "", theme: theme, map: own(slide) ?? layoutMap, number: number), above = Scope(part: masterPart ?? "", theme: theme, map: own(slide) ?? layoutMap, number: number)

        for (node, scope) in [(slide, here), (layout, there), (master, above)] {
            guard let ground = node?.at("cSld", "bg") else { continue }
            let paint = scope.paint(in: ground["bgPr"]) ?? scope.paint(reference: ground["bgRef"])
            if let paint { fill(CGPath(rect: CGRect(origin: .zero, size: size), transform: nil), paint, CGRect(origin: .zero, size: size)) }
            break
        }
        // What the master and the layout bring along, without the places they keep for text.
        if slide.flag("showMasterSp") ?? true {
            if layout?.flag("showMasterSp") ?? true { tree(master?.at("cSld", "spTree"), .page, above, keeping: false) }
            tree(layout?.at("cSld", "spTree"), .page, there, keeping: false)
        }
        tree(slide.at("cSld", "spTree"), .page, here, keeping: true)
    }

    private func tree(_ node: Node?, _ spot: Spot, _ scope: Scope, keeping: Bool) {
        for shape in node?.kids ?? [] {
            if !keeping, Self.about(shape)?["nvPr"]?["ph"] != nil { continue }
            draw(shape, spot, scope)
        }
    }

    private static func about(_ shape: Node) -> Node? { shape.first(["nvSpPr", "nvPicPr", "nvGrpSpPr", "nvCxnSpPr", "nvGraphicFramePr"]) }

    private func draw(_ shape: Node, _ spot: Spot, _ scope: Scope) {
        guard ["sp", "cxnSp", "pic", "grpSp", "graphicFrame"].contains(shape.name), Self.about(shape)?["cNvPr"]?.flag("hidden") != true, depth < 24 else { return }
        depth += 1
        context.saveGState()
        defer {
            context.restoreGState()
            depth -= 1
        }
        switch shape.name {
        case "grpSp": group(shape, spot, scope)
        case "graphicFrame": frame(shape, spot, scope)
        default: single(shape, spot, scope)
        }
    }

    /// Turns and mirrors what is drawn next around the middle of its place.
    private func turn(_ rect: CGRect, _ form: Node?) {
        let angle = (form?.number("rot") ?? 0) / 60_000 * .pi / 180, sideways = form?.flag("flipH") ?? false, over = form?.flag("flipV") ?? false
        guard angle != 0 || sideways || over else { return }
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: angle)
        context.scaleBy(x: sideways ? -1 : 1, y: over ? -1 : 1)
        context.translateBy(x: -rect.midX, y: -rect.midY)
    }

    private func group(_ shape: Node, _ spot: Spot, _ scope: Scope) {
        let about = shape["grpSpPr"], form = about?["xfrm"]
        var inner = spot, scope = scope
        if let paint = scope.paint(in: about) { scope.group = paint }
        if let rect = spot.rect(form), let off = form?["chOff"], let ext = form?["chExt"] {
            turn(rect, form)
            let w = ext.number("cx") ?? 0, h = ext.number("cy") ?? 0
            inner.wide = w > 0 ? rect.width / w : spot.wide
            inner.high = h > 0 ? rect.height / h : spot.high
            inner.x = rect.minX - (off.number("x") ?? 0) * inner.wide
            inner.y = rect.minY - (off.number("y") ?? 0) * inner.high
            if form?.flag("flipH") == true { inner.mirrored.toggle() }
        }
        for kid in shape.kids { draw(kid, inner, scope) }
    }

    /// The places in the layout and in the master that a shape of a slide goes by.
    private func models(_ shape: Node) -> [Node] {
        guard let place = Self.about(shape)?["nvPr"]?["ph"] else { return [] }
        let kind = place.string("type") ?? "obj", index = place.string("idx")
        func places(_ top: Node?) -> [(Node, Node)] { (top?.at("cSld", "spTree")?.kids ?? []).compactMap { node in Self.about(node)?["nvPr"]?["ph"].map { (node, $0) } } }
        func same(_ a: String, _ b: String) -> Bool { a == b || Set([a, b]) == ["title", "ctrTitle"] }
        let near = places(layout)
        let first = near.first { index != nil && $0.1.string("idx") == index && index != "0" } ?? near.first { same($0.1.string("type") ?? "obj", kind) && (index == nil || $0.1.string("idx") == index) } ?? near.first { kind != "obj" && same($0.1.string("type") ?? "obj", kind) }
        let general = Self.family(first?.1.string("type") ?? kind)
        let last = places(master).first { Self.family($0.1.string("type") ?? "obj") == general }
        return [first?.0, last?.0].compactMap { $0 }
    }

    private static func family(_ kind: String) -> String {
        switch kind {
        case "title", "ctrTitle": "title"
        case "dt", "ftr", "sldNum", "hdr": kind
        default: "body"
        }
    }

    private func single(_ shape: Node, _ spot: Spot, _ scope: Scope) {
        let models = models(shape), all = [shape] + models, abouts = all.map { $0["spPr"] }
        guard let form = abouts.lazy.compactMap({ $0?["xfrm"] }).first, let rect = abouts[0]?["xfrm"] != nil ? spot.rect(form) : Spot.page.rect(form) else { return }
        // The shape itself comes before its style, and its style before the places it goes by.
        let own = shape["style"], style = own ?? models.lazy.compactMap { $0["style"] }.first
        let outline = Outline(abouts.lazy.compactMap { $0?.first(["prstGeom", "custGeom"]) }.first, size: rect.size)
        var paint = scope.paint(in: abouts[0]) ?? scope.paint(reference: own?["fillRef"]) ?? abouts.lazy.compactMap { scope.paint(in: $0) }.first ?? scope.paint(reference: style?["fillRef"]) ?? .none
        if shape.name == "cxnSp" { paint = .none }
        let line = Border(own?["lnRef"] == nil ? abouts.map { $0?["ln"] } : [abouts[0]?["ln"]], reference: style?["lnRef"], in: scope)

        // A formula that can't be set comes as the picture that the file brings for it.
        if let picture = shape.instead, let text = shape["txBody"], !Self.formulas(text).allSatisfy(Formula.fits) { return draw(picture, spot, scope) }

        context.saveGState()
        turn(rect, form)
        context.translateBy(x: rect.minX, y: rect.minY)
        let box = CGRect(origin: .zero, size: rect.size), shadow = shade(abouts[0], style, scope)
        if let shadow, shape.name == "pic" || { if case .none = paint { false } else { true } }() {
            context.setShadow(offset: shadow.offset, blur: shadow.blur, color: shadow.hue.cg)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        for part in outline.parts where part.filled {
            if shape.name == "pic", let blip = shape["blipFill"] {
                fill(part.path, paint, box, tone: part.tone)
                fill(part.path, scope.paint(blip), box, tone: part.tone)
            } else {
                fill(part.path, paint, box, tone: part.tone)
            }
        }
        if let line { for part in outline.parts where part.stroked { stroke(part.path, line, box) } }
        if shadow != nil, shape.name == "pic" || { if case .none = paint { false } else { true } }() { context.endTransparencyLayer() }
        context.restoreGState()

        guard let body = shape["txBody"] else { return }
        // Text is never mirrored: upside down is a half turn, and sideways changes nothing.
        let apart = shape["txXfrm"], place = apart.flatMap(spot.rect) ?? rect, room = apart == nil ? outline.room : CGRect(origin: .zero, size: place.size)
        context.saveGState()
        let angle = (form.number("rot") ?? 0) / 60_000 + (apart?.number("rot") ?? 0) / 60_000 + (form.flag("flipV") == true ? 180 : 0)
        context.translateBy(x: place.midX, y: place.midY)
        if spot.mirrored { context.scaleBy(x: -1, y: 1) }
        if angle != 0 { context.rotate(by: angle * .pi / 180 * (spot.mirrored ? -1 : 1)) }
        context.translateBy(x: -place.width / 2, y: -place.height / 2)
        var area = room
        if form.flag("flipH") == true { area.origin.x = place.width - room.maxX }
        if form.flag("flipV") == true { (area.origin.x, area.origin.y) = (place.width - area.maxX, place.height - room.maxY) }
        write(body, models: models, kind: Self.about(shape)?["nvPr"]?["ph"].map { Self.family(models.first.flatMap { Self.about($0)?["nvPr"]?["ph"]?.string("type") } ?? $0.string("type") ?? "obj") }, tint: scope.hue(style?["fontRef"]), in: area, scope)
        context.restoreGState()
    }

    private static func formulas(_ node: Node) -> [Node] { node.all("p").flatMap { $0.kids.filter { ["m", "oMath", "oMathPara"].contains($0.name) } } }

    private func shade(_ about: Node?, _ style: Node?, _ scope: Scope) -> (offset: CGSize, blur: Double, hue: Hue)? {
        var list = about?["effectLst"], own: Hue?
        if list == nil, let reference = style?["effectRef"], let index = reference.whole("idx"), index > 0, scope.theme.effects.indices.contains(index - 1) {
            (list, own) = (scope.theme.effects[index - 1]["effectLst"], scope.hue(reference))
        }
        guard let shadow = list?["outerShdw"], let hue = scope.hue(shadow, own) else { return nil }
        let far = (shadow.number("dist") ?? 0) / 12_700, angle = (shadow.number("dir") ?? 0) / 60_000 * .pi / 180
        // Shadows go by the page and not by what is turned: there y goes up.
        return (CGSize(width: far * cos(angle), height: -far * sin(angle)), (shadow.number("blurRad") ?? 0) / 12_700, hue)
    }

    // MARK: Text

    /// What applies to text that nothing else says anything about.
    var usualText: Node? { package.xml(main)?["defaultTextStyle"] }

    /// - Parameter kind: what kind of place it is, or nil for any other text.
    func write(_ body: Node, models: [Node] = [], kind: String? = nil, tint: Hue? = nil, in room: CGRect, _ scope: Scope) {
        var styles = [usualText].compactMap { $0 }
        if let texts = master?["txStyles"], let kind { styles.append(texts[kind == "title" ? "titleStyle" : kind == "body" ? "bodyStyle" : "otherStyle"] ?? Node("none")) }
        styles += models.reversed().compactMap { $0["txBody"]?["lstStyle"] }
        let words = Words(body, styles: styles, own: body["lstStyle"], scope: scope, tint: tint)
        guard !words.isEmpty else { return }

        let abouts = [body["bodyPr"]] + models.map { $0["txBody"]?["bodyPr"] }
        func number(_ key: String) -> Double? { abouts.lazy.compactMap { $0?.number(key) }.first }
        func string(_ key: String) -> String? { abouts.lazy.compactMap { $0?.string(key) }.first }
        let left = (number("lIns") ?? 91_440) / 12_700, right = (number("rIns") ?? 91_440) / 12_700, top = (number("tIns") ?? 45_720) / 12_700, low = (number("bIns") ?? 45_720) / 12_700
        let way = string("vert") ?? "horz", turned = way != "horz"
        context.saveGState()
        defer { context.restoreGState() }
        var area = CGRect(x: room.minX + left, y: room.minY + top, width: max(room.width - left - right, 1), height: max(room.height - top - low, 1))
        let extra = (number("rot") ?? 0) / 60_000
        if turned || extra != 0 {
            context.translateBy(x: area.midX, y: area.midY)
            context.rotate(by: (extra + (way == "vert270" ? -90 : turned ? 90 : 0)) * .pi / 180)
            let size = turned ? CGSize(width: area.height, height: area.width) : area.size
            area = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        }
        let wraps = string("wrap") != "none", columns = min(max(Int(number("numCol") ?? 1), 1), 16), between = (number("spcCol") ?? 0) / 12_700
        let width = columns > 1 ? max((area.width - between * Double(columns - 1)) / Double(columns), 10) : area.width
        let fit = abouts.lazy.compactMap { $0?.first(["normAutofit", "noAutofit", "spAutoFit"]) }.first
        let shrinks = fit?.name == "normAutofit"
        let scale = shrinks ? min(max((fit?.number("fontScale") ?? 100_000) / 100_000, 0.01), 1) : 1, cut = shrinks ? min((fit?.number("lnSpcReduction") ?? 0) / 100_000, 0.4) : 0
        var laid = words.lay(wraps ? width : nil, scale: scale, cut: cut)
        // With another font it may need a little more room than PowerPoint found.
        if shrinks {
            let most = area.height * Double(columns) * (fit?.number("fontScale") == nil ? 1.02 : 1.25), last = scale > 0.25 ? Int((log(0.25 / scale) / log(0.98)).rounded(.up)) : 0
            /// So many steps smaller, each of them by a fiftieth, down to a quarter.
            func smaller(_ steps: Int) { laid = words.lay(wraps ? width : nil, scale: scale * pow(0.98, Double(steps)), cut: max(cut, min(cut + 0.02 * Double(steps), 0.2))) }
            // In larger and larger steps, and from there back to the first one that fits: laying it out takes time.
            if laid.high > most, last > 0 {
                var large = 0, small = 1
                smaller(small)
                while laid.high > most, small < last {
                    (large, small) = (small, min(small * 2, last))
                    smaller(small)
                }
                while small - large > 1 {
                    let middle = (large + small) / 2, before = laid
                    smaller(middle)
                    if laid.high > most { (large, laid) = (middle, before) } else { small = middle }
                }
            }
        }
        var origin = area.origin
        let spare = area.height - (columns > 1 ? min(laid.high, area.height) : laid.high)
        switch string("anchor") {
        case "ctr": origin.y += spare / 2
        case "b": origin.y += spare
        default: break
        }
        if !wraps || abouts.lazy.compactMap({ $0?.flag("anchorCtr") }).first == true {
            // A line without an end lies around the middle, unless it says where it begins.
            let place = abouts.lazy.compactMap { $0?.flag("anchorCtr") }.first == true ? "ctr" : words.place
            if !wraps { origin.x += place == "ctr" ? (area.width - laid.wide) / 2 : place == "r" ? area.width - laid.wide : 0 }
        }
        Words.draw(laid, at: origin, columns: columns > 1 && laid.high > area.height ? (columns, Double(width + between), Double(area.height)) : nil, in: context)
    }

    // MARK: Areas and lines

    func fill(_ path: CGPath, _ paint: Paint, _ box: CGRect, tone: String? = nil) {
        guard !path.isEmpty else { return }
        context.saveGState()
        defer { context.restoreGState() }
        switch paint {
        case .none: return
        case .solid(let hue):
            guard hue.alpha > 0 else { return }
            context.setFillColor(hue.toned(tone).cg)
            context.addPath(path)
            context.fillPath(using: .evenOdd)
        case .gradient(let stops, let angle, let round):
            context.addPath(path)
            context.clip(using: .evenOdd)
            blend(stops.map { ($0.at, $0.hue.toned(tone)) }, angle, round, box)
        case .pattern(let front, let ground, let name):
            context.addPath(path)
            context.clip(using: .evenOdd)
            context.setFillColor(ground.toned(tone).cg)
            context.fill(box)
            lattice(front.toned(tone), name, box)
        case .picture(let node, let part, let tones):
            context.addPath(path)
            context.clip(using: .evenOdd)
            picture(node, part, box, tones)
        }
    }

    private func blend(_ stops: [(Double, Hue)], _ angle: Double, _ round: CGPoint?, _ box: CGRect) {
        // A PDF forgets how clear the colours of a blend are: the whole is made clear instead, or,
        // where it changes from one end to the other, drawn as a picture.
        let clear = stops.map(\.1.alpha)
        if let least = clear.min(), least < 1 {
            context.saveGState()
            defer { context.restoreGState() }
            guard clear.max() != least else {
                context.setAlpha(least)
                return blend(stops.map { ($0.0, Hue(red: $0.1.red, green: $0.1.green, blue: $0.1.blue)) }, angle, round, box)
            }
            let scale = min(1.5, 1200 / max(box.width, box.height, 1)), wide = Int((box.width * scale).rounded(.up)), high = Int((box.height * scale).rounded(.up))
            guard wide > 0, high > 0, let small = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            small.translateBy(x: 0, y: CGFloat(high))
            small.scaleBy(x: scale, y: -scale)
            small.translateBy(x: -box.minX, y: -box.minY)
            Self.blend(stops, angle, round, box, small)
            guard let image = small.makeImage() else { return }
            context.translateBy(x: box.minX, y: box.maxY)
            context.scaleBy(x: 1, y: -1)
            return context.draw(image, in: CGRect(origin: .zero, size: box.size))
        }
        Self.blend(stops, angle, round, box, context)
    }

    private static func blend(_ stops: [(Double, Hue)], _ angle: Double, _ round: CGPoint?, _ box: CGRect, _ context: CGContext) {
        guard let blend = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1.cg) as CFArray, locations: stops.map { CGFloat($0.0) }) else { return }
        let both: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        if let round {
            let middle = CGPoint(x: box.minX + box.width * round.x, y: box.minY + box.height * round.y)
            let far = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)].map { hypot($0.x - middle.x, $0.y - middle.y) }.max() ?? 1
            context.drawRadialGradient(blend, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: far, options: both)
        } else {
            let turn = angle * .pi / 180, half = (abs(box.width * cos(turn)) + abs(box.height * sin(turn))) / 2
            let way = CGPoint(x: cos(turn) * half, y: sin(turn) * half)
            context.drawLinearGradient(blend, start: CGPoint(x: box.midX - way.x, y: box.midY - way.y), end: CGPoint(x: box.midX + way.x, y: box.midY + way.y), options: both)
        }
    }

    private func lattice(_ hue: Hue, _ name: String, _ box: CGRect) {
        if name.hasPrefix("pct"), let part = Double(name.dropFirst(3)) {
            var soft = hue
            soft.alpha *= part / 100
            context.setFillColor(soft.cg)
            return context.fill(box)
        }
        let low = name.lowercased(), step = low.hasPrefix("lg") || low.hasPrefix("wd") ? 8.0 : 4.0, reach = box.width + box.height
        guard reach / step < 4000 else { return }
        context.setStrokeColor(hue.cg)
        context.setLineWidth(low.hasPrefix("dk") ? step / 2 : step / 5)
        let cross = low.contains("cross") || low.contains("grid") || low.contains("check") || low.contains("brick") || low.contains("diamond") || low.contains("trellis") || low.contains("weave") || low.contains("plaid")
        let slant = low.contains("diag") || low.contains("diamond") || low.contains("trellis") || low.contains("weave")
        for at in stride(from: 0, through: reach, by: step) {
            if slant {
                if cross || low.contains("up") { line(CGPoint(x: box.minX + at, y: box.minY), CGPoint(x: box.minX + at - box.height, y: box.maxY)) }
                if cross || low.contains("dn") || low.contains("down") { line(CGPoint(x: box.minX + at - box.height, y: box.minY), CGPoint(x: box.minX + at, y: box.maxY)) }
            } else {
                if cross || low.contains("horz") { line(CGPoint(x: box.minX, y: box.minY + at), CGPoint(x: box.maxX, y: box.minY + at)) }
                if cross || low.contains("vert") { line(CGPoint(x: box.minX + at, y: box.minY), CGPoint(x: box.minX + at, y: box.maxY)) }
            }
        }
        context.strokePath()
        func line(_ from: CGPoint, _ to: CGPoint) {
            context.move(to: from)
            context.addLine(to: to)
        }
    }

    func stroke(_ path: CGPath, _ line: Border, _ box: CGRect) {
        guard !path.isEmpty else { return }
        context.saveGState()
        defer { context.restoreGState() }
        var ends: [(Node, CGPoint, CGPoint)] = [], path = path
        let points = Self.ends(path)
        if let points, let head = line.head, (head.string("type") ?? "none") != "none" { ends.append((head, points.first, points.second)) }
        if let points, let tail = line.tail, (tail.string("type") ?? "none") != "none" { ends.append((tail, points.last, points.beforeLast)) }
        if let points, !ends.isEmpty {
            // The line ends inside its arrow, so that it doesn't stick out at the tip.
            func back(_ node: Node?, _ tip: CGPoint, _ from: CGPoint) -> CGPoint {
                guard let node, ["triangle", "stealth"].contains(node.string("type") ?? "") else { return tip }
                let far = hypot(tip.x - from.x, tip.y - from.y), by = min(Self.arrow(node, line.width).long * 0.7, far * 0.9)
                return far > 0 ? CGPoint(x: tip.x + (from.x - tip.x) / far * by, y: tip.y + (from.y - tip.y) / far * by) : tip
            }
            path = Self.moved(path, first: back(line.head, points.first, points.second), last: back(line.tail, points.last, points.beforeLast))
        }
        context.setLineWidth(line.width)
        context.setLineCap(line.cap)
        context.setLineJoin(line.join)
        context.setMiterLimit(8)
        if !line.pattern.isEmpty { context.setLineDash(phase: 0, lengths: line.pattern) }
        context.addPath(path)
        if case .gradient(let stops, let angle, let round) = line.paint {
            context.replacePathWithStrokedPath()
            context.clip()
            blend(stops.map { ($0.at, $0.hue) }, angle, round, box.insetBy(dx: -line.width, dy: -line.width))
        } else {
            context.setStrokeColor((line.paint.hue ?? .black).cg)
            context.strokePath()
            if line.doubled {
                context.setLineWidth(line.width / 3)
                context.setStrokeColor(Hue.white.cg)
                context.addPath(path)
                context.strokePath()
            }
        }
        for (node, tip, from) in ends { point(node, tip, from, line) }
    }

    private static func arrow(_ node: Node, _ width: Double) -> (long: Double, wide: Double) {
        func size(_ key: String) -> Double { switch node.string(key) { case "sm": 2; case "lg": 5; default: 3 } }
        let width = max(width, 2)
        return (size("len") * width, size("w") * width)
    }

    private func point(_ node: Node, _ tip: CGPoint, _ from: CGPoint, _ line: Border) {
        let (long, wide) = Self.arrow(node, line.width), hue = (line.paint.hue ?? .black).cg
        context.saveGState()
        context.translateBy(x: tip.x, y: tip.y)
        context.rotate(by: atan2(tip.y - from.y, tip.x - from.x))
        context.setFillColor(hue)
        context.setLineDash(phase: 0, lengths: [])
        let path = CGMutablePath()
        switch node.string("type") {
        case "oval": path.addEllipse(in: CGRect(x: -long / 2, y: -wide / 2, width: long, height: wide))
        case "diamond": path.addLines(between: [CGPoint(x: -long / 2, y: 0), CGPoint(x: 0, y: -wide / 2), CGPoint(x: long / 2, y: 0), CGPoint(x: 0, y: wide / 2)])
        case "stealth": path.addLines(between: [.zero, CGPoint(x: -long, y: -wide / 2), CGPoint(x: -long * 0.6, y: 0), CGPoint(x: -long, y: wide / 2)])
        case "arrow":
            context.setStrokeColor(hue)
            context.setLineCap(.round)
            path.addLines(between: [CGPoint(x: -long, y: -wide / 2), .zero, CGPoint(x: -long, y: wide / 2)])
            context.addPath(path)
            context.strokePath()
            return context.restoreGState()
        default: path.addLines(between: [.zero, CGPoint(x: -long, y: -wide / 2), CGPoint(x: -long, y: wide / 2)])
        }
        path.closeSubpath()
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
    }

    /// Where an open line begins and ends, and where it comes from there.
    private static func ends(_ path: CGPath) -> (first: CGPoint, second: CGPoint, beforeLast: CGPoint, last: CGPoint)? {
        var all: [CGPoint] = [], closed = false
        path.applyWithBlock { element in
            let count = switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: 1
            case .addQuadCurveToPoint: 2
            case .addCurveToPoint: 3
            default: 0
            }
            if element.pointee.type == .closeSubpath { closed = true }
            for index in 0..<count where all.last != element.pointee.points[index] { all.append(element.pointee.points[index]) }
        }
        guard !closed, all.count > 1 else { return nil }
        return (all[0], all[1], all[all.count - 2], all[all.count - 1])
    }

    private static func moved(_ path: CGPath, first: CGPoint, last: CGPoint) -> CGPath {
        var count = 0, at = 0
        path.applyWithBlock { _ in count += 1 }
        let new = CGMutablePath()
        path.applyWithBlock { element in
            let points = element.pointee.points, end = at == count - 1
            switch element.pointee.type {
            case .moveToPoint: new.move(to: at == 0 ? first : points[0])
            case .addLineToPoint: new.addLine(to: end ? last : points[0])
            case .addQuadCurveToPoint: new.addQuadCurve(to: end ? last : points[1], control: points[0])
            case .addCurveToPoint: new.addCurve(to: end ? last : points[2], control1: points[0], control2: points[1])
            default: new.closeSubpath()
            }
            at += 1
        }
        return new
    }

    // MARK: Pictures

    /// Draws a picture into an area, cut and stretched as the file says.
    private func picture(_ node: Node, _ part: String, _ box: CGRect, _ tones: [Hue] = []) {
        guard let blip = node["blip"], let id = blip.link("embed") ?? blip.link("link"), let link = package.links(part)[id], !link.outside else { return }
        func inset(_ rect: CGRect, _ sides: Node?, _ sign: Double) -> CGRect {
            func side(_ key: String) -> Double { (sides?.number(key) ?? 0) / 100_000 * sign }
            return CGRect(x: rect.minX + rect.width * side("l"), y: rect.minY + rect.height * side("t"), width: rect.width * (1 - side("l") - side("r")), height: rect.height * (1 - side("t") - side("b")))
        }
        var place = inset(box, node.at("stretch", "fillRect"), 1)
        guard place.width > 0, place.height > 0 else { return }
        context.clip(to: place)
        // The part that is cut away lies outside.
        if let cut = node["srcRect"] {
            let l = (cut.number("l") ?? 0) / 100_000, t = (cut.number("t") ?? 0) / 100_000, w = 1 - l - (cut.number("r") ?? 0) / 100_000, h = 1 - t - (cut.number("b") ?? 0) / 100_000
            guard w > 0.001, h > 0.001 else { return }
            place = CGRect(x: place.minX - place.width * l / w, y: place.minY - place.height * t / h, width: place.width / w, height: place.height / h)
        }
        if let alpha = blip["alphaModFix"]?.number("amt") { context.setAlpha(alpha / 100_000) }
        guard let image = image(link.target, blip, tones) else {
            if let data = package.data(link.target) { Metafile.draw(data, in: place, context) }
            return
        }
        func put(_ rect: CGRect) {
            context.saveGState()
            context.translateBy(x: rect.minX, y: rect.maxY)
            context.scaleBy(x: 1, y: -1)
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(origin: .zero, size: rect.size))
            context.restoreGState()
        }
        guard let tile = node["tile"] else { return put(place) }
        let step = CGSize(width: Double(image.width) * 0.75 * (tile.number("sx") ?? 100_000) / 100_000, height: Double(image.height) * 0.75 * (tile.number("sy") ?? 100_000) / 100_000)
        guard step.width > 1, step.height > 1, box.width / step.width * (box.height / step.height) < 3000 else { return put(box) }
        // They go on in every direction, so of the way to the first one only the rest counts.
        func first(_ key: String, _ step: Double) -> Double {
            let rest = ((tile.number(key) ?? 0) / 12_700).truncatingRemainder(dividingBy: step)
            return rest > 0 ? rest - step : rest
        }
        for y in stride(from: box.minY + first("ty", step.height), to: box.maxY, by: step.height) {
            for x in stride(from: box.minX + first("tx", step.width), to: box.maxX, by: step.width) { put(CGRect(x: x, y: y, width: step.width, height: step.height)) }
        }
    }

    private func image(_ target: String, _ blip: Node, _ tones: [Hue]) -> CGImage? {
        let clear = blip["clrChange"].flatMap { $0.at("clrTo")?.deep("alpha")?.number("val") == 0 ? $0["clrFrom"]?.kids.first?.value : nil }, light = blip["lum"], key = "\(target) \(clear ?? "") \(tones) \(light?.number("bright") ?? 0) \(light?.number("contrast") ?? 0)"
        if let known = pictures[key] { return known }
        guard let data = package.data(target), let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let wide = about[kCGImagePropertyPixelWidth] as? Int ?? 0, high = about[kCGImagePropertyPixelHeight] as? Int ?? 0, photo = data.starts(with: [0xFF, 0xD8])
        let straight = (about[kCGImagePropertyOrientation] as? Int ?? 1) == 1, most = 2600
        var image: CGImage?
        if photo, straight, max(wide, high) <= most, clear == nil, let provider = CGDataProvider(data: data as CFData) {
            // As it is: this way the PDF doesn't grow.
            image = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
        if image == nil, max(wide, high) > most || !straight {
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: most, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
            if photo, clear == nil, let big = image { image = Self.packed(big) ?? big }
        }
        image = image ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
        if let clear, let hue = Hue(hex: clear), let old = image, let flat = Self.flat(old) {
            let parts = [hue.red, hue.green, hue.blue].flatMap { [CGFloat(($0 * 255).rounded()), CGFloat(($0 * 255).rounded())] }
            image = flat.copy(maskingColorComponents: parts) ?? image
        }
        if let old = image, tones.count == 2 || light != nil {
            image = Self.toned(old, tones, bright: (light?.number("bright") ?? 0) / 100_000, contrast: (light?.number("contrast") ?? 0) / 100_000) ?? old
            if photo, let big = image { image = Self.packed(big) ?? big }
        }
        pictures[key] = image
        return image
    }

    private static func packed(_ image: CGImage) -> CGImage? {
        let out = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(to), let provider = CGDataProvider(data: out) else { return nil }
        return CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// From one colour in the dark to another in the light, or only lighter and sharper.
    private static func toned(_ image: CGImage, _ tones: [Hue], bright: Double, contrast: Double) -> CGImage? {
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let slope = contrast < 0 ? 1 + contrast : 1 / max(0.01, 1 - contrast)
        func table(_ from: Double, _ to: Double) -> [Double] {
            (0...255).map { let v = min(1, max(0, (Double($0) / 255 - 0.5) * slope + 0.5 + bright)); return min(1, max(0, from + (to - from) * v)) }
        }
        let two = tones.count == 2, tables = two ? [table(tones[0].red, tones[1].red), table(tones[0].green, tones[1].green), table(tones[0].blue, tones[1].blue)] : [[Double]](repeating: table(0, 1), count: 3)
        for at in stride(from: 0, to: image.width * image.height * 4, by: 4) {
            let alpha = Int(bytes[at + 3])
            guard alpha > 0 else { continue }
            let r = min(255, Int(bytes[at]) * 255 / alpha), g = min(255, Int(bytes[at + 1]) * 255 / alpha), b = min(255, Int(bytes[at + 2]) * 255 / alpha), gray = (r * 299 + g * 587 + b * 114) / 1000
            bytes[at] = UInt8(tables[0][two ? gray : r] * Double(alpha))
            bytes[at + 1] = UInt8(tables[1][two ? gray : g] * Double(alpha))
            bytes[at + 2] = UInt8(tables[2][two ? gray : b] * Double(alpha))
        }
        return context.makeImage()
    }

    /// Without a mask of its own, on white.
    private static func flat(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(Hue.white.cg)
        context.fill(whole)
        context.draw(image, in: whole)
        return context.makeImage()
    }

    // MARK: Tables, charts and drawings

    private func frame(_ shape: Node, _ spot: Spot, _ scope: Scope) {
        let form = shape["xfrm"] ?? models(shape).lazy.compactMap { $0["spPr"]?["xfrm"] }.first
        guard let rect = spot.rect(form), let data = shape.at("graphic", "graphicData") else { return }
        turn(rect, form)
        if let table = data["tbl"] {
            context.translateBy(x: rect.minX, y: rect.minY)
            Table(table, wide: rect.width, scope: scope, styles: package.target(main, kind: "tableStyles").flatMap(package.xml)).draw(self)
        } else if let id = data["chart"]?.link("id"), let part = package.links(scope.part)[id]?.target, let chart = package.xml(part) {
            var there = scope
            there.part = part
            context.translateBy(x: rect.minX, y: rect.minY)
            Chart(chart, size: rect.size, scope: there).draw(self)
        } else if let ids = data["relIds"] {
            // A drawing that PowerPoint made out of a list: the finished shapes lie in a part of their own.
            let links = package.links(scope.part), about = ids.link("dm").flatMap { links[$0]?.target }.flatMap(package.xml)
            let own = about?.deep("dataModelExt")?.string("relId").flatMap { links[$0]?.target }
            guard let part = own ?? links.values.first(where: { $0.kind == "diagramDrawing" })?.target, let drawing = package.xml(part) else { return boxes(about, rect, scope) }
            var there = scope
            there.part = part
            tree(drawing["spTree"], Spot(x: rect.minX, y: rect.minY, wide: 1 / 12_700, high: 1 / 12_700), there, keeping: true)
        } else if let picture = data.deep("pic") {
            // Something from another program, such as an old formula: the file has a picture of it.
            single(picture, spot, scope)
        } else if let id = data.deep("oleObj")?.string("spid"), let part = package.target(scope.part, kind: "vmlDrawing"), let link = package.xml(part)?.named(id)?.deep("imagedata")?.link("relid") {
            // In older files that picture lies in a drawing of the old kind.
            context.translateBy(x: rect.minX, y: rect.minY)
            picture(Node("blipFill", [:], [Node("blip", ["r:embed": link])]), part, CGRect(origin: .zero, size: rect.size))
        }
    }

    /// PowerPoint 2007 kept only the list of a drawing: at least what it says is there, in boxes.
    private func boxes(_ list: Node?, _ rect: CGRect, _ scope: Scope) {
        let texts = (list?["ptLst"]?.all("pt") ?? []).filter { ["node", "asst"].contains($0.string("type") ?? "node") }.compactMap { $0["t"] }.filter { $0.deep("t") != nil }
        guard !texts.isEmpty else { return }
        let columns = max(Int((Double(texts.count) * rect.width / max(rect.height, 1) / 1.8).squareRoot().rounded(.up)), 1), rows = (texts.count + columns - 1) / columns
        let step = CGSize(width: rect.width / Double(columns), height: rect.height / Double(rows))
        for (index, text) in texts.enumerated() {
            let place = CGRect(x: rect.minX + step.width * Double(index % columns), y: rect.minY + step.height * Double(index / columns), width: step.width, height: step.height).insetBy(dx: step.width * 0.05, dy: step.height * 0.06)
            fill(CGPath(rect: place, transform: nil), .solid(scope.scheme("accent1")), place)
            write(Node("txBody", [:], [Node("bodyPr", ["anchor": "ctr"], [Node("normAutofit")]), Node("lstStyle", [:], [Node("lvl1pPr", ["algn": "ctr"], [Node("defRPr", ["sz": "2400"])])])] + text.all("p")), tint: scope.scheme("lt1"), in: place, scope)
        }
    }
}
