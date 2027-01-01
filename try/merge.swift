import SwiftUI
import UIKit

/// What was said while SwiftUI asked.
private enum MergeTold { nonisolated(unsafe) static var lines: [String] = [] }

private struct MergeLead: CustomAnimation {
    let name: String, part: Double, takes: Bool
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        MergeTold.lines.append("  \(name): animate \(value) at \(String(format: "%.4f", time))")
        return time > 0.6 ? nil : value.scaled(by: part)
    }
    nonisolated func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        MergeTold.lines.append("  \(name): takes over from \(type(of: previous.base)) \((previous.base as? MergeLead)?.name ?? "")? \(value) at \(String(format: "%.4f", time))")
        return takes
    }
}

/// The same under another name: is it asked too?
private struct MergeOther: CustomAnimation {
    let lead: MergeLead
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? { lead.animate(value: value, time: time, context: &context) }
    nonisolated func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool { lead.shouldMerge(previous: previous, value: value, time: time, context: &context) }
}

private struct MergeDot: ViewModifier, Animatable {
    var x: Double
    var animatableData: Double { get { x } set { x = newValue } }
    func body(content: Content) -> some View {
        MergeTold.lines.append("shown at \(String(format: "%.1f", x))")
        return content.offset(x: x)
    }
}

@Observable private final class MergePut { var on = false }
private struct MergeStand: View {
    let put: MergePut
    var body: some View { Color.red.frame(width: 20, height: 20).modifier(MergeDot(x: put.on ? 100 : 0)) }
}

extension Try {
    /// "merge": what SwiftUI hands to an animation of one's own when another one is still under way.
    func merge() async {
        for (name, back) in [("added", Animation(MergeLead(name: "two", part: 0.5, takes: false))), ("taken over", Animation(MergeLead(name: "two", part: 0.5, takes: true))), ("taken over by another kind", Animation(MergeOther(lead: MergeLead(name: "two", part: 0.5, takes: true))))] {
            let put = MergePut(), host = UIHostingController(rootView: MergeStand(put: put))
            addChild(host); host.view.frame = CGRect(x: 0, y: 0, width: 300, height: 100); view.addSubview(host.view); host.didMove(toParent: self)
            await wait(0.3)
            MergeTold.lines = []
            withAnimation(Animation(MergeLead(name: "one", part: 0.3, takes: false))) { put.on = true }
            await wait(0.06)
            MergeTold.lines.append("— back")
            withAnimation(back) { put.on = false }
            // As if it took long to make everything anew.
            await wait(0.7)
            say("MERGE \(name)")
            let all = MergeTold.lines, turn = all.firstIndex(of: "— back") ?? 0
            for line in all[max(0, turn - 4)..<min(all.count, turn + 14)] { say("    " + line) }
            say("    …"); for line in all.suffix(5) { say("    " + line) }
            host.view.removeFromSuperview(); host.removeFromParent()
        }
    }
}
