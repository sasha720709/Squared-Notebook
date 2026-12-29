import PencilKit
import SwiftUI

/// The colours of the pen, as hex.
enum Ink {
    /// What everyone begins with, for the pen and for the highlighter.
    static let all = ["000000", "2338B8", "C42B30", "1E8A4C", "E07A10"]
    static let lights = ["FFD60A", "5FE36A", "FF7AB8", "5CC8FF", "FFA23A"]

    /// The colours to choose from: with the user's own, and without those that were taken away.
    static func kept(light: Bool) -> [String] {
        let kept = UserDefaults.standard.stringArray(forKey: light ? "lights" : "inks") ?? []
        return kept.isEmpty ? (light ? lights : all) : kept
    }

    static func keep(_ colours: [String], light: Bool) { UserDefaults.standard.set(colours, forKey: light ? "lights" : "inks") }

    static func color(_ hex: String) -> UIColor {
        guard let value = UInt32(hex, radix: 16) else { return color(all[0]) }
        return UIColor(red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    static func hex(_ color: UIColor) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let parts = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", parts[0], parts[1], parts[2])
    }
}

/// How wide the pen and the highlighter write, and how much the pen feels the hand.
enum Pen {
    /// In points of the page: four are a millimetre.
    static let widths = 1.0...12.0
    static let usual = 2.4
    static let markers = 6.0...40.0
    static let marker = 18.0

    private static func number(_ key: String) -> Double? { UserDefaults.standard.object(forKey: key) as? Double }
    static var width: Double { number("pen.width") ?? usual }
    /// Pressure can be turned off. How much it does goes from 0 to 1.
    static var feels: Bool { UserDefaults.standard.object(forKey: "pen.feels") as? Bool ?? (UserDefaults.standard.string(forKey: "pen.pressure") != "off") }
    static let touch = 0.6
    /// How much more than with PencilKit alone.
    static var gain: Double { feels ? number("pen.touch") ?? touch : 0 }

    /// How hard this hand usually presses, with one more stroke of it.
    static func hand(_ force: Double) -> Double {
        let usual = number("pen.hand") ?? force, new = max(usual + (force - usual) * 0.1, 0.05)
        UserDefaults.standard.set(new, forKey: "pen.hand")
        return new
    }

    static func marker(_ color: UIColor) -> PKInkingTool {
        let range = PKInkingTool.InkType.marker.validWidthRange
        return PKInkingTool(.marker, color: color, width: min(max(number("marker.width") ?? marker, range.lowerBound), range.upperBound))
    }

    /// The fountain pen is the one whose line changes most.
    static func tool(_ color: UIColor) -> PKInkingTool {
        let much = number("pen.touch") ?? touch
        let kind: PKInkingTool.InkType = !feels ? .monoline : much < 0.25 ? .pen : .fountainPen
        let range = kind.validWidthRange
        return PKInkingTool(kind, color: color, width: min(max(width, range.lowerBound), range.upperBound))
    }
}

/// How wide the eraser may be, and what it takes away.
enum Eraser: String {
    /// What it passes over, whole strokes, or only the highlighter, so that what is written stays.
    case part, stroke, light
    static var kind: Eraser {
        get { UserDefaults.standard.string(forKey: "eraser.kind").flatMap(Eraser.init) ?? (UserDefaults.standard.bool(forKey: "eraser.light") ? .light : .part) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "eraser.kind") }
    }
    static let widths = [10.0, 32, 70]
    static let names = ["Small eraser", "Medium eraser", "Large eraser"]
    static let dots = [8.0, 14, 21]
}

/// Glass where there is glass.
struct Glass<Outline: InsettableShape>: ViewModifier {
    let shape: Outline
    /// It moves with the finger.
    var lively = false
    /// Over the page: glass takes on the white of the paper there, also when everything else is dark.
    var steady = false
    func body(content: Content) -> some View {
        if steady {
            // Without this, whatever isn't quite black or white blends with what is behind it, and where it is cut out
            // to a shape there is nothing behind it: in the dark it was gone.
            content.environment(\.backgroundMaterial, nil).background(Color.veil, in: shape).background(.regularMaterial, in: shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 0.5).allowsHitTesting(false) }
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        } else if #available(iOS 26, *) {
            content.glassEffect(lively ? .regular.interactive() : .regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape).shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
    }
}

/// What is in use or open, in a neutral gray.
struct Lit: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { content.background(.primary.opacity(on ? 0.13 : 0), in: Circle()) }
}

/// The sign of a tool. The tip of the pen and the line of the highlighter have the colour they write in.
struct ToolSign: View {
    let symbol: String
    /// As hex.
    var color: String?
    let size: Double

    var body: some View {
        let ink = color.map { Color(Ink.color($0)) } ?? .primary
        Group {
            switch symbol {
            case "pencil.tip": Nib(ink: ink, size: size)
            case "highlighter": Image(systemName: symbol).symbolRenderingMode(.palette).foregroundStyle(.primary.opacity(0.85), ink)
            default: Image(systemName: symbol).foregroundStyle(.primary.opacity(0.85))
            }
        }
        .font(.system(size: size, weight: .medium))
    }
}

/// A pen like Apple's symbol for it, which can't have a tip of another colour.
private struct Nib: View {
    let ink: Color
    let size: Double

    var body: some View {
        // Measured on the symbol at a size of 120.
        let part = size / 120, way = CGAffineTransform(scaleX: part, y: part), tip = Self.tip.applying(way)
        ZStack {
            Self.legs.applying(way).stroke(.primary.opacity(0.85), style: StrokeStyle(lineWidth: 10.6 * part, lineCap: .round, lineJoin: .round))
            tip.fill(ink)
            // Black ink is seen on a dark bar too, and white ink on a light one.
            tip.stroke(.primary.opacity(0.3), lineWidth: 0.5)
        }
        .frame(width: 100 * part, height: 132 * part)
    }

    private static let legs = Path { path in
        path.move(to: CGPoint(x: 17.3, y: 115.6))
        path.addLine(to: CGPoint(x: 27.6, y: 64))
        path.addQuadCurve(to: CGPoint(x: 33.5, y: 58.8), control: CGPoint(x: 28.8, y: 58.8))
        path.addLine(to: CGPoint(x: 65.5, y: 58.8))
        path.addQuadCurve(to: CGPoint(x: 71.4, y: 64), control: CGPoint(x: 70.2, y: 58.8))
        path.addLine(to: CGPoint(x: 81.7, y: 115.6))
    }

    private static let tip = Path { path in
        path.move(to: CGPoint(x: 27.4, y: 64.2))
        path.addLine(to: CGPoint(x: 43.8, y: 14.6))
        path.addQuadCurve(to: CGPoint(x: 49.5, y: 10.6), control: CGPoint(x: 45.4, y: 10.6))
        path.addQuadCurve(to: CGPoint(x: 55.2, y: 14.6), control: CGPoint(x: 53.6, y: 10.6))
        path.addLine(to: CGPoint(x: 71.6, y: 64.2))
        path.closeSubpath()
    }
}

/// A tool in the bar. Tapped again, each lets its choices hang down.
struct ToolButton: View {
    let desk: Desk
    let tool: Tool
    let size: Double
    @Environment(\.dock) private var dock

    var body: some View {
        let on = desk.tool == tool
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                let again = on && !desk.hanging
                desk.pick(tool)
                (desk.hanging, desk.hangs) = (again, dock)
            }
        } label: { ToolSign(symbol: symbol, color: tool == .pen ? desk.color : tool == .marker ? desk.light : nil, size: 17 * size) }
            .buttonStyle(Tap(on: on, size: size, upright: dock.upright))
            .accessibilityLabel(name)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("tool-\(tool.rawValue)")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { desk.places[tool] = $0 }
    }

    private var symbol: String {
        switch tool {
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .eraser: "eraser"
        case .lasso: desk.free ? "lasso" : "rectangle.dashed"
        case .shape: desk.shape.symbol
        case .note: Thing.Kind.note.symbol
        case .text: Thing.Kind.text.symbol
        }
    }

    private var name: String {
        switch tool {
        case .pen: "Pen"
        case .marker: "Highlighter"
        case .eraser: "Eraser"
        case .lasso: "Lasso"
        case .shape: "Shape"
        case .note: "Note"
        case .text: "Text"
        }
    }

    private struct Tap: ButtonStyle {
        let on: Bool
        let size: Double
        let upright: Bool
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .frame(width: 36 * size, height: 36 * size)
                .modifier(Lit(on: on))
                .frame(width: (upright ? 44 : 40) * size, height: (upright ? 40 : 44) * size)
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.82 : 1)
                .animation(.spring(duration: 0.35, bounce: 0.5), value: configuration.isPressed)
                .animation(.snappy(duration: 0.18), value: on)
                .modifier(Near(lift: 1.14))
        }
    }
}

/// What hangs from the tool in hand: its colours in rows and its width, or its kinds beside each other.
struct Hanging: View {
    let desk: Desk
    /// Where the free part of the screen is in the window.
    let area: CGRect
    @AppStorage("pen.width") private var width = Pen.usual
    @AppStorage("pen.feels") private var feels = Pen.feels
    @AppStorage("pen.touch") private var touch = Pen.touch
    @AppStorage("marker.width") private var marker = Pen.marker
    @State private var size = CGSize(width: 290, height: 200)

    var body: some View {
        // Notes and words have nothing to choose: their colour is in their own menu.
        if desk.hanging, desk.tool != .note, desk.tool != .text {
            choices
                .buttonStyle(Springy(depth: 0.85))
                .modifier(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), steady: true))
                .fixedSize()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .position(spot)
                .transition(.scale(scale: 0.5, anchor: UnitPoint(x: place.midX / max(area.width, 1), y: place.midY / max(area.height, 1))).combined(with: .opacity))
        }
    }

    @ViewBuilder private var choices: some View {
        switch desk.tool {
        case .pen:
            VStack(spacing: 6) {
                Palette(desk: desk, light: false)
                Dial(name: "Width", value: dial($width, Pen.widths)) { Capsule().fill(Color(Ink.color(desk.color))).frame(width: 24, height: width) }
                Dial(name: "Pressure", value: Binding { feels ? touch : 0 } set: { new in
                    feels = new > 0.03
                    if feels { touch = new }
                }) { Squeezed(much: feels ? touch : 0).fill(Color(Ink.color(desk.color))).frame(width: 24, height: 12) }
            }
            .padding(12)
        case .marker:
            VStack(spacing: 6) {
                Palette(desk: desk, light: true)
                Dial(name: "Width", value: dial($marker, Pen.markers)) { Rectangle().fill(Color(Ink.color(desk.light))).frame(width: 24, height: min(marker, 32)) }
            }
            .padding(12)
        case .eraser:
            HStack(spacing: 2) {
                Widths(desk: desk, size: CGSize(width: 42, height: 52)) {}
                Capsule().fill(.primary.opacity(0.15)).frame(width: 1.5, height: 28).padding(.horizontal, 6)
                kind("circle.dotted", "What it touches", on: desk.erases == .part) { desk.erase(.part) }
                kind("scribble", "Whole strokes", on: desk.erases == .stroke) { desk.erase(.stroke) }
                kind("highlighter", "Highlighter only", on: desk.erases == .light) { desk.erase(.light) }
            }
            .padding(6)
        case .lasso:
            HStack(spacing: 2) {
                kind("rectangle.dashed", "Rectangle", on: !desk.free) { close { desk.lasso(free: false) } }
                kind("lasso", "Freehand", on: desk.free) { close { desk.lasso(free: true) } }
            }
            .padding(6)
        case .shape:
            HStack(spacing: 2) {
                ForEach(Thing.Kind.shapes) { shape in kind(shape.symbol, shape.name, on: desk.shape == shape) { close { desk.draw(shape) } } }
            }
            .padding(6)
        case .note, .text: EmptyView()
        }
    }

    /// Thin lines get more of the way than thick ones.
    private func dial(_ width: Binding<Double>, _ range: ClosedRange<Double>) -> Binding<Double> {
        let long = range.upperBound - range.lowerBound
        return Binding { (min(max((width.wrappedValue - range.lowerBound) / long, 0), 1)).squareRoot() } set: { width.wrappedValue = ((range.lowerBound + $0 * $0 * long) * 10).rounded() / 10 }
    }

    /// Where there is only one thing to choose, it is over with that.
    private func close(_ act: () -> Void) {
        act()
        desk.hanging = false
    }

    private func kind(_ symbol: String, _ name: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy(duration: 0.25), act) } label: {
            VStack(spacing: 2) {
                ToolSign(symbol: symbol, color: symbol == "highlighter" ? desk.light : nil, size: 17).frame(height: 28)
                Text(name).font(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 8)
            .frame(minWidth: 56, minHeight: 52)
            .background(.primary.opacity(on ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The tool it hangs from, as seen from here.
    private var place: CGRect { (desk.places[desk.tool] ?? CGRect(x: area.midX, y: area.minY, width: 0, height: 0)).offsetBy(dx: -area.minX, dy: -area.minY) }

    /// On the side of the tool where the page is, and never out of the screen.
    private var spot: CGPoint {
        let half = CGSize(width: size.width / 2, height: size.height / 2), gap = 12.0
        let spot = switch desk.hangs {
        case .top: CGPoint(x: place.midX, y: place.maxY + gap + half.height)
        case .bottom: CGPoint(x: place.midX, y: place.minY - gap - half.height)
        case .left: CGPoint(x: place.maxX + gap + half.width, y: place.midY)
        case .right: CGPoint(x: place.minX - gap - half.width, y: place.midY)
        }
        return CGPoint(x: min(max(spot.x, half.width + 8), max(area.width - half.width - 8, half.width)), y: min(max(spot.y, half.height + 4), max(area.height - half.height - 8, half.height)))
    }
}

/// The colours in rows, with the user's own among them. The last two places add one and take some away.
private struct Palette: View {
    let desk: Desk
    /// For the highlighter.
    let light: Bool
    @State private var taking = false
    @State private var plus = CGRect.zero
    private static let step = 42.0

    var body: some View {
        let all = light ? desk.lights : desk.inks, now = light ? desk.light : desk.color
        Rows(across: 6, step: Self.step) {
            ForEach(all, id: \.self) { hex in
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        if taking { desk.remove(hex, light: light) } else if light { desk.highlight(hex) } else { desk.paint(hex) }
                    }
                } label: {
                    Dot(color: Color(Ink.color(hex)), on: hex == now && !taking)
                        .overlay(alignment: .topTrailing) {
                            if taking, all.count > 1 {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .red).font(.system(size: 15, weight: .bold)).offset(x: 5, y: -5)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .frame(width: Self.step, height: Self.step).contentShape(Rectangle())
                }
                .accessibilityLabel("\(taking ? "Remove colour" : light ? "Highlighter" : "Colour") \((all.firstIndex(of: hex) ?? 0) + 1)")
                .transition(.scale.combined(with: .opacity))
            }
            Button {
                if taking { return withAnimation(.snappy(duration: 0.25)) { desk.restore(light: light) } }
                var last: String?
                Colours.ask(from: now, at: plus) { new in withAnimation(.snappy(duration: 0.25)) { last = desk.add(new, for: last, light: light) } }
            } label: { sign(taking ? "arrow.counterclockwise" : "plus") }
                .accessibilityLabel(taking ? "Bring back the first colours" : "Add a colour")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { plus = $0 }
            Button { withAnimation(.snappy(duration: 0.25)) { taking.toggle() } } label: { sign(taking ? "checkmark" : "minus") }
                .accessibilityLabel(taking ? "Done" : "Remove colours")
        }
    }

    private func sign(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
            .frame(width: 26, height: 26).background(.primary.opacity(0.09), in: Circle())
            .frame(width: Self.step, height: Self.step).contentShape(Rectangle())
    }
}

/// Places of the same size, in rows.
private struct Rows: Layout {
    let across: Int
    let step: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: step * Double(across), height: step * (Double(subviews.count) / Double(across)).rounded(.up))
    }

    func placeSubviews(in box: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, one) in subviews.enumerated() {
            one.place(at: CGPoint(x: box.minX + step * Double(index % across), y: box.minY + step * Double(index / across)), proposal: ProposedViewSize(width: step, height: step))
        }
    }
}

/// A slider with its name before it, and behind it what it makes, on paper.
private struct Dial<Sample: View>: View {
    let name: String
    @Binding var value: Double
    @ViewBuilder let sample: Sample

    var body: some View {
        HStack(spacing: 10) {
            Text(name).font(.footnote.weight(.medium)).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            Slider(value: $value, in: 0...1) { Text(name) }.accessibilityIdentifier("dial-" + name.lowercased())
            sample.frame(width: 34, height: 34)
                .background(.white, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 1) }
        }
        .frame(width: 252, height: 40)
    }
}

/// A line that was pressed harder in its middle.
private struct Squeezed: Shape {
    let much: Double
    func path(in box: CGRect) -> Path {
        let thin = box.height * (0.5 - 0.36 * much) / 2, thick = box.height * (0.5 + 0.5 * much) / 2, y = box.midY
        return Path { path in
            path.move(to: CGPoint(x: box.minX, y: y - thin))
            path.addCurve(to: CGPoint(x: box.maxX, y: y - thin), control1: CGPoint(x: box.width * 0.35, y: y - thick * 1.33), control2: CGPoint(x: box.width * 0.65, y: y - thick * 1.33))
            path.addLine(to: CGPoint(x: box.maxX, y: y + thin))
            path.addCurve(to: CGPoint(x: box.minX, y: y + thin), control1: CGPoint(x: box.width * 0.65, y: y + thick * 1.33), control2: CGPoint(x: box.width * 0.35, y: y + thick * 1.33))
            path.closeSubpath()
        }
    }
}

/// A colour to choose, with a ring around the one in use.
private struct Dot: View {
    let color: Color
    let on: Bool

    var body: some View {
        Circle().fill(color).strokeBorder(.primary.opacity(0.2), lineWidth: 1).frame(width: 26, height: 26)
            .overlay { Circle().strokeBorder(.primary.opacity(on ? 0.7 : 0), lineWidth: 2.5).frame(width: 36, height: 36) }
            .contentShape(Rectangle())
    }
}

/// The widths of the eraser, as dots.
private struct Widths: View {
    let desk: Desk
    let size: CGSize
    let done: () -> Void

    var body: some View {
        ForEach(Eraser.widths.indices, id: \.self) { index in
            let on = desk.tool == .eraser && desk.eraser == Eraser.widths[index]
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    desk.erase(width: Eraser.widths[index])
                    done()
                }
            } label: {
                Circle().fill(.primary.opacity(on ? 0.75 : 0.5))
                    .frame(width: Eraser.dots[index], height: Eraser.dots[index])
                    .frame(width: 36, height: 36)
                    .modifier(Lit(on: on))
                    .frame(width: size.width, height: size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Eraser.names[index])
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

/// Opens at the tip of a squeezed Pencil Pro: three colours and the eraser, whose widths
/// come out when it is tapped. A choice closes it, and so does writing on.
struct SqueezeMenu: View {
    let desk: Desk
    /// Where the free part of the screen is in the window.
    let area: CGRect

    var body: some View {
        if let tip = desk.squeezed {
            Menu(desk: desk)
                .modifier(Place(tip: CGPoint(x: tip.x - area.minX, y: tip.y - area.minY), area: area.size))
        }
    }

    private struct Menu: View {
        let desk: Desk
        @State private var widths = false
        private static let button = 44.0

        var body: some View {
            HStack(spacing: 2) {
                ForEach(desk.quick, id: \.self) { hex in
                    Button {
                        desk.paint(hex)
                        desk.closeMenu()
                    } label: {
                        Dot(color: Color(Ink.color(hex)), on: desk.tool == .pen && desk.color == hex)
                            .frame(width: Self.button, height: Self.button)
                    }
                    .accessibilityLabel("Ink \((desk.quick.firstIndex(of: hex) ?? 0) + 1)")
                }
                Capsule().fill(.primary.opacity(0.15)).frame(width: 1.5, height: 24).padding(.horizontal, 5)
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
                        desk.pick(.eraser)
                        widths = true
                    }
                } label: {
                    Image(systemName: "eraser").font(.system(size: 19, weight: .medium)).foregroundStyle(.primary.opacity(0.85))
                        .frame(width: 38, height: 38)
                        .modifier(Lit(on: desk.tool == .eraser))
                        .frame(width: Self.button, height: Self.button)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Eraser width")
                if widths {
                    Widths(desk: desk, size: CGSize(width: 38, height: Self.button)) { desk.closeMenu() }
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                if let spot = desk.pasting {
                    Capsule().fill(.primary.opacity(0.15)).frame(width: 1.5, height: 24).padding(.horizontal, 5)
                    Button {
                        desk.closeMenu()
                        desk.paste(at: spot)
                    } label: {
                        Image(systemName: "doc.on.clipboard").font(.system(size: 18, weight: .medium)).foregroundStyle(.primary.opacity(0.85))
                            .frame(width: Self.button, height: Self.button).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Paste")
                }
            }
            .buttonStyle(Press())
            .padding(5)
            .modifier(Glass(shape: Capsule(), steady: true))
            .onAppear { widths = desk.tool == .eraser }
        }
    }

    private struct Press: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.82 : 1)
                .animation(.spring(duration: 0.35, bounce: 0.5), value: configuration.isPressed)
        }
    }

    /// Above the tip, inside the screen, and grown out of the tip.
    private struct Place: ViewModifier {
        let tip: CGPoint
        let area: CGSize
        @State private var size = CGSize(width: 240, height: 54)

        func body(content: Content) -> some View {
            let half = CGSize(width: size.width / 2 + 10, height: size.height / 2 + 8)
            let above = tip.y - half.height - 22
            let spot = CGPoint(x: min(max(tip.x, half.width), area.width - half.width),
                               y: above > half.height ? above : tip.y + half.height + 30)
            content
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .position(spot)
                .transition(.scale(scale: 0.4, anchor: UnitPoint(x: tip.x / max(area.width, 1), y: tip.y / max(area.height, 1))).combined(with: .opacity))
        }
    }
}
