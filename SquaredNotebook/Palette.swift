import SwiftUI

/// The colours of the pen, as hex.
enum Ink {
    static let all = ["000000", "2338B8", "C42B30", "1E8A4C", "E07A10"]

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

/// A small bar with the pen, the eraser and the lasso. As soon as the pen writes, it
/// shrinks to one circle with the tool in hand; a tap opens it again. The pen wears its
/// colour, and tapping it again slides the other colours out. Carried, it is that circle
/// under the finger; let go, it springs to the nearest edge, upright at the sides.
struct Palette: View {
    let desk: Desk
    let area: CGSize
    @State private var colors = false

    private enum Side: String { case bottom, top, leading, trailing }
    @State private var side = UserDefaults.standard.string(forKey: "palette.side").flatMap(Side.init) ?? .bottom
    @State private var along = UserDefaults.standard.object(forKey: "palette.along") as? Double ?? 0.5
    /// While it is carried: where the finger is, and how far the middle of the bar is from it.
    @State private var finger: CGPoint?
    @State private var lag = CGSize.zero
    @State private var carried = false

    private static let button = 34.0, dot = 30.0, circle = 60.0
    private static let longest = 8 + 3 * button + Double(Ink.all.count + 1) * dot
    private var open: Bool { desk.toolsOpen && !carried }
    private var thickness: Double { 8 + (open ? Self.button : Self.circle) }
    private var length: Double {
        guard open else { return thickness }
        return 8 + 3 * Self.button + (colors ? Double(Ink.all.count + 1) * Self.dot : 0)
    }
    private var upright: Bool { side == .leading || side == .trailing }

    var body: some View {
        let layout = upright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            if open || desk.tool == .pen {
                tool(.pen, "pencil.tip", "Pen")
            }
            if open, colors {
                ForEach(Ink.all, id: \.self) { color(for: $0) }
                ColorPicker("Other colour", selection: Binding(get: { Color(Ink.color(desk.color)) }, set: { desk.paint(Ink.hex(UIColor($0))) }), supportsOpacity: false)
                    .labelsHidden()
                    .scaleEffect(0.75)
                    .frame(width: Self.dot, height: Self.dot)
                    .transition(Self.pop)
            }
            if open || desk.tool == .eraser { tool(.eraser, "eraser", "Eraser") }
            if open || desk.tool == .lasso { tool(.lasso, "lasso", "Lasso") }
        }
        .onChange(of: desk.toolsOpen) { if !desk.toolsOpen { colors = false } }
        .labelStyle(.iconOnly)
        .padding(4)
        .modifier(Floating())
        .contentShape(Capsule())
        .scaleEffect(finger == nil ? 1 : 1.05)
        .highPriorityGesture(drag)
        .offset(lag)
        .position(finger ?? rest(side, along))
    }

    private static let pop = AnyTransition.scale(scale: 0.3).combined(with: .opacity)

    private func tool(_ tool: Tool, _ symbol: String, _ name: String) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.28)) {
                if !desk.toolsOpen {
                    desk.toolsOpen = true
                } else {
                    colors = tool == .pen && desk.tool == .pen && !colors
                    desk.pick(tool)
                }
            }
        } label: { Label(name, systemImage: symbol) }
            .buttonStyle(Tap(on: desk.tool == tool, big: !open, color: tool == .pen ? Color(Ink.color(desk.color)) : .accentColor))
            .accessibilityIdentifier("tool-\(tool.rawValue)")
            .transition(Self.pop)
    }

    private func color(for hex: String) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                desk.paint(hex)
                colors = false
            }
        } label: {
            Circle().fill(Color(Ink.color(hex)))
                .frame(width: 18, height: 18)
                .frame(width: Self.dot, height: Self.button)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .transition(Self.pop)
        .accessibilityLabel("Colour \((Ink.all.firstIndex(of: hex) ?? 0) + 1)")
    }

    private struct Tap: ButtonStyle {
        let on: Bool
        let big: Bool
        let color: Color
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: big ? 25 : 16, weight: .medium))
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.85)))
                .frame(width: big ? Palette.circle : Palette.button, height: big ? Palette.circle : Palette.button)
                .background(on ? AnyShapeStyle(color) : AnyShapeStyle(.clear), in: Circle())
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.88 : 1)
                .animation(.snappy(duration: 0.18), value: configuration.isPressed)
                .animation(.snappy(duration: 0.18), value: on)
        }
    }

    // MARK: Carrying it

    private func rest(_ side: Side, _ along: Double) -> CGPoint {
        let edge = 10 + thickness / 2
        func place(_ total: Double) -> Double {
            let end = length / 2 + 10
            return total <= 2 * end ? total / 2 : end + (total - 2 * end) * along
        }
        return switch side {
        case .bottom: CGPoint(x: place(area.width), y: area.height - edge - 8)
        case .top: CGPoint(x: place(area.width), y: edge)
        case .leading: CGPoint(x: edge, y: place(area.height))
        case .trailing: CGPoint(x: area.width - edge, y: place(area.height))
        }
    }

    private func nearest(_ point: CGPoint) -> Side {
        var all: [(Side, Double)] = [(.bottom, area.height - point.y), (.top, point.y)]
        if Self.longest + 20 < area.height { all += [(.leading, point.x), (.trailing, area.width - point.x)] }
        return all.min { $0.1 < $1.1 }!.0
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("desk"))
            .onChanged { value in
                if finger == nil {
                    // It gathers under the finger.
                    let middle = rest(side, along)
                    lag = CGSize(width: middle.x - value.location.x, height: middle.y - value.location.y)
                    withAnimation(.spring(duration: 0.3, bounce: 0.15)) {
                        carried = true
                        lag = .zero
                    }
                }
                var follow = Transaction()
                follow.tracksVelocity = true
                withTransaction(follow) { finger = value.location }
            }
            .onEnded { value in
                let aim = value.predictedEndLocation, goal = nearest(aim)
                withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
                    carried = false
                    finger = nil
                    lag = .zero
                    side = goal
                    let flat = goal == .bottom || goal == .top
                    let total = flat ? area.width : area.height, end = length / 2 + 10
                    let spot: Double = total <= 2 * end ? 0.5 : ((flat ? aim.x : aim.y) - end) / (total - 2 * end)
                    along = abs(spot - 0.5) < 0.12 ? 0.5 : min(max(spot, 0), 1)
                }
                UserDefaults.standard.set(side.rawValue, forKey: "palette.side")
                UserDefaults.standard.set(along, forKey: "palette.along")
            }
    }
}

private struct Floating: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.regularMaterial, in: Capsule()).shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
    }
}
