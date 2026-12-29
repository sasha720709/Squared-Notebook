import SwiftUI

/// What is printed on a page that is still empty.
enum Sheet: String, Codable, CaseIterable, Identifiable {
    case squares, lines, dots, blank, cornell, halves, tasks, music
    var id: String { rawValue }

    /// One that only a newer version knows is squared here.
    init(from decoder: Decoder) throws { self = Sheet(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .squares }

    var name: String {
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

    static let thin = UIColor(red: 0.79, green: 0.85, blue: 0.93, alpha: 1)
    static let strong = UIColor(red: 0.6, green: 0.69, blue: 0.84, alpha: 1)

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

    func draw(_ size: CGSize, in context: CGContext, line: Double = 0.6) {
        let (thin, strong) = paths(size)
        context.addPath(thin)
        context.setStrokeColor((self == .music ? Self.strong : Self.thin).cgColor)
        context.setLineWidth(line)
        context.strokePath()
        context.addPath(strong)
        context.setFillColor(Self.strong.cgColor)
        context.fillPath()
    }
}

/// The templates in small. New pages take the one of the page before them.
struct SheetPicker: View {
    let desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var all = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 18)], spacing: 18) {
                    ForEach(Sheet.allCases) { sheet in
                        let on = desk.sheet == sheet
                        Button {
                            desk.lay(sheet, everywhere: all)
                            dismiss()
                        } label: {
                            VStack(spacing: 8) {
                                Canvas { context, size in
                                    context.withCGContext { context in
                                        // The upper left part, or lines this thin would all run together.
                                        let part = sheet == .cornell || sheet == .halves ? 1.0 : 0.5, scale = size.width / (Paper.size.width * part)
                                        context.scaleBy(x: scale, y: scale)
                                        sheet.draw(Paper.size, in: context, line: 0.8 / scale)
                                    }
                                }
                                .aspectRatio(Paper.size.width / Paper.size.height, contentMode: .fit)
                                .background(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.black.opacity(0.12)), lineWidth: on ? 3 : 1) }
                                Text(sheet.name).font(.footnote.weight(on ? .semibold : .regular))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(sheet.name)
                        .accessibilityIdentifier("sheet-" + sheet.rawValue)
                    }
                }
                .padding(20)
                Toggle("On every page of this notebook", isOn: $all).padding(.horizontal, 20).padding(.bottom, 24)
            }
            .navigationTitle("Template").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
