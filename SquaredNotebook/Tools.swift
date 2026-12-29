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

/// How wide the pen writes, and how much it feels the hand.
enum Pen {
    enum Pressure: String, CaseIterable, Identifiable {
        case off, some, strong
        var id: String { rawValue }
        var name: String {
            switch self {
            case .off: "Off"
            case .some: "A little"
            case .strong: "Strong"
            }
        }
    }

    /// In points of the page: four are a millimetre.
    static let widths = 1.0...12.0
    static let usual = 2.4
    static var width: Double { UserDefaults.standard.object(forKey: "pen.width") as? Double ?? usual }
    static var pressure: Pressure { UserDefaults.standard.string(forKey: "pen.pressure").flatMap(Pressure.init) ?? .some }

    static func marker(_ color: UIColor) -> PKInkingTool {
        let range = PKInkingTool.InkType.marker.validWidthRange
        return PKInkingTool(.marker, color: color, width: min(max(18, range.lowerBound), range.upperBound))
    }

    static func tool(_ color: UIColor) -> PKInkingTool {
        let kind: PKInkingTool.InkType = switch pressure {
        case .off: .monoline
        case .some: .pen
        case .strong: .fountainPen
        }
        let range = kind.validWidthRange
        return PKInkingTool(kind, color: color, width: min(max(width, range.lowerBound), range.upperBound))
    }
}

/// How wide the eraser may be.
enum Eraser {
    static let widths = [10.0, 32, 70]
    static let names = ["Small eraser", "Medium eraser", "Large eraser"]
    static let dots = [8.0, 14, 21]
}

/// Glass where there is glass.
struct Glass<Outline: InsettableShape>: ViewModifier {
    let shape: Outline
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: shape)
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
        }
    }

    private var name: String {
        switch tool {
        case .pen: "Pen"
        case .marker: "Highlighter"
        case .eraser: "Eraser"
        case .lasso: "Lasso"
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
                .frame(width: 40 * size, height: 44 * size)
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.88 : 1)
                .animation(.snappy(duration: 0.18), value: configuration.isPressed)
                .animation(.snappy(duration: 0.18), value: on)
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
        if desk.hanging {
            VStack(spacing: 0) {
                switch desk.tool {
                case .eraser:
                    Widths(desk: desk, size: CGSize(width: 44, height: Self.step)) { desk.hanging = false }
                case .lasso:
                    kind("rectangle.dashed", "Rectangle", free: false)
                    kind("lasso", "Freehand", free: true)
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
                    Button {
                        desk.hanging = false
                        desk.tuning = true
                    } label: { Image(systemName: "lineweight").font(.system(size: 17, weight: .medium)).foregroundStyle(.primary.opacity(0.85)).frame(width: 44, height: Self.step).contentShape(Rectangle()) }
                        .accessibilityLabel("Pen width")
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
            .background { Color.clear.modifier(Glass(shape: Capsule())) }
            .padding(.leading, max(0, middle - area.minX - 22)).padding(.top, below)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.scale(scale: 0.5, anchor: UnitPoint(x: (middle - area.minX) / max(area.width, 1), y: below / max(area.height, 1))).combined(with: .opacity))
        }
    }

    private func kind(_ symbol: String, _ name: String, free: Bool) -> some View {
        let on = desk.free == free
        return Button {
            withAnimation(.snappy(duration: 0.25)) {
                desk.lasso(free: free)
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
        Circle().fill(color).frame(width: 26, height: 26)
            .overlay { Circle().strokeBorder(color.opacity(on ? 1 : 0), lineWidth: 2.5).frame(width: 36, height: 36) }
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
            let on = desk.tool == .eraser && desk.eraser == Eraser.widths[index]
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
            }
            .buttonStyle(Press())
            .padding(5)
            .modifier(Glass(shape: Capsule()))
            .onAppear { widths = desk.tool == .eraser }
        }
    }

    private struct Press: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.85 : 1)
                .animation(.snappy(duration: 0.18), value: configuration.isPressed)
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
