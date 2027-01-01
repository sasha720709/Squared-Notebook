import SwiftUI
import UIKit

/// What was said while SwiftUI asked.
private enum Told { nonisolated(unsafe) static var lines: [String] = [] }

private struct Lead: CustomAnimation {
    let name: String, part: Double, takes: Bool
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        Told.lines.append("  \(name): animate \(value) at \(String(format: "%.4f", time))")
        return time > 0.6 ? nil : value.scaled(by: part)
    }
    nonisolated func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        Told.lines.append("  \(name): takes over from \(type(of: previous.base)) \((previous.base as? Lead)?.name ?? "")? \(value) at \(String(format: "%.4f", time))")
        return takes
    }
}

/// The same under another name: is it asked too?
private struct Other: CustomAnimation {
    let lead: Lead
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? { lead.animate(value: value, time: time, context: &context) }
    nonisolated func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool { lead.shouldMerge(previous: previous, value: value, time: time, context: &context) }
}

private struct Dot: ViewModifier, Animatable {
    var x: Double
    var animatableData: Double { get { x } set { x = newValue } }
    func body(content: Content) -> some View {
        Told.lines.append("shown at \(String(format: "%.1f", x))")
        return content.offset(x: x)
    }
}

@Observable private final class Put { var on = false }
private struct Stand: View {
    let put: Put
    var body: some View { Color.red.frame(width: 20, height: 20).modifier(Dot(x: put.on ? 100 : 0)) }
}

extension Try {
    /// "merge": what SwiftUI hands to an animation of one's own when another one is still under way.
    func merge() async {
        for (name, back) in [("added", Animation(Lead(name: "two", part: 0.5, takes: false))), ("taken over", Animation(Lead(name: "two", part: 0.5, takes: true))), ("taken over by another kind", Animation(Other(lead: Lead(name: "two", part: 0.5, takes: true))))] {
            let put = Put(), host = UIHostingController(rootView: Stand(put: put))
            addChild(host); host.view.frame = CGRect(x: 0, y: 0, width: 300, height: 100); view.addSubview(host.view); host.didMove(toParent: self)
            await wait(0.3)
            Told.lines = []
            withAnimation(Animation(Lead(name: "one", part: 0.3, takes: false))) { put.on = true }
            await wait(0.06)
            Told.lines.append("— back")
            withAnimation(back) { put.on = false }
            // As if it took long to make everything anew.
            await wait(0.7)
            say("MERGE \(name)")
            let all = Told.lines, turn = all.firstIndex(of: "— back") ?? 0
            for line in all[max(0, turn - 4)..<min(all.count, turn + 14)] { say("    " + line) }
            say("    …"); for line in all.suffix(5) { say("    " + line) }
            host.view.removeFromSuperview(); host.removeFromParent()
        }
    }
}
