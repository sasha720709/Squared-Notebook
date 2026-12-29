import CoreGraphics
import Foundation

/// A colour while it is being mixed.
struct Hue: Equatable {
    var red = 0.0, green = 0.0, blue = 0.0, alpha = 1.0

    static let black = Hue(), white = Hue(red: 1, green: 1, blue: 1), clear = Hue(alpha: 0)
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    var cg: CGColor { CGColor(colorSpace: Self.space, components: [red, green, blue, alpha].map { CGFloat(min(max($0, 0), 1)) }) ?? CGColor(gray: 0, alpha: 1) }

    init(red: Double = 0, green: Double = 0, blue: Double = 0, alpha: Double = 1) { (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha) }

    init?(hex: String) {
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    private var hsl: (h: Double, s: Double, l: Double) {
        let high = max(red, green, blue), low = min(red, green, blue), l = (high + low) / 2, d = high - low
        guard d > 0.000_01 else { return (0, 0, l) }
        let s = d / (1 - abs(2 * l - 1))
        var h = high == red ? (green - blue) / d : high == green ? (blue - red) / d + 2 : (red - green) / d + 4
        if h < 0 { h += 6 }
        return (h / 6, min(s, 1), l)
    }

    init(h: Double, s: Double, l: Double, alpha: Double) {
        let h = (h - floor(h)) * 6, s = min(max(s, 0), 1), l = min(max(l, 0), 1)
        let c = (1 - abs(2 * l - 1)) * s, x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)), m = l - c / 2
        let (r, g, b) = h < 1 ? (c, x, 0) : h < 2 ? (x, c, 0) : h < 3 ? (0, c, x) : h < 4 ? (0, x, c) : h < 5 ? (x, 0, c) : (c, 0, x)
        self.init(red: r + m, green: g + m, blue: b + m, alpha: alpha)
    }

    private func light(_ change: (Double) -> Double) -> Hue {
        func turn(_ v: Double) -> Double {
            let linear = v <= 0.040_45 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4), new = min(max(change(linear), 0), 1)
            return new <= 0.003_130_8 ? new * 12.92 : 1.055 * pow(new, 1 / 2.4) - 0.055
        }
        return Hue(red: turn(red), green: turn(green), blue: turn(blue), alpha: alpha)
    }

    func mixed(_ other: Hue, _ part: Double) -> Hue {
        Hue(red: red + (other.red - red) * part, green: green + (other.green - green) * part, blue: blue + (other.blue - blue) * part, alpha: alpha + (other.alpha - alpha) * part)
    }

    /// Lighter or darker, the way shapes with two tones are.
    func toned(_ tone: String?) -> Hue {
        switch tone {
        case "lighten": mixed(Hue(red: 1, green: 1, blue: 1, alpha: alpha), 0.4)
        case "lightenLess": mixed(Hue(red: 1, green: 1, blue: 1, alpha: alpha), 0.2)
        case "darken": mixed(Hue(alpha: alpha), 0.4)
        case "darkenLess": mixed(Hue(alpha: alpha), 0.2)
        default: self
        }
    }

    /// Goes through what the file says to do with a colour.
    func changed(by node: Node) -> Hue {
        var hue = self
        // Files that began as a .ppt do this with the colours as they are.
        let plain = node["gamma"] != nil
        func each(_ work: (Double) -> Double) -> Hue { Hue(red: work(hue.red), green: work(hue.green), blue: work(hue.blue), alpha: hue.alpha) }
        for change in node.kids {
            let v = (change.number("val") ?? 0) / 100_000
            func hsl(_ work: (inout (h: Double, s: Double, l: Double)) -> Void) {
                var parts = hue.hsl
                work(&parts)
                hue = Hue(h: parts.h, s: parts.s, l: parts.l, alpha: hue.alpha)
            }
            switch change.name {
            case "alpha": hue.alpha = v
            case "alphaMod": hue.alpha *= v
            case "alphaOff": hue.alpha += v
            case "lumMod": hsl { $0.l *= v }
            case "lumOff": hsl { $0.l += v }
            case "lum": hsl { $0.l = v }
            case "satMod": hsl { $0.s *= v }
            case "satOff": hsl { $0.s += v }
            case "sat": hsl { $0.s = v }
            case "hueOff": hsl { $0.h += (change.number("val") ?? 0) / 21_600_000 }
            case "hueMod": hsl { $0.h *= v }
            case "tint": hue = plain ? each { $0 * v + 1 - v } : hue.light { $0 * v + 1 - v }
            case "shade": hue = plain ? each { $0 * v } : hue.light { $0 * v }
            case "inv": hue = hue.light { 1 - $0 }
            case "gray":
                let grey = 0.299 * hue.red + 0.587 * hue.green + 0.114 * hue.blue
                hue = Hue(red: grey, green: grey, blue: grey, alpha: hue.alpha)
            default: break
            }
        }
        return hue
    }

    static let names: [String: String] = [
        "black": "000000", "white": "FFFFFF", "red": "FF0000", "green": "008000", "blue": "0000FF", "yellow": "FFFF00", "cyan": "00FFFF", "aqua": "00FFFF", "magenta": "FF00FF", "fuchsia": "FF00FF",
        "gray": "808080", "grey": "808080", "ltGray": "D3D3D3", "lightGray": "D3D3D3", "dkGray": "A9A9A9", "darkGray": "A9A9A9", "silver": "C0C0C0", "orange": "FFA500", "dkOrange": "FF8C00", "purple": "800080",
        "navy": "000080", "teal": "008080", "maroon": "800000", "olive": "808000", "lime": "00FF00", "limeGreen": "32CD32", "brown": "A52A2A", "pink": "FFC0CB", "gold": "FFD700", "dkBlue": "00008B", "darkBlue": "00008B",
        "dkGreen": "006400", "darkGreen": "006400", "dkRed": "8B0000", "darkRed": "8B0000", "ltBlue": "ADD8E6", "lightBlue": "ADD8E6", "ltGreen": "90EE90", "lightGreen": "90EE90", "ltYellow": "FFFFE0", "lightYellow": "FFFFE0",
        "skyBlue": "87CEEB", "steelBlue": "4682B4", "royalBlue": "4169E1", "tomato": "FF6347", "violet": "EE82EE", "indigo": "4B0082", "khaki": "F0E68C", "beige": "F5F5DC", "tan": "D2B48C", "coral": "FF7F50", "crimson": "DC143C",
        "salmon": "FA8072", "chocolate": "D2691E", "firebrick": "B22222", "forestGreen": "228B22", "seaGreen": "2E8B57", "turquoise": "40E0D0", "whiteSmoke": "F5F5F5", "gainsboro": "DCDCDC", "cornflowerBlue": "6495ED", "dodgerBlue": "1E90FF",
    ]
}

/// What an area is filled with.
enum Paint {
    case none
    case solid(Hue)
    /// `round` has the point it goes out from, in parts of the area.
    case gradient([(at: Double, hue: Hue)], angle: Double, round: CGPoint?)
    /// The part of the file that the picture is linked from comes along, and the two colours it is drawn in, if there are.
    case picture(Node, part: String, tones: [Hue])
    case pattern(Hue, Hue, String)

    static let names: Set<String> = ["noFill", "solidFill", "gradFill", "blipFill", "pattFill", "grpFill"]

    /// One colour for where only one is possible.
    var hue: Hue? {
        switch self {
        case .solid(let hue): hue
        case .gradient(let stops, _, _): stops.first?.hue
        case .pattern(let front, _, _): front
        case .none, .picture: nil
        }
    }
}

/// The colours, fonts and styles of a presentation.
struct Theme {
    struct Face { var latin = "", cs = "", scripts: [String: String] = [:] }
    var part = ""
    var hues: [String: Hue] = [:]
    var major = Face(), minor = Face()
    var fills: [Node] = [], grounds: [Node] = [], lines: [Node] = [], effects: [Node] = []

    init(_ part: String?, _ top: Node?) {
        self.part = part ?? ""
        guard let parts = top?["themeElements"] else { return }
        for node in parts["clrScheme"]?.kids ?? [] {
            guard let kid = node.kids.first else { continue }
            hues[node.name] = Hue(hex: kid.string("lastClr") ?? kid.value ?? "") ?? .black
        }
        func face(_ node: Node?) -> Face {
            var face = Face(latin: node?["latin"]?.string("typeface") ?? "", cs: node?["cs"]?.string("typeface") ?? "")
            for font in node?.all("font") ?? [] { face.scripts[font.string("script") ?? ""] = font.string("typeface") }
            return face
        }
        (major, minor) = (face(parts.at("fontScheme", "majorFont")), face(parts.at("fontScheme", "minorFont")))
        let styles = parts["fmtScheme"]
        (fills, grounds) = (styles?["fillStyleLst"]?.kids ?? [], styles?["bgFillStyleLst"]?.kids ?? [])
        (lines, effects) = (styles?["lnStyleLst"]?.kids ?? [], styles?["effectStyleLst"]?.kids ?? [])
    }
}

/// Where something of a slide comes from, and what its colours mean there.
struct Scope {
    var part: String
    var theme: Theme
    var map: [String: String]
    /// The number of the slide.
    var number = 1
    /// What a shape in a group takes when it says “as the group”.
    var group: Paint?

    static let hueNames: Set<String> = ["srgbClr", "schemeClr", "sysClr", "prstClr", "scrgbClr", "hslClr"]

    /// The colour in a node. `own` is the one that a style leaves open.
    func hue(_ node: Node?, _ own: Hue? = nil) -> Hue? {
        guard let node = node.flatMap({ Self.hueNames.contains($0.name) ? $0 : $0.first(Self.hueNames) }) else { return nil }
        let start: Hue?
        switch node.name {
        case "srgbClr": start = Hue(hex: node.value ?? "")
        case "sysClr": start = Hue(hex: node.string("lastClr") ?? "") ?? (node.value == "window" ? .white : .black)
        case "prstClr": start = node.value.flatMap { Hue.names[$0] }.flatMap(Hue.init(hex:)) ?? .black
        case "scrgbClr": start = Hue(red: (node.number("r") ?? 0) / 100_000, green: (node.number("g") ?? 0) / 100_000, blue: (node.number("b") ?? 0) / 100_000)
        case "hslClr": start = Hue(h: (node.number("hue") ?? 0) / 21_600_000, s: (node.number("sat") ?? 0) / 100_000, l: (node.number("lum") ?? 0) / 100_000, alpha: 1)
        default:
            let name = node.value ?? ""
            start = name == "phClr" ? own : theme.hues[map[name] ?? ["tx1": "dk1", "bg1": "lt1", "tx2": "dk2", "bg2": "lt2"][name] ?? name]
        }
        return (start ?? .black).changed(by: node)
    }

    func scheme(_ name: String) -> Hue { hue(Node("schemeClr", ["val": name])) ?? .black }

    /// The fill that a node has inside, or nil if it says nothing about it.
    func paint(in node: Node?, _ own: Hue? = nil) -> Paint? { node?.first(Paint.names).map { paint($0, own) } }

    func paint(_ node: Node, _ own: Hue? = nil) -> Paint {
        switch node.name {
        case "solidFill": return hue(node, own).map(Paint.solid) ?? .none
        case "gradFill":
            let stops = (node["gsLst"]?.all("gs") ?? []).compactMap { stop in hue(stop, own).map { (at: (stop.number("pos") ?? 0) / 100_000, hue: $0) } }.sorted { $0.at < $1.at }
            guard let first = stops.first else { return .none }
            if stops.count == 1 { return .solid(first.hue) }
            var round: CGPoint?
            if let path = node["path"] {
                let to = path["fillToRect"]
                let l = (to?.number("l") ?? 0) / 100_000, r = (to?.number("r") ?? 0) / 100_000, t = (to?.number("t") ?? 0) / 100_000, b = (to?.number("b") ?? 0) / 100_000
                round = CGPoint(x: (l + 1 - r) / 2, y: (t + 1 - b) / 2)
            }
            return .gradient(stops, angle: (node["lin"]?.number("ang") ?? 0) / 60_000, round: round)
        case "blipFill":
            let blip = node["blip"], tones = blip?["duotone"]?.kids.compactMap { hue($0, own) } ?? []
            return .picture(node, part: part, tones: tones.count == 2 ? tones : blip?["grayscl"] == nil ? [] : [.black, .white])
        case "pattFill": return .pattern(hue(node["fgClr"], own) ?? .black, hue(node["bgClr"], own) ?? .white, node.string("prst") ?? "")
        case "grpFill": return group ?? .none
        default: return .none
        }
    }

    /// One of the fills of the theme, in the colour of the reference.
    func paint(reference node: Node?) -> Paint? {
        guard let node, let index = node.whole("idx"), index > 0 else { return nil }
        let list = index > 1000 ? theme.grounds : theme.fills, at = index > 1000 ? index - 1001 : index - 1
        guard list.indices.contains(at) else { return nil }
        var there = self
        there.part = theme.part
        return there.paint(list[at], hue(node))
    }
}

/// How a line is drawn.
struct Stroke {
    var width = 0.75
    var paint = Paint.none
    var dash = "solid"
    var cap = CGLineCap.butt
    var join = CGLineJoin.round
    var head: Node?, tail: Node?
    var doubled = false

    /// From the line itself and from the style behind it.
    init?(_ lines: [Node?], reference: Node?, in scope: Scope) {
        var parts = lines.compactMap { $0 }.map { ($0, nil as Hue?) }
        if let reference, let index = reference.whole("idx"), index > 0, scope.theme.lines.indices.contains(index - 1) { parts.append((scope.theme.lines[index - 1], scope.hue(reference))) }
        guard let paint = parts.lazy.compactMap({ scope.paint(in: $0.0, $0.1) }).first else { return nil }
        if case .none = paint { return nil }
        self.paint = paint
        width = max((parts.lazy.compactMap { $0.0.number("w") }.first ?? 9525) / 12_700, 0.1)
        dash = parts.lazy.compactMap { $0.0["prstDash"]?.value }.first ?? "solid"
        switch parts.lazy.compactMap({ $0.0.string("cap") }).first {
        case "rnd": cap = .round
        case "sq": cap = .square
        default: break
        }
        if let kind = parts.lazy.compactMap({ $0.0.first(["miter", "bevel", "round"]) }).first { join = kind.name == "miter" ? .miter : kind.name == "bevel" ? .bevel : .round }
        (head, tail) = (parts.lazy.compactMap { $0.0["headEnd"] }.first, parts.lazy.compactMap { $0.0["tailEnd"] }.first)
        doubled = parts.lazy.compactMap { $0.0.string("cmpd") }.first == "dbl"
    }

    init(_ hue: Hue, _ width: Double) { (paint, self.width) = (.solid(hue), width) }

    var pattern: [CGFloat] {
        let parts: [Double] = switch dash {
        case "dot", "sysDot": dash == "dot" ? [1, 3] : [1, 1]
        case "dash": [4, 3]
        case "sysDash": [3, 1]
        case "lgDash": [8, 3]
        case "dashDot": [4, 3, 1, 3]
        case "sysDashDot": [3, 1, 1, 1]
        case "lgDashDot": [8, 3, 1, 3]
        case "lgDashDotDot": [8, 3, 1, 3, 1, 3]
        case "sysDashDotDot": [3, 1, 1, 1, 1, 1]
        default: []
        }
        return parts.map { CGFloat($0 * width) }
    }
}
