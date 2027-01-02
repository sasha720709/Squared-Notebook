import Observation
import SwiftUI
import UIKit

@MainActor @Observable private final class BubbleState {
    var open = false
    var other = false
}

private struct BubbleHome: View {
    @Bindable var state: BubbleState
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 60) {
                    Button("Here") { state.open = true }
                        .bubble($state.open) { Button("Done") { state.open = false }.padding(40).presentationCompactAdaptation(.popover) }
                    Button("There") { state.other = true }
                        .bubble(Binding { state.other } set: { state.other = $0 }) { Text("More").padding(40) }
                }
                .padding(100)
            }
        }
    }
}

extension Try {
    /// "bubbles": a small window with an arrow closes when its `open` is set back, by a button in it, from outside and when the
    /// iPad is turned, opens again each time, and in a hurry the last word counts. Nothing above or under it goes along.
    /// `Bubble.leaves` comes back once it is gone.
    func bubbles() async {
        let state = BubbleState(), host = UIHostingController(rootView: BubbleHome(state: state))
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 840, height: 800)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Voices.on()
        await wait(1)
        func window() -> UIViewController? { presentedViewController ?? host.presentedViewController }
        func look(_ thing: NSObject, _ name: String, _ deep: Int = 0) -> NSObject? {
            if thing.isAccessibilityElement, thing.accessibilityLabel?.contains(name) == true { return thing }
            guard deep < 60 else { return nil }
            for one in (thing.accessibilityElements as? [NSObject] ?? []) + ((thing as? UIView)?.subviews ?? []) { if let found = look(one, name, deep + 1) { return found } }
            return nil
        }
        /// How long until it is there, or gone.
        func until(_ there: Bool) async -> Int? {
            for tenth in 0..<30 {
                if (window() != nil) == there { return tenth * 100 }
                await wait(0.1)
            }
            return nil
        }
        func expect(_ there: Bool, _ what: String) async {
            let long = await until(there)
            say("  \(what): \(long.map { "after \($0) ms" } ?? "never")")
            check(long != nil, "\(what): the window \(there ? "isn't there" : "is still there")")
            await wait(0.6)
            check((window() != nil) == there, "\(what): later the window is \(there ? "gone" : "there again")")
        }
        for turn in 1...3 {
            state.open = true
            await expect(true, "opened, \(turn)")
            state.open = false
            await expect(false, "set back, \(turn)")
        }
        for turn in 1...3 {
            state.open = true
            await expect(true, "opened for its button, \(turn)")
            let button = window().flatMap { look($0.view, "Done") }
            check(button?.accessibilityActivate() == true, "its button isn't there")
            await expect(false, "its button, \(turn)")
            check(!state.open, "closed, and still said to be open")
        }
        for turn in 1...3 {
            state.other = true
            await expect(true, "the other one, \(turn)")
            NotificationCenter.default.post(name: Notification.Name("Turning"), object: nil)
            await expect(false, "turned, \(turn)")
            check(!state.other, "turned, and still said to be open")
        }
        // In a hurry.
        for (index, pause) in [0.02, 0.05, 0.12, 0.3, 0.5].enumerated() {
            state.open = true
            await wait(pause)
            state.open = false
            await expect(false, "opened and closed within \(Int(pause * 1000)) ms")
            state.open = true
            await expect(true, "opened after that")
            state.open = false
            await wait(pause)
            state.open = true
            await expect(true, "closed and opened within \(Int(pause * 1000)) ms")
            if index % 2 == 0 { state.open = false } else { NotificationCenter.default.post(name: Notification.Name("Turning"), object: nil) }
            await expect(false, "closed after that")
        }
        // Who wants to go on once it is gone: nothing is left of it then, and the next window comes at once.
        for turn in 1...3 {
            state.open = true
            await expect(true, "opened to be left, \(turn)")
            let from = CACurrentMediaTime()
            await Bubble.leaves { state.open = false }
            let long = Int((CACurrentMediaTime() - from) * 1000)
            say("  left, \(turn): after \(long) ms")
            check(window() == nil, "left, \(turn): said to be gone, and still there")
            check(long < 1200, "left, \(turn): that took \(long) ms")
            state.other = true
            await expect(true, "the next one, \(turn)")
            await Bubble.leaves { state.other = false }
            check(window() == nil, "the next one, \(turn): said to be gone, and still there")
            await Bubble.leaves {}
            await wait(0.3)
        }
        check(host.view.window != nil && host.parent === self, "the page under it is gone")
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
        say("bubbles: \(wrong) things wrong")
    }
}
