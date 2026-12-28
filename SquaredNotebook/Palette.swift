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

/// How wide the eraser may be.
enum Eraser {
    static let widths = [9.0, 24, 60]
    static let names = ["Small eraser", "Medium eraser", "Large eraser"]
    static let dots = [7.0, 12, 19]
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

/// A small bar with the pen, the eraser and the lasso. As soon as the pen writes, it
/// shrinks to one circle with the tool in hand; a tap opens it again. The pen wears its
/// colour, and tapping it again slides the other colours out, as tapping the eraser again
/// does with its widths. Carried, it is that circle under the finger; let go, it springs to
/// the nearest edge, upright at the sides. It makes room for the answers.
struct Palette: View {
    let desk: Desk
    let area: CGSize
    /// How much the answers take at the left or the right.
    let taken: (left: Double, right: Double)
    /// The colours or the widths are out.
    @State private var more = false

    private enum Side: String { case bottom, top, leading, trailing }
    @State private var home = UserDefaults.standard.string(forKey: "palette.side").flatMap(Side.init) ?? .bottom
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
        let out = !more ? 0 : desk.tool == .eraser ? Eraser.widths.count : Ink.all.count + 1
        return 8 + 3 * Self.button + Double(out) * Self.dot
    }
    /// Where it lives, or the other side while the answers are there.
    private var side: Side {
        home == .leading && taken.left > 0 ? .trailing : home == .trailing && taken.right > 0 ? .leading : home
    }
    private var upright: Bool { side == .leading || side == .trailing }

    var body: some View {
        let layout = upright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            if open || desk.tool == .pen {
                tool(.pen, "pencil.tip", "Pen")
            }
            if open, more, desk.tool == .pen {
                ForEach(Ink.all, id: \.self) { color(for: $0) }
                ColorPicker("Other colour", selection: Binding(get: { Color(Ink.color(desk.color)) }, set: { desk.paint(Ink.hex(UIColor($0))) }), supportsOpacity: false)
                    .labelsHidden()
                    .scaleEffect(0.75)
                    .frame(width: Self.dot, height: Self.dot)
                    .transition(Self.pop)
            }
            if open || desk.tool == .eraser { tool(.eraser, "eraser", "Eraser") }
            if open, more, desk.tool == .eraser {
                Widths(desk: desk, size: CGSize(width: Self.dot, height: Self.dot)) { more = false }
                    .transition(Self.pop)
            }
            if open || desk.tool == .lasso { tool(.lasso, "lasso", "Lasso") }
        }
        .onChange(of: desk.toolsOpen) { if !desk.toolsOpen { more = false } }
        .onChange(of: desk.tool) { more = false }
        .labelStyle(.iconOnly)
        .padding(4)
        .modifier(Glass(shape: Capsule()))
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
                    more = tool == desk.tool && tool != .lasso && !more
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
                more = false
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
        let free = area.width - taken.left - taken.right
        return switch side {
        case .bottom: CGPoint(x: taken.left + place(free), y: area.height - edge - 8)
        case .top: CGPoint(x: taken.left + place(free), y: edge)
        case .leading: CGPoint(x: edge, y: place(area.height))
        case .trailing: CGPoint(x: area.width - edge, y: place(area.height))
        }
    }

    private func nearest(_ point: CGPoint) -> Side {
        var all: [(Side, Double)] = [(.bottom, area.height - point.y), (.top, point.y)]
        if Self.longest + 20 < area.height {
            if taken.left == 0 { all.append((.leading, point.x)) }
            if taken.right == 0 { all.append((.trailing, area.width - point.x)) }
        }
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
                    home = goal
                    let flat = goal == .bottom || goal == .top
                    let total = flat ? area.width - taken.left - taken.right : area.height, end = length / 2 + 10
                    let spot: Double = total <= 2 * end ? 0.5 : ((flat ? aim.x - taken.left : aim.y) - end) / (total - 2 * end)
                    along = abs(spot - 0.5) < 0.12 ? 0.5 : min(max(spot, 0), 1)
                }
                UserDefaults.standard.set(home.rawValue, forKey: "palette.side")
                UserDefaults.standard.set(along, forKey: "palette.along")
            }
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
                Circle().fill(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.45)))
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
                    let on = desk.tool == .pen && desk.color == hex, color = Color(Ink.color(hex))
                    Button {
                        desk.paint(hex)
                        desk.closeMenu()
                    } label: {
                        Circle().fill(color).frame(width: 26, height: 26)
                            .overlay { Circle().strokeBorder(color.opacity(on ? 1 : 0), lineWidth: 2.5).frame(width: 36, height: 36) }
                            .frame(width: Self.button, height: Self.button)
                            .contentShape(Rectangle())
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
