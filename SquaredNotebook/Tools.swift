import PencilKit
import SwiftUI

/// The colours of the pen, as hex.
enum Ink {
    static let all = ["000000", "2338B8", "C42B30", "1E8A4C", "E07A10"]
    /// The colours of the highlighter.
    static let lights = ["FFD60A", "5FE36A", "FF7AB8", "5CC8FF", "FFA23A"]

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
            content.background(Color.veil, in: shape).background(.regularMaterial, in: shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 0.5).allowsHitTesting(false) }
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        } else if #available(iOS 26, *) {
            content.glassEffect(lively ? .regular.interactive() : .regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape).shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
    }
}

/// A tool in the bar. The pen wears its colour. Tapped again, each lets its choices hang down:
/// colours, widths, or a rectangle and a free line.
struct ToolButton: View {
    let desk: Desk
    let tool: Tool
    let size: Double

    var body: some View {
        let on = desk.tool == tool
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                let again = on && !desk.hanging
                desk.pick(tool)
                desk.hanging = again
            }
        } label: { Image(systemName: symbol) }
            .buttonStyle(Tap(on: on, color: tool == .pen ? Color(Ink.color(desk.color)) : tool == .marker ? Color(Ink.color(desk.light)) : .accentColor, dark: tool == .marker, size: size))
            .accessibilityLabel(name)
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
        let color: Color
        /// The sign is dark, because the colour behind it is light.
        let dark: Bool
        let size: Double
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 17 * size, weight: .medium))
                .foregroundStyle(on && !dark ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.85)))
                .frame(width: 36 * size, height: 36 * size)
                .background(on ? AnyShapeStyle(color) : AnyShapeStyle(.clear), in: Circle())
                .overlay { Circle().strokeBorder(.primary.opacity(on ? 0.2 : 0), lineWidth: 1) }
                .frame(width: 40 * size, height: 44 * size)
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.82 : 1)
                .animation(.spring(duration: 0.35, bounce: 0.5), value: configuration.isPressed)
                .animation(.snappy(duration: 0.18), value: on)
                .modifier(Near(lift: 1.14))
        }
    }
}

/// What hangs below the tool in hand: its choices, one under the other.
struct Hanging: View {
    let desk: Desk
    /// Where the free part of the screen is in the window.
    let area: CGRect
    private static let step = 42.0

    var body: some View {
        // Notes and words have nothing to choose: their colour is in their own menu.
        if desk.hanging, desk.tool != .note, desk.tool != .text {
            VStack(spacing: 0) {
                switch desk.tool {
                case .eraser:
                    Widths(desk: desk, size: CGSize(width: 44, height: Self.step)) { desk.hanging = false }
                    Capsule().fill(.primary.opacity(0.15)).frame(width: 24, height: 1.5).padding(.vertical, 5)
                    kind("circle.dotted", "Erase what it touches", on: desk.erases == .part) { desk.erase(.part) }
                    kind("scribble", "Erase whole strokes", on: desk.erases == .stroke) { desk.erase(.stroke) }
                    kind("highlighter", "Erase only the highlighter", on: desk.erases == .light) { desk.erase(.light) }
                case .lasso:
                    kind("rectangle.dashed", "Rectangle", on: !desk.free) { desk.lasso(free: false) }
                    kind("lasso", "Freehand", on: desk.free) { desk.lasso(free: true) }
                case .shape:
                    ForEach(Thing.Kind.shapes) { shape in kind(shape.symbol, shape.name, on: desk.shape == shape) { desk.draw(shape) } }
                case .marker:
                    ForEach(Ink.lights, id: \.self) { hex in
                        Button {
                            withAnimation(.snappy(duration: 0.25)) {
                                desk.highlight(hex)
                                desk.hanging = false
                            }
                        } label: { Dot(color: Color(Ink.color(hex)), on: desk.light == hex).frame(width: 44, height: Self.step).contentShape(Rectangle()) }
                            .accessibilityLabel("Highlighter \((Ink.lights.firstIndex(of: hex) ?? 0) + 1)")
                    }
                    tune("Highlighter width")
                case .pen:
                    ForEach(Ink.all, id: \.self) { hex in
                        Button {
                            withAnimation(.snappy(duration: 0.25)) {
                                desk.paint(hex)
                                desk.hanging = false
                            }
                        } label: { Dot(color: Color(Ink.color(hex)), on: desk.color == hex).frame(width: 44, height: Self.step).contentShape(Rectangle()) }
                            .accessibilityLabel("Colour \((Ink.all.firstIndex(of: hex) ?? 0) + 1)")
                    }
                    Button {
                        desk.hanging = false
                        Colours.ask(from: desk.color, at: desk.places[.pen] ?? .zero) { desk.paint($0) }
                    } label: { Rainbow(color: Ink.all.contains(desk.color) ? nil : Color(Ink.color(desk.color))).frame(width: 44, height: Self.step).contentShape(Rectangle()) }
                        .accessibilityLabel("Other colour")
                    tune("Pen width")
                case .note, .text: EmptyView()
                }
            }
            .buttonStyle(Springy(depth: 0.85))
            .padding(.vertical, 4)
            .modifier(Glass(shape: Capsule(), steady: true))
            .padding(.leading, max(0, middle - area.minX - 22)).padding(.top, below)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.scale(scale: 0.5, anchor: UnitPoint(x: (middle - area.minX) / max(area.width, 1), y: below / max(area.height, 1))).combined(with: .opacity))
        }
    }

    private func tune(_ name: String) -> some View {
        Button {
            desk.hanging = false
            desk.tuning = true
        } label: { Image(systemName: "lineweight").font(.system(size: 17, weight: .medium)).foregroundStyle(.primary.opacity(0.85)).frame(width: 44, height: Self.step).contentShape(Rectangle()) }
            .accessibilityLabel(name)
    }

    private func kind(_ symbol: String, _ name: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                act()
                desk.hanging = false
            }
        } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.85)))
                .frame(width: 36, height: 36)
                .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: Circle())
                .frame(width: 44, height: Self.step)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
    }

    /// Also below a tool that stands under the bar.
    private var below: CGFloat { max(6, (desk.places[desk.tool]?.maxY ?? 0) - area.minY + 6) }
    private var middle: CGFloat { desk.places[desk.tool]?.midX ?? area.midX }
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

/// Any other colour, with the one in use in the middle.
private struct Rainbow: View {
    let color: Color?

    var body: some View {
        Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)).frame(width: 26, height: 26)
            .overlay { Circle().fill(color ?? .white).strokeBorder(.white, lineWidth: 2).frame(width: 18, height: 18) }
            .overlay { Circle().strokeBorder(color ?? .clear, lineWidth: 2.5).frame(width: 36, height: 36) }
    }
}

/// The widths of the eraser, as dots.
private struct Widths: View {
    let desk: Desk
    let size: CGSize
    let done: () -> Void

    var body: some View {
        ForEach(Eraser.widths.indices, id: \.self) { index in
            // Whole strokes go at a touch, however wide it is.
            let on = desk.tool == .eraser && desk.erases != .stroke && desk.eraser == Eraser.widths[index]
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    desk.erase(width: Eraser.widths[index])
                    done()
                }
            } label: {
                Circle().fill(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(white: 0.42)))
                    .frame(width: Eraser.dots[index], height: Eraser.dots[index])
                    .frame(width: size.width, height: size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Eraser.names[index])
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
                    let on = desk.tool == .eraser
                    Image(systemName: "eraser").font(.system(size: 19, weight: .medium))
                        .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.85)))
                        .frame(width: 38, height: 38)
                        .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: Circle())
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
