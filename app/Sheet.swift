import SwiftUI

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

    static var grayUsual: Bool {
        get { UserDefaults.standard.bool(forKey: "sheet.gray") }
        set { UserDefaults.standard.set(newValue, forKey: "sheet.gray") }
    }

    /// The colours of the lines: blue, or gray.
    static func thin(_ gray: Bool) -> UIColor { gray ? UIColor(white: 0.83, alpha: 1) : UIColor(red: 0.79, green: 0.85, blue: 0.93, alpha: 1) }
    static func strong(_ gray: Bool) -> UIColor { gray ? UIColor(white: 0.65, alpha: 1) : UIColor(red: 0.6, green: 0.69, blue: 0.84, alpha: 1) }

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

    func draw(_ size: CGSize, in context: CGContext, gray: Bool, line: Double = 0.6) {
        let (thin, strong) = paths(size)
        context.addPath(thin)
        context.setStrokeColor((self == .music ? Self.strong(gray) : Self.thin(gray)).cgColor)
        context.setLineWidth(line)
        context.strokePath()
        context.addPath(strong)
        context.setFillColor(Self.strong(gray).cgColor)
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
                    Button { desk.lay(sheet, gray: desk.gray) } label: { SheetTile(sheet: sheet, gray: desk.gray, on: desk.sheet == sheet) }
                        .accessibilityLabel(sheet.name)
                        .accessibilityIdentifier("sheet-" + sheet.rawValue)
                }
            }
            HStack(spacing: 6) {
                Text("Lines and dots").font(.subheadline)
                Spacer()
                colour(gray: true)
                colour(gray: false)
            }
            Button { desk.lay(desk.sheet, gray: desk.gray, everywhere: true) } label: {
                Text("Use on every page").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 40)
                    .background(.primary.opacity(0.08), in: Capsule()).contentShape(Capsule())
            }
            .accessibilityIdentifier("everywhere")
        }
        .buttonStyle(Springy(depth: 0.94, lift: 1))
        .padding(20)
        .frame(width: 386)
        .asRead()
        .sensoryFeedback(.selection, trigger: [desk.sheet.rawValue, String(desk.gray)])
    }

    private func colour(gray: Bool) -> some View {
        let on = desk.gray == gray
        return Button { desk.lay(desk.sheet, gray: gray) } label: {
            HStack(spacing: 7) {
                Circle().fill(Color(Sheet.strong(gray))).frame(width: 16, height: 16)
                Text(gray ? "Gray" : "Blue").font(.subheadline)
            }
            .padding(.horizontal, 12).frame(minHeight: 36)
            .background(.primary.opacity(on ? 0.12 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct SheetTile: View {
    let sheet: Sheet
    let gray: Bool
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        VStack(spacing: 6) {
            SwiftUI.Canvas { context, size in
                context.withCGContext { draw(size, in: $0) }
            }
            .aspectRatio(Paper.size.width / Paper.size.height, contentMode: .fit)
            .background(.white)
            .clipShape(shape)
            .overlay { shape.strokeBorder(on ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: on ? 3 : 1) }
            Text(sheet.name).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
        }
        .contentShape(Rectangle())
    }

    /// Of most only the upper left part, or lines this thin would all run together.
    private func draw(_ size: CGSize, in context: CGContext) {
        let whole = sheet == .cornell || sheet == .halves
        let scale = size.width / (Paper.size.width * (whole ? 1 : 0.5))
        context.scaleBy(x: scale, y: scale)
        sheet.draw(Paper.size, in: context, gray: gray, line: 0.8 / scale)
    }
}
