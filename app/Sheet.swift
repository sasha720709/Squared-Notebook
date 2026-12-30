import PencilKit
import SwiftUI

/// The colour of a page: white with gray or blue lines, or dark.
enum Tint: String, CaseIterable, Identifiable {
    case gray, blue, dark
    var id: String { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .gray: "Gray"
        case .blue: "Blue"
        case .dark: LocalizedStringResource("paper.dark", defaultValue: "Dark")
        }
    }

    /// The page itself.
    var ground: UIColor { self == .dark ? UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1) : .white }

    /// The lines that are printed on it.
    var thin: UIColor {
        switch self {
        case .gray: UIColor(white: 0.83, alpha: 1)
        case .blue: UIColor(red: 0.79, green: 0.85, blue: 0.93, alpha: 1)
        case .dark: UIColor(white: 0.24, alpha: 1)
        }
    }

    var strong: UIColor {
        switch self {
        case .gray: UIColor(white: 0.65, alpha: 1)
        case .blue: UIColor(red: 0.6, green: 0.69, blue: 0.84, alpha: 1)
        case .dark: UIColor(white: 0.42, alpha: 1)
        }
    }

    /// For new notebooks: the last one that was chosen.
    static var usual: Tint {
        get { UserDefaults.standard.string(forKey: "sheet.tint").flatMap(Tint.init) ?? (UserDefaults.standard.bool(forKey: "sheet.gray") ? .gray : .blue) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "sheet.tint") }
    }
}

/// Ink is always kept the way it looks on white. On dark paper PencilKit turns it around while it draws, black into
/// white, and whatever the app draws itself does the same. So a page can go from white to dark and back.
extension Ink {
    static func color(_ hex: String, dark: Bool) -> UIColor { seen(color(hex), dark) }
    static func seen(_ color: UIColor, _ dark: Bool) -> UIColor { dark ? PKInkingTool.convertColor(color, from: .light, to: .dark) : color }
    /// What has to be kept so that a colour looks like this.
    static func kept(_ color: UIColor, dark: Bool) -> UIColor { dark ? PKInkingTool.convertColor(color, from: .dark, to: .light) : color }
    /// The highlighter on a dark canvas. PencilKit would make it dark and lay it over white writing, which would be gone.
    /// There it shows the colour it has on white, but lets through what is under it.
    static func marker(_ color: UIColor) -> UIColor { kept(color, dark: true).withAlphaComponent(min(0.6, 0.34 / max(Tone.bright(color), 0.01))) }

    /// All that was highlighted, for a canvas that is dark or white. What lets something through is made for a dark one.
    static func fit(_ drawing: PKDrawing, dark: Bool) -> PKDrawing {
        var strokes = drawing.strokes, other = false
        for index in strokes.indices where strokes[index].ink.inkType == .marker {
            let old = strokes[index].ink.color, clear = old.cgColor.alpha < 0.95
            guard clear != dark else { continue }
            strokes[index].ink = PKInk(.marker, color: dark ? marker(old) : color(hex(seen(old.withAlphaComponent(1), true))))
            other = true
        }
        return other ? PKDrawing(strokes: strokes) : drawing
    }

    /// What the app itself marks something with on a page.
    static func mark(_ dark: Bool) -> UIColor { dark ? UIColor(red: 0.55, green: 0.65, blue: 1, alpha: 1) : UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1) }
}

extension EnvironmentValues {
    /// The open page is dark: the tools show the colours that they write in there.
    @Entry var dusk = false
}

extension Notebook {
    /// The paper that was chosen for a page, also if a print covers it.
    func tint(_ page: UUID) -> Tint { darks?.contains(page.uuidString) == true ? .dark : grays?.contains(page.uuidString) == true ? .gray : .blue }
    /// Prints and whiteboards stay white.
    func dark(_ page: UUID) -> Bool { tint(page) == .dark && print(page) == nil && !isBoard }

    mutating func lay(_ tint: Tint, on page: String) {
        var grays = grays ?? [], darks = darks ?? []
        if tint == .gray { grays.insert(page) } else { grays.remove(page) }
        if tint == .dark { darks.insert(page) } else { darks.remove(page) }
        (self.grays, self.darks) = (grays.isEmpty ? nil : grays, darks.isEmpty ? nil : darks)
    }
}

/// What is printed on a page that is still empty.
enum Sheet: String, Codable, CaseIterable, Identifiable {
    case blank, dots, squares, lines, cornell, halves, tasks, music
    var id: String { rawValue }

    /// One that only a newer version knows is squared here.
    init(from decoder: Decoder) throws { self = Sheet(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .squares }

    var name: String { String(localized: label) }
    private var label: LocalizedStringResource {
        switch self {
        case .squares: "Squares"
        case .lines: "Lines"
        case .dots: "Dots"
        case .blank: "Blank"
        case .cornell: "Cornell"
        case .halves: "Two halves"
        case .tasks: "To do"
        case .music: "Music"
        }
    }

    /// For new notebooks: the last one that was chosen.
    static var usual: Sheet {
        get { UserDefaults.standard.string(forKey: "sheet").flatMap(Sheet.init) ?? .squares }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "sheet") }
    }

    /// The thin lines, and what is filled: dots and the stronger lines.
    func paths(_ size: CGSize) -> (thin: CGPath, strong: CGPath) {
        let thin = CGMutablePath(), strong = CGMutablePath()
        func across(_ y: Double, from x: Double = 0, to end: Double? = nil) {
            thin.move(to: CGPoint(x: x, y: y))
            thin.addLine(to: CGPoint(x: end ?? size.width, y: y))
        }
        func grid() {
            for x in stride(from: 20.0, to: size.width, by: 20) {
                thin.move(to: CGPoint(x: x, y: 0))
                thin.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 20.0, to: size.height, by: 20) { across(y) }
        }
        switch self {
        case .squares: grid()
        case .lines: for y in stride(from: 96.0, to: size.height - 20, by: 32) { across(y) }
        case .dots:
            for y in stride(from: 20.0, to: size.height, by: 20) {
                for x in stride(from: 20.0, to: size.width, by: 20) { strong.addEllipse(in: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2)) }
            }
        case .blank: break
        case .cornell:
            let foot = size.height - 220
            for y in stride(from: 128.0, to: foot - 10, by: 32) { across(y, from: 232) }
            strong.addRect(CGRect(x: 0, y: 95, width: size.width, height: 1.6))
            strong.addRect(CGRect(x: 231, y: 95, width: 1.6, height: foot - 95))
            strong.addRect(CGRect(x: 0, y: foot, width: size.width, height: 1.6))
        case .halves:
            grid()
            strong.addRect(CGRect(x: size.width / 2 - 1, y: 0, width: 2, height: size.height))
        case .tasks:
            for y in stride(from: 116.0, to: size.height - 30, by: 44) {
                across(y, from: 96, to: size.width - 48)
                strong.addPath(CGPath(roundedRect: CGRect(x: 54, y: y - 25, width: 22, height: 22), cornerWidth: 5, cornerHeight: 5, transform: nil).copy(strokingWithWidth: 1.6, lineCap: .butt, lineJoin: .round, miterLimit: 1))
            }
        case .music:
            for top in stride(from: 90.0, to: size.height - 80, by: 104) { for line in 0..<5 { across(top + Double(line) * 10, from: 40, to: size.width - 40) } }
        }
        return (thin, strong)
    }

    func draw(_ size: CGSize, in context: CGContext, _ tint: Tint, line: Double = 0.6) {
        let (thin, strong) = paths(size)
        context.addPath(thin)
        context.setStrokeColor((self == .music ? tint.strong : tint.thin).cgColor)
        context.setLineWidth(line)
        context.strokePath()
        context.addPath(strong)
        context.setFillColor(tint.strong.cgColor)
        context.fillPath()
    }
}

/// The paper of the open page: what is printed on it, and in which colour. New pages take it from the page before them.
struct SheetPicker: View {
    let desk: Desk

    var body: some View {
        VStack(spacing: 18) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(76), spacing: 14), count: 4), spacing: 14) {
                ForEach(Sheet.allCases) { sheet in
                    Button { desk.lay(sheet, desk.tint) } label: { SheetTile(sheet: sheet, tint: desk.tint, on: desk.sheet == sheet) }
                        .accessibilityLabel(sheet.name)
                        .accessibilityIdentifier("sheet-" + sheet.rawValue)
                }
            }
            HStack(spacing: 6) { ForEach(Tint.allCases) { colour($0) } }
            Button { desk.lay(desk.sheet, desk.tint, everywhere: true) } label: {
                Text("Use on every page").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 40)
                    .background(.primary.opacity(0.08), in: Capsule()).contentShape(Capsule())
            }
            .accessibilityIdentifier("everywhere")
        }
        .buttonStyle(Springy(depth: 0.94, lift: 1))
        .padding(20)
        .frame(width: 386)
        .asRead()
        .sensoryFeedback(.selection, trigger: [desk.sheet.rawValue, desk.tint.rawValue])
    }

    private func colour(_ tint: Tint) -> some View {
        let on = desk.tint == tint
        return Button { desk.lay(desk.sheet, tint) } label: {
            HStack(spacing: 7) {
                Circle().fill(Color(tint == .dark ? tint.ground : tint.strong)).strokeBorder(.primary.opacity(tint == .dark ? 0.35 : 0), lineWidth: 1).frame(width: 16, height: 16)
                Text(tint.name).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 36)
            .background(Color.lit.opacity(on ? 0.12 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("tint-" + tint.rawValue)
    }
}

private struct SheetTile: View {
    let sheet: Sheet
    let tint: Tint
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        VStack(spacing: 6) {
            SwiftUI.Canvas { context, size in
                context.withCGContext { draw(size, in: $0) }
            }
            .aspectRatio(Paper.size.width / Paper.size.height, contentMode: .fit)
            .background(Color(tint.ground))
            .clipShape(shape)
            .overlay { shape.strokeBorder(on ? Color.vivid : Color.primary.opacity(0.12), lineWidth: on ? 3 : 1) }
            Text(sheet.name).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
        }
        .contentShape(Rectangle())
    }

    /// Of most only the upper left part, or lines this thin would all run together.
    private func draw(_ size: CGSize, in context: CGContext) {
        let whole = sheet == .cornell || sheet == .halves
        let scale = size.width / (Paper.size.width * (whole ? 1 : 0.5))
        context.scaleBy(x: scale, y: scale)
        sheet.draw(Paper.size, in: context, tint, line: 0.8 / scale)
    }
}
