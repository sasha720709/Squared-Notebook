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

/// A small bar with the pen, the eraser, the lasso and the colours. It follows
/// the finger and springs to the nearest edge, upright at the sides.
struct Palette: View {
    let desk: Desk
    let area: CGSize
    @Environment(\.horizontalSizeClass) private var width

    private enum Side: String { case bottom, top, leading, trailing }
    @State private var side = UserDefaults.standard.string(forKey: "palette.side").flatMap(Side.init) ?? .bottom
    @State private var along = UserDefaults.standard.object(forKey: "palette.along") as? Double ?? 0.5
    @State private var size = CGSize(width: 390, height: 50)
    /// While it is carried: where the finger is, and how far the middle of the bar is from it.
    @State private var finger: CGPoint?
    @State private var lag = CGSize.zero

    private var length: Double { max(size.width, size.height) }
    private var thickness: Double { min(size.width, size.height) }
    private var upright: Bool { side == .leading || side == .trailing }

    var body: some View {
        let layout = upright ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        layout {
            tool(.pen, "pencil.tip", "Pen")
            tool(.eraser, "eraser", "Eraser")
            tool(.lasso, "lasso", "Lasso")
            gap
            ForEach(Ink.all, id: \.self) { color(for: $0) }
            ColorPicker("Other colour", selection: Binding(get: { Color(Ink.color(desk.color)) }, set: { desk.paint(Ink.hex(UIColor($0))) }), supportsOpacity: false)
                .labelsHidden()
                .scaleEffect(0.82)
                .frame(width: 32, height: 32)
            if width != .compact {
                gap
                Button("Undo", systemImage: "arrow.uturn.backward") { desk.undo() }.disabled(!desk.canUndo)
                    .buttonStyle(Tap())
                Button("Redo", systemImage: "arrow.uturn.forward") { desk.redo() }.disabled(!desk.canRedo)
                    .buttonStyle(Tap())
            }
        }
        .labelStyle(.iconOnly)
        .padding(6)
        .modifier(Floating())
        .contentShape(Capsule())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .scaleEffect(finger == nil ? 1 : 1.05)
        .highPriorityGesture(drag)
        .offset(lag)
        .position(finger ?? rest(side, along))
        .accessibilityIdentifier("palette")
    }

    private var gap: some View {
        Rectangle().fill(.primary.opacity(0.12))
            .frame(width: upright ? 24 : 1, height: upright ? 1 : 24)
            .padding(upright ? .vertical : .horizontal, 5)
    }

    private func tool(_ tool: Tool, _ symbol: String, _ name: String) -> some View {
        Button { desk.pick(tool) } label: { Label(name, systemImage: symbol) }
            .buttonStyle(Tap(on: desk.tool == tool))
            .accessibilityIdentifier("tool-\(tool.rawValue)")
    }

    private func color(for hex: String) -> some View {
        Button { desk.paint(hex) } label: {
            Circle().fill(Color(Ink.color(hex)))
                .frame(width: 20, height: 20)
                .overlay { if desk.color == hex { Circle().stroke(Color(Ink.color(hex)), lineWidth: 2).padding(-4) } }
                .frame(width: 32, height: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Colour \((Ink.all.firstIndex(of: hex) ?? 0) + 1)")
    }

    private struct Tap: ButtonStyle {
        var on = false
        @Environment(\.isEnabled) private var enabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(enabled ? 0.85 : 0.25)))
                .frame(width: 38, height: 38)
                .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: Circle())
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

    private func nearest(_ point: CGPoint) -> (side: Side, distance: Double) {
        var all: [(side: Side, distance: Double)] = [(.bottom, area.height - point.y), (.top, point.y)]
        if length + 20 < area.height { all += [(.leading, point.x), (.trailing, area.width - point.x)] }
        return all.min { $0.distance < $1.distance }!
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("desk"))
            .onChanged { value in
                if finger == nil {
                    let middle = rest(side, along)
                    lag = CGSize(width: middle.x - value.location.x, height: middle.y - value.location.y)
                }
                var follow = Transaction()
                follow.tracksVelocity = true
                withTransaction(follow) { finger = value.location }
                let near = nearest(value.location)
                if near.side != side, near.distance < 130 {
                    // It turns around the finger, so it never slips away from it.
                    withAnimation(.spring(duration: 0.35, bounce: 0.15)) {
                        side = near.side
                        lag = .zero
                    }
                }
            }
            .onEnded { value in
                let aim = value.predictedEndLocation, goal = nearest(aim).side
                let flat = goal == .bottom || goal == .top
                let total = flat ? area.width : area.height, end = length / 2 + 10
                var spot: Double = total <= 2 * end ? 0.5 : ((flat ? aim.x + lag.width : aim.y + lag.height) - end) / (total - 2 * end)
                spot = min(max(spot, 0), 1)
                if abs(spot - 0.5) < 0.12 { spot = 0.5 }
                withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
                    side = goal
                    along = spot
                    finger = nil
                    lag = .zero
                }
                UserDefaults.standard.set(goal.rawValue, forKey: "palette.side")
                UserDefaults.standard.set(spot, forKey: "palette.along")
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
