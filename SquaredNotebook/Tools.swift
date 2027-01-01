import PencilKit
import SwiftUI

/// The colours of the pens, as hex.
enum Ink {
    /// What everyone begins with, for the pens and for the highlighter.
    static let all = ["000000", "2338B8", "C42B30", "1E8A4C", "E07A10"]
    /// The same for what is open now.
    static var first: [String] { Kit.canvas ? Kit.inks : all }
    static let lights = ["FFD60A", "5FE36A", "FF7AB8", "5CC8FF", "FFA23A"]

    /// The colours to choose from: with the user's own, and without those that were taken away.
    static func kept(light: Bool) -> [String] {
        let kept = UserDefaults.standard.stringArray(forKey: Kit.key(light ? "lights" : "inks")) ?? []
        return kept.isEmpty ? (light ? lights : first) : kept
    }

    static func keep(_ colours: [String], light: Bool) { UserDefaults.standard.set(colours, forKey: Kit.key(light ? "lights" : "inks")) }

    /// Where the colour of a tool is kept.
    static func key(_ tool: Tool) -> String { Kit.key(tool == .pen ? "color" : tool == .marker ? "light" : tool.rawValue + ".color") }
    /// What it wrote in last. In the beginning a fountain pen has blue ink.
    static func last(_ tool: Tool) -> String {
        UserDefaults.standard.string(forKey: key(tool)) ?? (tool == .marker ? lights[0] : tool == .laser ? Laser.colors[0] : tool == .tape ? Tape.colours[1] : tool == .fountain ? all[1] : all[0])
    }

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

/// How wide the pens and the highlighter write, and how much they feel the hand.
enum Pen {
    /// In points of the page: four are a millimetre.
    static func widths(_ tool: Tool) -> ClosedRange<Double> {
        switch tool {
        case .marker: 6...40
        case .brush: 2...(Kit.canvas ? 48 : 28)
        case .pencil: 1.5...16
        case .tape: 14...100
        default: 1...12
        }
    }

    /// Thin, usual and thick, to choose with one tap.
    static func steps(_ tool: Tool) -> [Double] {
        [0.6, 1, 1.8].map { (min(max(usual(tool) * $0, widths(tool).lowerBound), widths(tool).upperBound) * 10).rounded() / 10 }
    }

    static func usual(_ tool: Tool) -> Double {
        switch tool {
        case .marker: 18
        case .fountain: 3.2
        case .liner: 1.6
        case .brush: Kit.canvas ? 14 : 8
        case .pencil: 3
        case .tape: 36
        default: 2.4
        }
    }

    private static func number(_ key: String) -> Double? { UserDefaults.standard.object(forKey: key) as? Double }
    static func key(_ tool: Tool) -> String { Kit.key(tool.rawValue + ".width") }
    static func width(_ tool: Tool) -> Double { number(key(tool)) ?? usual(tool) }
    /// Pressure can be turned off. How much it does goes from 0 to 1.
    static var feels: Bool { UserDefaults.standard.object(forKey: "pen.feels") as? Bool ?? (UserDefaults.standard.string(forKey: "pen.pressure") != "off") }
    static let touch = 0.6
    @MainActor static var much: Double { feels && !plain ? number("pen.touch") ?? touch : 0 }
    /// The Pencil in use doesn't feel how hard it is pressed. Found out anew whenever the app is opened.
    @MainActor static var plain = false
    /// To which side the Pencil leaned last: to the lower right in a right hand.
    @MainActor static var lean = 0.7

    /// How hard this hand usually presses.
    static var force: Double { number("pen.force") ?? 0.6 }

    /// One more line of it. The first ones count the most.
    static func learn(_ hand: Double) {
        let count = UserDefaults.standard.integer(forKey: "pen.forces"), usual = force
        UserDefaults.standard.set(max(usual + (hand - usual) * max(0.03, 1 / Double(count + 1)), 0.03), forKey: "pen.force")
        if count < 1000 { UserDefaults.standard.set(count + 1, forKey: "pen.forces") }
    }

    /// Whether the app draws the line of a tool itself, with the hand in it from its first moment on. PencilKit draws the
    /// grain of the pencil, and what is even.
    @MainActor static func owns(_ tool: Tool) -> Bool { tool == .pen ? much > 0 : tool == .fountain || tool == .brush }

    /// The nib of the fountain pen is long and thin, and the brush is round and gives way.
    @MainActor static func feel(_ tool: Tool) -> Line.Feel {
        switch tool {
        case .fountain: Line.Feel(wide: width(tool), much: plain ? 0 : 0.35, usual: force, flat: 0.26)
        case .brush: Line.Feel(wide: width(tool), much: plain ? 0 : 1, usual: force, flat: 1)
        default: Line.Feel(wide: width(tool), much: much, usual: force)
        }
    }

    /// The tool that PencilKit has for it. Its own fountain pen is the one whose line changes most.
    static func tool(_ tool: Tool, _ color: UIColor) -> PKInkingTool {
        let much = number("pen.touch") ?? touch
        let kind: PKInkingTool.InkType = switch tool {
        case .marker: .marker
        case .pencil: .pencil
        case .liner: .monoline
        case .fountain, .brush: .fountainPen
        default: !feels ? .monoline : much < 0.25 ? .pen : .fountainPen
        }
        let range = kind.validWidthRange
        return PKInkingTool(kind, color: color, width: min(max(width(tool), range.lowerBound), range.upperBound))
    }
}

/// How wide the eraser may be, and what it takes away.
enum Eraser: String {
    /// What it passes over, whole strokes, or only the highlighter, so that what is written stays.
    case part, stroke, light
    static var kind: Eraser {
        get { UserDefaults.standard.string(forKey: Kit.key("eraser.kind")).flatMap(Eraser.init) ?? (UserDefaults.standard.bool(forKey: Kit.key("eraser.light")) ? .light : .part) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Kit.key("eraser.kind")) }
    }
    static let widths = [10.0, 32, 70]
    static let names: [LocalizedStringKey] = ["Small eraser", "Medium eraser", "Large eraser"]
    static let dots = [8.0, 14, 21]
}

/// Glass where there is glass.
struct Glass<Outline: InsettableShape>: ViewModifier {
    let shape: Outline
    /// It moves with the finger.
    var lively = false
    /// Over the page: solid there. Glass takes on the white of the paper, also when everything else is dark, and with
    /// every picture of something that moves, what is behind it would be blurred again.
    var steady = false
    /// It lies higher.
    var high = false
    /// What it is under lies on a bar just now, and needs none.
    var bare = false
    /// How clear it is, if somebody chose that.
    var clear: Double?
    func body(content: Content) -> some View {
        if steady {
            content.background {
                if bare { Color.clear } else if let clear, clear > 0 { Pane(shape: shape, clear: clear) } else {
                    // The shadow is that of the shape alone, not of all that is on it.
                    shape.fill(Color.card).shadow(color: .black.opacity(high ? 0.2 : 0.18), radius: high ? 20 : 8, y: high ? 7 : 3)
                        .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
                }
            }
        } else if #available(iOS 26, *) {
            content.glassEffect(lively ? .regular.interactive() : .regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape).shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
    }
}

/// Glass between solid, at 0, and clear, at 1.
struct Pane<Outline: InsettableShape>: View {
    let shape: Outline
    let clear: Double
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dusk) private var dusk

    var body: some View {
        // White signs would get lost on white paper, and dark ones on dark paper.
        let rest = Color.card.opacity(1 - clear * ((scheme == .dark) != dusk ? 0.5 : 1))
        if #available(iOS 26, *) { Color.clear.glassEffect(.regular, in: shape).overlay { shape.fill(rest) } } else {
            shape.fill(.ultraThinMaterial).overlay { shape.fill(rest) }.shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
    }
}

/// What is in use or open: a neutral gray, or a touch of the theme.
struct Lit: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { content.background(Color.lit.opacity(on ? 0.13 : 0), in: Circle()) }
}

/// The sign of a tool. The tip of what writes has the colour it writes in.
struct ToolSign: View {
    let symbol: String
    /// As hex.
    var color: String?
    let size: Double
    @Environment(\.dusk) private var dusk

    var body: some View {
        if let sketch = Sketch.all[symbol] {
            Drawn(sketch: sketch, ink: color.map { Color(Ink.color($0, dark: dusk && !["laser", "highlighter", "tape"].contains(symbol))) } ?? .primary, size: size)
        } else {
            Image(systemName: symbol).foregroundStyle(Color.sign.opacity(0.85)).font(.system(size: size, weight: .medium))
        }
    }
}

/// The pens and the highlighter are drawn in the lines of Apple's eraser beside them, with the colour of the ink in the
/// tip. Apple's symbols can't have a tip of another colour.
private struct Drawn: View {
    let sketch: Sketch
    let ink: Color
    let size: Double
    @Environment(\.colorScheme) private var scheme
    @Environment(\.self) private var around

    private var pale: Bool {
        let seen = ink.resolve(in: around)
        return scheme == .light && min(seen.red, seen.green, seen.blue) > 0.85
    }

    var body: some View {
        let part = size / 116, way = CGAffineTransform(scaleX: part, y: part), line = StrokeStyle(lineWidth: 11.2 * part, lineCap: .round, lineJoin: .round)
        ZStack {
            sketch.ink.applying(way).fill(ink, style: FillStyle(eoFill: true))
            sketch.lines.applying(way).stroke(Color.sign.opacity(0.85), style: line)
            sketch.tip.applying(way).fill(ink)
            // White ink, on dark paper, would leave no tip on a light bar.
            sketch.tip.applying(way).stroke(pale ? Color.sign.opacity(0.85) : ink, style: line)
        }
        .frame(width: 128 * part, height: 128 * part)
    }
}

private extension Path {
    static func + (one: Path, other: Path) -> Path {
        var both = one
        both.addPath(other)
        return both
    }
}

/// How a tool looks, in a box of 128.
private struct Sketch {
    /// Filled with the colour of the ink.
    var ink = Path()
    var lines = Path()
    /// Lines that have the colour of the ink themselves.
    var tip = Path()

    static let all = ["pencil.tip": pen, "highlighter": marker, "fountain": fountain, "liner": liner, "brush": brush, "pencil": pencil, "laser": laser, "tape": tape]

    /// Along the tool from its tip, and across it.
    private static func at(_ along: Double, _ across: Double) -> CGPoint {
        let half = 0.5.squareRoot()
        return CGPoint(x: 11 + (along + across) * half, y: 117 - (along - across) * half)
    }

    private static func line(_ points: CGPoint..., closed: Bool = false) -> Path {
        Path { path in
            path.addLines(points)
            if closed { path.closeSubpath() }
        }
    }

    /// The part that is held, round at its end.
    private static func body(from start: Double, half: Double, closed: Bool = false) -> Path {
        Path { path in
            path.move(to: at(start, -half))
            path.addArc(tangent1End: at(140, -half), tangent2End: at(140, half), radius: 10)
            path.addArc(tangent1End: at(140, half), tangent2End: at(start, half), radius: 10)
            path.addLine(to: at(start, half))
            if closed { path.closeSubpath() }
        }
    }

    /// A nib or a tuft: along two curves from the tip to where it is held, and on the other side back.
    private static func drop(_ curves: (Double, Double)...) -> Path {
        let one = curves.map { at($0.0, -$0.1) }, other = curves.map { at($0.0, $0.1) }
        return Path { path in
            path.move(to: at(0, 0))
            path.addCurve(to: one[2], control1: one[0], control2: one[1])
            path.addCurve(to: one[5], control1: one[3], control2: one[4])
            path.addLine(to: other[5])
            path.addCurve(to: other[2], control1: other[4], control2: other[3])
            path.addCurve(to: at(0, 0), control1: other[1], control2: other[0])
            path.closeSubpath()
        }
    }

    private static let pen: Sketch = {
        let tip = line(at(47, -22), at(0, 0), at(47, 22), closed: true)
        return Sketch(ink: tip, lines: tip + body(from: 47, half: 22))
    }()

    private static let marker: Sketch = {
        let tip = line(CGPoint(x: 21, y: 84), CGPoint(x: 1, y: 105), CGPoint(x: 31, y: 124), CGPoint(x: 47, y: 108.5), closed: true)
        let rest = line(CGPoint(x: 72, y: 6), CGPoint(x: 34.5, y: 43.5), CGPoint(x: 21, y: 84)) + line(CGPoint(x: 47, y: 108.5), CGPoint(x: 87, y: 96.5), CGPoint(x: 124, y: 59))
        return Sketch(ink: tip, lines: tip + rest + line(CGPoint(x: 34.5, y: 43.5), CGPoint(x: 87, y: 96.5)))
    }()

    /// A nib with a slit, through which one sees what is behind it.
    private static let fountain: Sketch = {
        let nib = drop((12, 5), (24, 21), (40, 21), (50, 21), (54, 14), (58, 11))
        return Sketch(ink: nib + line(at(20, 0), at(38, 0)).strokedPath(StrokeStyle(lineWidth: 8, lineCap: .round)), lines: nib + body(from: 58, half: 17))
    }()

    private static let liner = Sketch(lines: body(from: 46, half: 22, closed: true) + line(at(46, -11), at(22, -6), at(22, 6), at(46, 11)), tip: line(at(2, 0), at(20, 0)))

    private static let brush: Sketch = {
        let tuft = drop((16, 3), (20, 19), (36, 19), (45, 19), (48, 14), (52, 13))
        let handle = Path { path in
            path.addLines([at(52, -13), at(74, -13), at(136, -7)])
            path.addQuadCurve(to: at(136, 7), control: at(143, 0))
            path.addLines([at(136, 7), at(74, 13), at(52, 13)])
        }
        return Sketch(ink: tuft, lines: tuft + handle + line(at(74, -13), at(74, 13)))
    }()

    private static let pencil = Sketch(lines: line(at(22, -10.3), at(47, -22), at(47, 22), at(22, 10.3)) + body(from: 47, half: 22) + line(at(112, -22), at(112, 22)),
                                       tip: line(at(22, -10.3), at(0, 0), at(22, 10.3), closed: true))

    /// A strip, torn off at both ends.
    private static let tape: Sketch = {
        let strip = line(at(12, -25), at(136, -25), at(128, -12.5), at(136, 0), at(128, 12.5), at(136, 25), at(12, 25), at(20, 12.5), at(12, 0), at(20, -12.5), closed: true)
        return Sketch(ink: strip, lines: strip)
    }()

    /// The light is not at the pointer, but where it points.
    private static let laser: Sketch = {
        let dot = at(9, 0)
        return Sketch(ink: Path(ellipseIn: CGRect(x: dot.x - 13, y: dot.y - 13, width: 26, height: 26)), lines: body(from: 50, half: 16, closed: true) + line(at(78, -16), at(78, 16)))
    }()
}

/// A tool in the bar. Tapped again, each lets its choices hang down.
struct ToolButton: View {
    let desk: Desk
    let tool: Tool
    let size: Double
    @Environment(\.dock) private var dock
    /// Where it is. When the row begins or ends to roll, each tool is there twice for a moment: the one that is tapped is right.
    @State private var place: CGRect?

    var body: some View {
        let on = desk.tool == tool, rolling = desk.rolling
        Button {
            if let place, desk.places[tool] != place { desk.places[tool] = place }
            // It opens from there, and doesn't come flying from another side.
            if desk.hangs != dock { desk.hangs = dock }
            withAnimation(.snappy(duration: 0.25)) { if on { desk.hanging.toggle() } else { desk.pick(tool) } }
        } label: { ToolSign(symbol: symbol, color: tool.coloured ? desk.ink(of: tool) : nil, size: 17 * size) }
            .buttonStyle(Tap(on: on, size: size, upright: dock.upright))
            .accessibilityLabel(tool.item.name)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("tool-\(tool.rawValue)")
            .onGeometryChange(for: CGRect?.self) { rolling ? nil : $0.frame(in: .global) } action: { if let new = $0 { (place, desk.places[tool]) = (new, new) } }
    }

    private var symbol: String {
        switch tool {
        case .lasso: desk.free ? "lasso" : "rectangle.dashed"
        case .shape: desk.shape.symbol
        default: tool.item.symbol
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

/// What hangs from the tools. All of it is there soon after the beginning, out of sight, so that opening only has to
/// move it.
struct Hanging: View {
    let desk: Desk
    /// Where the free part of the screen is in the window.
    let area: CGRect
    /// Those in the bar.
    let tools: [Tool]
    /// How many of them are there.
    @State private var ready = 0

    var body: some View {
        ZStack {
            ForEach(tools.prefix(ready), id: \.self) { Hung(desk: desk, tool: $0, area: area) }
        }
        .task(id: tools.count) {
            // Not while the notebook opens, and one after the other, so that nothing stutters.
            if ready == 0 { try? await Task.sleep(for: .seconds(0.4)) }
            while ready < tools.count, !Task.isCancelled {
                ready += 1
                try? await Task.sleep(for: .seconds(0.03))
            }
        }
    }
}

/// What one tool has to choose, right beside it.
private struct Hung: View {
    let desk: Desk
    let tool: Tool
    let area: CGRect

    var body: some View {
        let open = desk.hanging && desk.tool == tool
        let place = (desk.places[tool] ?? CGRect(x: area.midX, y: area.minY, width: 0, height: 0)).offsetBy(dx: -area.minX, dy: -area.minY)
        Beside(place: place, side: desk.hangs) {
            Choices(desk: desk, tool: tool)
                .buttonStyle(Springy(depth: 0.85))
                .modifier(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), steady: true))
        }
        .scaleEffect(open ? 1 : 0.6, anchor: UnitPoint(x: place.midX / max(area.width, 1), y: place.midY / max(area.height, 1)))
        .opacity(open ? 1 : 0)
        .allowsHitTesting(open)
        .accessibilityHidden(!open)
    }

    /// On the side of the tool where the page is, and never out of the screen.
    private struct Beside: Layout {
        let place: CGRect
        let side: Dock

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

        func placeSubviews(in box: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for one in subviews {
                let size = one.sizeThatFits(.unspecified), half = CGSize(width: size.width / 2, height: size.height / 2), gap = 12.0
                let spot = switch side {
                case .top: CGPoint(x: place.midX, y: place.maxY + gap + half.height)
                case .bottom: CGPoint(x: place.midX, y: place.minY - gap - half.height)
                case .left: CGPoint(x: place.maxX + gap + half.width, y: place.midY)
                case .right: CGPoint(x: place.minX - gap - half.width, y: place.midY)
                }
                one.place(at: CGPoint(x: box.minX + min(max(spot.x, half.width + 8), max(box.width - half.width - 8, half.width)),
                                      y: box.minY + min(max(spot.y, half.height + 4), max(box.height - half.height - 8, half.height))), anchor: .center, proposal: .unspecified)
            }
        }
    }
}

/// Colours in rows and a width, or kinds beside each other.
private struct Choices: View {
    let desk: Desk
    let tool: Tool

    var body: some View {
        switch tool {
        case .pen: PenChoices(desk: desk)
        case .fountain, .liner, .brush, .pencil, .marker: InkChoices(desk: desk, tool: tool)
        case .laser:
            HStack(spacing: 4) {
                ForEach(Laser.colors, id: \.self) { hex in
                    Button { withAnimation(.snappy(duration: 0.25)) { close { desk.paint(hex, .laser) } } } label: {
                        Dot(color: Color(Ink.color(hex)), on: desk.ink(of: .laser) == hex).frame(width: 42, height: 42).contentShape(Rectangle())
                    }
                        .accessibilityLabel("Colour \((Laser.colors.firstIndex(of: hex) ?? 0) + 1)")
                }
            }
            .padding(6)
        case .eraser:
            HStack(spacing: 2) {
                Widths(desk: desk, size: CGSize(width: 42, height: 52)) {}
                Capsule().fill(.primary.opacity(0.15)).frame(width: 1.5, height: 28).padding(.horizontal, 6)
                kind("circle.dotted", String(localized: "What it touches"), on: desk.erases == .part) { desk.erase(.part) }
                kind("scribble", String(localized: "Whole strokes"), on: desk.erases == .stroke) { desk.erase(.stroke) }
                kind("highlighter", String(localized: "Highlighter only"), on: desk.erases == .light) { desk.erase(.light) }
            }
            .padding(6)
        case .lasso:
            HStack(spacing: 2) {
                kind("rectangle.dashed", String(localized: "Rectangle"), on: !desk.free) { close { desk.lasso(free: false) } }
                kind("lasso", String(localized: "Freehand"), on: desk.free) { close { desk.lasso(free: true) } }
            }
            .padding(6)
        case .shape:
            HStack(spacing: 2) {
                ForEach(Thing.Kind.shapes) { shape in kind(shape.symbol, shape.name, on: desk.shape == shape) { close { desk.draw(shape) } } }
            }
            .padding(6)
        case .tape: TapeChoices(desk: desk)
        // Their colour is in their own menu.
        case .note, .text, .comment: EmptyView()
        }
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
            .background(Color.lit.opacity(on ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct PenChoices: View {
    let desk: Desk
    @AppStorage(Pen.key(.pen)) private var width = Pen.usual(.pen)
    @AppStorage("pen.feels") private var feels = Pen.feels
    @AppStorage("pen.touch") private var touch = Pen.touch

    var body: some View {
        VStack(spacing: 6) {
            Palette(desk: desk, tool: .pen)
            Dial(name: String(localized: "Width"), value: thick($width, Pen.widths(.pen))) { Capsule().fill(Color(Ink.color(desk.color, dark: desk.dark))).frame(width: 24, height: width) }
            Dial(name: String(localized: "Pressure"), value: Binding { feels ? touch : 0 } set: { new in
                if feels != (new > 0.03) { feels.toggle() }
                if feels { touch = new }
            }) { Squeezed(much: feels ? touch : 0).fill(Color(Ink.color(desk.color, dark: desk.dark))).frame(width: 24, height: 12) }
        }
        .padding(12)
        .modifier(Rested(desk: desk, values: [width, feels ? touch : -1]))
    }
}

/// For whatever else writes: its colour, and how wide it is.
private struct InkChoices: View {
    let desk: Desk
    let tool: Tool
    @AppStorage private var width: Double

    init(desk: Desk, tool: Tool) {
        (self.desk, self.tool) = (desk, tool)
        _width = AppStorage(wrappedValue: Pen.usual(tool), Pen.key(tool))
    }

    private var sample: UIColor {
        let color = Ink.color(desk.ink(of: tool))
        guard tool == .marker, desk.dark else { return Ink.seen(color, desk.dark) }
        return Ink.seen(Ink.marker(color), true)
    }

    var body: some View {
        VStack(spacing: 6) {
            Palette(desk: desk, tool: tool)
            Dial(name: String(localized: "Width"), value: thick($width, Pen.widths(tool))) {
                RoundedRectangle(cornerRadius: tool == .marker ? 0 : width / 2).fill(Color(sample)).frame(width: 24, height: min(width, 32))
            }
        }
        .padding(12)
        .modifier(Rested(desk: desk, values: [width]))
    }
}

/// The tape: its colours, with one of the user's own, and how wide it is.
private struct TapeChoices: View {
    let desk: Desk
    @AppStorage(Pen.key(.tape)) private var width = Pen.usual(.tape)
    @State private var plus = CGRect.zero

    var body: some View {
        let now = desk.ink(of: .tape), all = Tape.colours + (Tape.colours.contains(now) ? [] : [now])
        VStack(spacing: 6) {
            Rows(across: 6, step: 42) {
                ForEach(all, id: \.self) { hex in
                    Button { withAnimation(.snappy(duration: 0.25)) { desk.paint(hex, .tape) } } label: {
                        Dot(color: Color(Ink.color(hex)), on: hex == now).frame(width: 42, height: 42).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Colour \((all.firstIndex(of: hex) ?? 0) + 1)")
                }
                Button { Colours.ask(from: Ink.color(now), at: plus) { new in withAnimation(.snappy(duration: 0.25)) { desk.paint(Ink.hex(new), .tape) } } } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 26, height: 26).background(.primary.opacity(0.09), in: Circle())
                        .frame(width: 42, height: 42).contentShape(Rectangle())
                }
                .accessibilityLabel("Add a colour")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { plus = $0 }
            }
            Dial(name: String(localized: "Width"), value: thick($width, Pen.widths(.tape))) { Rectangle().fill(Color(Ink.color(now))).frame(width: 24, height: width / 3.2) }
        }
        .padding(12)
    }
}

/// The tool in the hand is as it was set, once the slider rests.
private struct Rested: ViewModifier {
    let desk: Desk
    let values: [Double]

    func body(content: Content) -> some View {
        content.task(id: values) {
            try? await Task.sleep(for: .seconds(0.15))
            if !Task.isCancelled { desk.strip.useTool() }
        }
    }
}

/// The colours in rows, with the user's own among them. The last two places add one and take some away.
private struct Palette: View {
    let desk: Desk
    let tool: Tool
    @State private var taking = false
    /// Where the plus is in the window. It moves while all of this opens, and nothing has to be drawn again for that.
    @State private var plus = Spot()
    private static let step = 42.0

    private final class Spot { var box = CGRect.zero }

    var body: some View {
        // The highlighter has its own, and all pens have the same.
        let light = tool == .marker, all = light ? desk.lights : desk.inks, now = desk.ink(of: tool)
        Rows(across: 6, step: Self.step) {
            ForEach(all, id: \.self) { hex in
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        if taking { desk.remove(hex, light: light) } else { desk.paint(hex, tool) }
                    }
                } label: {
                    Dot(color: Color(Ink.color(hex, dark: desk.dark && !light)), on: hex == now && !taking)
                        .overlay(alignment: .topTrailing) {
                            if taking, all.count > 1 {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .red).font(.system(size: 15, weight: .bold)).offset(x: 5, y: -5)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .frame(width: Self.step, height: Self.step).contentShape(Rectangle())
                }
                .accessibilityLabel(taking ? "Remove colour \((all.firstIndex(of: hex) ?? 0) + 1)" : light ? "Highlighter \((all.firstIndex(of: hex) ?? 0) + 1)" : "Colour \((all.firstIndex(of: hex) ?? 0) + 1)")
                .transition(.scale.combined(with: .opacity))
            }
            Button {
                if taking { return withAnimation(.snappy(duration: 0.25)) { desk.restore(light: light) } }
                var last: String?
                let dark = desk.dark && !light
                Colours.ask(from: Ink.color(now, dark: dark), at: plus.box) { new in withAnimation(.snappy(duration: 0.25)) { last = desk.add(Ink.hex(Ink.kept(new, dark: dark)), for: last, tool) } }
            } label: { sign(taking ? "arrow.counterclockwise" : "plus") }
                .accessibilityLabel(taking ? "Bring back the first colours" : "Add a colour")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { plus.box = $0 }
            Button { withAnimation(.snappy(duration: 0.25)) { taking.toggle() } } label: { sign(taking ? "checkmark" : "minus") }
                .accessibilityLabel(taking ? "Done" : "Remove colours")
        }
        .onChange(of: desk.hanging) { if !desk.hanging { taking = false } }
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
    @Environment(\.dusk) private var dusk

    var body: some View {
        HStack(spacing: 10) {
            Text(name).font(.footnote.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7).frame(width: 56, alignment: .leading)
            Slide(name: name, value: $value)
            sample.frame(width: 34, height: 34)
                .background(Color((dusk ? Tint.dark : .blue).ground), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 1) }
        }
        .frame(width: 252, height: 40)
    }
}

/// A width as a part of the way. Thin lines get more of it than thick ones.
private func thick(_ width: Binding<Double>, _ range: ClosedRange<Double>) -> Binding<Double> {
    let long = range.upperBound - range.lowerBound
    return Binding { min(max((width.wrappedValue - range.lowerBound) / long, 0), 1).squareRoot() } set: { new in
        let wide = ((range.lowerBound + new * new * long) * 10).rounded() / 10
        if wide != width.wrappedValue { width.wrappedValue = wide }
    }
}

/// A slider of the app's own. The thumb of the system's is made of glass: with two of them, what hangs from the pen
/// opened in jerks.
private struct Slide: View {
    let name: String
    @Binding var value: Double
    /// What it was when it was taken.
    @State private var first: Double?
    @GestureState private var held = false
    private static let thumb = 22.0

    var body: some View {
        GeometryReader { proxy in
            let way = max(proxy.size.width - Self.thumb, 1), at = min(max(value, 0), 1) * way
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.12)).frame(height: 5)
                Capsule().fill(.primary.opacity(0.55)).frame(width: at + Self.thumb / 2, height: 5)
                Circle().fill(.white).shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .frame(width: Self.thumb, height: Self.thumb)
                    .scaleEffect(held ? 1.15 : 1)
                    .animation(.snappy(duration: 0.15), value: held)
                    .offset(x: at)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($held) { _, held, _ in held = true }
                    .onChanged { drag in
                        // Touched beside its thumb, it comes to the finger.
                        let start = drag.startLocation.x - Self.thumb / 2, from = first ?? (abs(start - at) < Self.thumb ? value : start / way)
                        first = from
                        let new = min(max(from + drag.translation.width / way, 0), 1)
                        if new != value { value = new }
                    }
            )
            .onChange(of: held) { if !held { first = nil } }
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(Int((value * 100).rounded())) %")
        .accessibilityAdjustableAction { value = min(max(value + ($0 == .increment ? 0.1 : -0.1), 0), 1) }
        .accessibilityIdentifier("dial-" + name.lowercased())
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
                        desk.paint(hex, desk.nib)
                        desk.closeMenu()
                    } label: {
                        Dot(color: Color(Ink.color(hex, dark: desk.dark)), on: desk.tool == desk.nib && desk.ink(of: desk.nib) == hex)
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
                    Image(systemName: "eraser").font(.system(size: 19, weight: .medium)).foregroundStyle(Color.sign.opacity(0.85))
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
                        Image(systemName: "doc.on.clipboard").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.sign.opacity(0.85))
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
