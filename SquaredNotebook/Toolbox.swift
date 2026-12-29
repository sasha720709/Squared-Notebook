import SwiftUI

/// On which side of the page the tools are.
enum Dock: String, CaseIterable {
    case top, bottom, left, right
    /// Beside the page they stand below each other.
    var upright: Bool { self == .left || self == .right }

    var name: LocalizedStringKey {
        switch self {
        case .top: "At the top"
        case .bottom: "At the bottom"
        case .left: "On the left"
        case .right: "On the right"
        }
    }

    static var kept: Dock {
        get { UserDefaults.standard.string(forKey: "dock").flatMap(Dock.init) ?? .top }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "dock") }
    }
}

extension EnvironmentValues {
    /// On which side of the page the glass is that a button stands in.
    @Entry var dock = Dock.top
}

/// The tools in a glass of their own, or on the bar. Taken anywhere, they are carried to another side of the page, where
/// their glass turns and settles by itself.
struct Toolbox<Tools: View>: View {
    let desk: Desk
    let bar: TopBar
    /// How much of the top row the other glasses take, on the left and on the right.
    let left: Double
    let right: Double
    /// How high the row above the tools is, if they have one of their own.
    let above: Double
    /// How much the buttons take of the top and those below them of a side, and how wide the overview of the pages is.
    let head: Double
    let under: [Dock: Double]
    let beside: Double
    /// How much of the right side the answers take.
    let side: Double
    /// There is a bar at the top, where the tools need no glass.
    let solid: Bool
    /// Told how much smaller they have to be.
    @ViewBuilder let tools: (Double) -> Tools

    /// The finger that carries it, how far its middle is from there, and the side that is nearest.
    @State private var finger: CGPoint?
    @State private var grip = CGSize.zero
    @State private var near = Dock.top
    @GestureState private var held = false
    private static var space: String { "toolbox" }

    var body: some View {
        GeometryReader { proxy in
            // The answers stand below a bar.
            let area = CGSize(width: proxy.size.width - (solid && (finger == nil ? desk.dock : near) == .top ? 0 : side), height: proxy.size.height), dock = finger == nil ? desk.dock : near
            ZStack {
                if finger != nil {
                    let size = size(near, area)
                    Capsule().fill(.primary.opacity(0.07)).strokeBorder(.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        .frame(width: size.width, height: size.height)
                        .position(spot(near, area))
                        .id(near)
                        .transition(.opacity)
                }
                box(dock, area)
                    .scaleEffect(finger == nil ? 1 : 1.06)
                    .highPriorityGesture(carry(area))
                    .offset(grip)
                    .position(finger ?? spot(desk.dock, area))
            }
        }
        .coordinateSpace(.named(Self.space))
        .ignoresSafeArea(.keyboard)
        // Also when the system took the finger away.
        .onChange(of: held) { if !held { settle() } }
        .sensoryFeedback(.impact(weight: .light), trigger: near) { _, _ in finger != nil }
    }

    private func box(_ dock: Dock, _ area: CGSize) -> some View {
        let way = dock.upright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let fit = fit(dock, area), thick = bar.tall(fit), end = 6.0
        return way {
            Capsule().fill(.primary.opacity(0.22))
                .frame(width: dock.upright ? 18 : 3.5, height: dock.upright ? 3.5 : 18)
                .frame(width: dock.upright ? thick : TopBar.grip - end, height: dock.upright ? TopBar.grip - end : thick)
                .accessibilityElement()
                .accessibilityLabel("Move the tools")
                .accessibilityIdentifier("toolbox")
                .accessibilityActions {
                    ForEach(Dock.allCases, id: \.self) { side in Button(side.name) { withAnimation(.spring(duration: 0.5, bounce: 0.2)) { desk.put(at: side) } } }
                }
            tools(fit)
        }
        .environment(\.dock, dock)
        .padding(dock.upright ? .bottom : .trailing, end)
        .frame(width: dock.upright ? thick : nil, height: dock.upright ? nil : thick)
        .modifier(Pill(bare: solid && dock == .top && finger == nil))
        .contentShape(Capsule())
        .covers(desk, "tools")
    }

    private func carry(_ area: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(Self.space))
            .updating($held) { _, held, _ in held = true }
            .onChanged { drag in
                // A hand that rests here while the pen writes moves nothing.
                guard finger != nil || !desk.writing else { return }
                if finger == nil {
                    let middle = spot(desk.dock, area)
                    desk.closeMenu()
                    near = desk.dock
                    withAnimation(.snappy(duration: 0.2)) {
                        grip = CGSize(width: middle.x - drag.startLocation.x, height: middle.y - drag.startLocation.y)
                        finger = drag.location
                    }
                } else { finger = drag.location }
                let new = nearest(drag.location, area)
                guard new != near else { return }
                withAnimation(.spring(duration: 0.4, bounce: 0.2)) {
                    // Once it has turned, it hangs with its middle at the finger.
                    if new.upright != near.upright { grip = .zero }
                    near = new
                }
            }
    }

    private func settle() {
        guard finger != nil else { return }
        withAnimation(.spring(duration: 0.5, bounce: 0.24)) {
            desk.put(at: near)
            (finger, grip) = (nil, .zero)
        }
    }

    // MARK: Its places

    private func fit(_ dock: Dock, _ area: CGSize) -> Double {
        let room = switch dock {
        case .top: area.width - left - right - 16
        case .bottom: area.width - beside - 24
        case .left, .right: area.height - head - (under[dock] ?? 0) - 24
        }
        return min(1, max(0.4, (room - TopBar.grip) / max(bar.long(.middle, upright: dock.upright), 1)))
    }

    private func size(_ dock: Dock, _ area: CGSize) -> CGSize {
        let fit = fit(dock, area), long = bar.long(.middle, upright: dock.upright) * fit + TopBar.grip, thick = bar.tall(fit)
        return dock.upright ? CGSize(width: thick, height: long) : CGSize(width: long, height: thick)
    }

    private func spot(_ dock: Dock, _ area: CGSize) -> CGPoint {
        let size = size(dock, area), half = CGSize(width: size.width / 2, height: size.height / 2)
        switch dock {
        case .top:
            // In the middle, for as long as the others leave it there.
            let first = left + 8 + half.width, last = area.width - right - 8 - half.width
            return CGPoint(x: first < last ? min(max(area.width / 2, first), last) : (first + last) / 2, y: solid ? (above + head) / 2 : above + 2 + half.height)
        case .bottom: return CGPoint(x: (area.width + beside) / 2, y: area.height - half.height - 10)
        case .left, .right: return CGPoint(x: dock == .left ? beside + 12 + half.width : area.width - 12 - half.width, y: max(area.height / 2, head + (under[dock] ?? 0) + half.height + 8))
        }
    }

    /// The side that is meant, from anywhere on the screen.
    private func nearest(_ point: CGPoint, _ area: CGSize) -> Dock {
        func away(_ dock: Dock) -> Double {
            let spot = spot(dock, area)
            return hypot((point.x - spot.x) / max(area.width, 1), (point.y - spot.y) / max(area.height, 1))
        }
        return Dock.allCases.min { away($0) < away($1) } ?? .top
    }
}
