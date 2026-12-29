import CoreText
import Foundation

/// Finds the fonts of a presentation, or what comes closest to them here.
enum Letters {
    /// Fonts with exactly the widths of Calibri and Cambria come with the app: with others the
    /// lines would break elsewhere.
    private static let ready: Void = {
        for name in ["Sans-Regular", "Sans-Bold", "Sans-Italic", "Sans-BoldItalic", "Book-Regular", "Book-Bold", "Book-Italic", "Book-BoldItalic"] {
            if let file = Bundle.main.url(forResource: "SqSlide" + name, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) }
        }
    }()

    private static let sans = "Sq Slide Sans", book = "Sq Slide Book"
    /// What stands in for a font, and how wide it is drawn.
    private static let others: [String: (String, Double)] = [
        "calibri": (sans, 1), "calibri light": (sans, 1), "carlito": (sans, 1), "cambria": (book, 1), "caladea": (book, 1), "cambria math": ("STIX Two Text", 1),
        "aptos": ("Helvetica Neue", 0.97), "aptos display": ("Helvetica Neue", 0.95), "segoe ui": ("Helvetica Neue", 0.98), "tahoma": ("Verdana", 0.87), "corbel": (sans, 1.02), "candara": (sans, 1.03),
        "consolas": ("Menlo", 0.913), "lucida console": ("Menlo", 1), "courier": ("Courier New", 1), "century gothic": ("Avenir Next", 1.02), "franklin gothic book": ("Helvetica Neue", 0.93),
        "garamond": ("Times New Roman", 0.95), "book antiqua": ("Palatino", 1), "palatino linotype": ("Palatino", 1), "constantia": ("Georgia", 0.95), "century": ("Times New Roman", 1.06), "century schoolbook": ("Georgia", 1),
        "arial narrow": ("Arial", 0.82), "helvetica": ("Helvetica", 1), "comic sans ms": ("Chalkboard SE", 0.98), "roboto": ("Helvetica Neue", 0.98), "open sans": ("Helvetica Neue", 1.04), "lato": (sans, 1.03),
        "david": ("Times New Roman", 0.95), "frankruehl": ("Times New Roman", 0.95), "miriam": ("Arial", 0.95), "gisha": ("Arial", 1), "levenim mt": ("Arial", 1.05), "narkisim": ("Times New Roman", 0.92), "symbol": ("Times New Roman", 1),
        "cmr10": ("STIX Two Text", 1), "latin modern math": ("STIX Two Text", 1), "source sans pro": (sans, 1), "source code pro": ("Menlo", 1), "impact": ("Impact", 1),
    ]

    private static let lock = NSLock()
    private static var found: [String: Bool] = [:]
    private static var made: [String: CTFont] = [:]

    static func exists(_ name: String) -> Bool {
        _ = ready
        return lock.withLock {
            if let known = found[name] { return known }
            let font = CTFontCreateWithName(name as CFString, 12, nil)
            let there = [CTFontCopyPostScriptName(font), CTFontCopyFamilyName(font), CTFontCopyFullName(font)].contains { ($0 as String).caseInsensitiveCompare(name) == .orderedSame }
            found[name] = there
            return there
        }
    }

    static func font(_ name: String, _ size: Double, bold: Bool = false, italic: Bool = false) -> CTFont {
        let key = "\(name)|\(size)|\(bold)|\(italic)"
        if let known = lock.withLock({ made[key] }) { return known }
        var (family, wide) = others[name.lowercased()] ?? (name, 1)
        if name.isEmpty || !exists(family) { (family, wide) = ("Arial", 1) }
        var shape = CGAffineTransform(scaleX: wide, y: 1), traits: CTFontSymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        let plain = CTFontCreateWithName(family as CFString, size, nil)
        var font = traits.isEmpty ? plain : CTFontCreateCopyWithSymbolicTraits(plain, size, nil, traits, [.traitBold, .traitItalic]) ?? plain
        // Slanted by hand where the font has no italic.
        if italic, !CTFontGetSymbolicTraits(font).contains(.traitItalic) {
            font = bold ? CTFontCreateCopyWithSymbolicTraits(plain, size, nil, .traitBold, .traitBold) ?? plain : plain
            shape.c = 0.2
        }
        if !shape.isIdentity { font = CTFontCreateCopyWithAttributes(font, size, &shape, nil) }
        lock.withLock { made[key] = font }
        return font
    }

    /// Letters that are written from right to left.
    static func backwards(_ letter: Unicode.Scalar) -> Bool { (0x590...0x8FF).contains(letter.value) || (0xFB1D...0xFDFF).contains(letter.value) || (0xFE70...0xFEFE).contains(letter.value) }

    /// Signs of the fonts Symbol and Wingdings, in the letters that every font has.
    static func plain(_ text: String, in font: String) -> String {
        let table: [UInt32: String]
        switch font.lowercased() {
        case "symbol": table = symbols
        case "wingdings": table = dings
        case "wingdings 2": table = [0x50: "✓", 0x52: "☑", 0x97: "●", 0xA1: "■", 0xA3: "□", 0x4F: "✗"]
        case "wingdings 3": table = [0x7D: "▶", 0x75: "▲", 0x80: "◀", 0x84: "◢"]
        case "webdings": table = [0x34: "▶", 0x33: "◀", 0x61: "✓", 0x3D: "●", 0x67: "■", 0x6E: "●"]
        default: return text
        }
        return text.unicodeScalars.map { letter in
            let v = letter.value, code = (0xF000...0xF0FF).contains(v) ? v - 0xF000 : v
            return code < 0x100 ? table[code] ?? (v == code || code < 0x80 ? String(Unicode.Scalar(code) ?? letter) : "•") : String(letter)
        }.joined()
    }

    private static let dings: [UInt32: String] = [
        0xA7: "▪", 0xD8: "➢", 0xFC: "✓", 0xFB: "✗", 0xFE: "☑", 0xFD: "☒", 0xA8: "◻", 0x71: "❑", 0x6F: "□", 0x72: "❒", 0x76: "❖", 0x6C: "●", 0x6E: "■", 0x75: "◆", 0x77: "⬥", 0x73: "⧫", 0x9F: "•", 0x9E: "·",
        0xE0: "→", 0xDF: "←", 0xE1: "↑", 0xE2: "↓", 0xF3: "⬄", 0xE8: "➔", 0xE7: "⇐", 0xF0: "⇨", 0xEF: "⇦", 0xF1: "⇧", 0xF2: "⇩", 0x4A: "☺", 0x4B: "😐", 0x4C: "☹", 0xAB: "★", 0xA1: "○", 0xA4: "◉", 0x46: "☞", 0x45: "☜", 0x20: " ",
        0x8C: "❶", 0x8D: "❷", 0x8E: "❸", 0x8F: "❹", 0x90: "❺", 0x91: "❻", 0x81: "①", 0x82: "②", 0x83: "③", 0x84: "④", 0x85: "⑤", 0x86: "⑥", 0x22: "✂", 0x28: "☎", 0x2A: "✉", 0x36: "⌛", 0x4E: "☠", 0x52: "☼", 0x54: "❄",
    ]

    static let symbols: [UInt32: String] = {
        var all: [UInt32: String] = [:]
        for (start, signs) in [
            (0x22, "∀"), (0x24, "∃"), (0x27, "∍"), (0x2A, "∗"), (0x2D, "−"), (0x40, "≅ΑΒΧΔΕΦΓΗΙϑΚΛΜΝΟΠΘΡΣΤΥςΩΞΨΖ"), (0x5C, "∴"), (0x5E, "⊥"), (0x60, "‾αβχδεφγηιϕκλμνοπθρστυϖωξψζ{|}∼"),
            (0xA1, "ϒ′≤⁄∞ƒ♣♦♥♠↔←↑→↓°±″≥×∝∂•÷≠≡≈…⏐⎯↵ℵℑℜ℘⊗⊕∅∩∪⊃⊇⊄⊂⊆∈∉∠∇®©™∏√⋅¬∧∨⇔⇐⇑⇒⇓◊〈®©™∑⎛⎜⎝⎡⎢⎣⎧⎨⎩⎪"), (0xF1, "〉∫⌠⎮⌡⎞⎟⎠⎤⎥⎦⎫⎬⎭"),
        ] as [(UInt32, String)] {
            for (index, sign) in signs.unicodeScalars.enumerated() { all[start + UInt32(index)] = String(sign) }
        }
        return all
    }()
}
