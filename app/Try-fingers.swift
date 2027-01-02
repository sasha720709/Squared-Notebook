import PencilKit
import SwiftUI
import UIKit

// Fingers that this program itself puts on the screen. UIKit has no public way for that: only for this check, never for the app.

private typealias One = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
private typealias Number = @convention(c) (AnyObject, Selector, Int) -> Void
private typealias Flag = @convention(c) (AnyObject, Selector, Bool) -> Void
private typealias Time = @convention(c) (AnyObject, Selector, Double) -> Void
private typealias Spotted = @convention(c) (AnyObject, Selector, CGPoint, Bool) -> Void
private typealias Add = @convention(c) (AnyObject, Selector, AnyObject, Bool) -> Void
private typealias Raw = @convention(c) (AnyObject, Selector, UnsafeRawPointer?) -> Void
private typealias Nothing = @convention(c) (AnyObject, Selector) -> Void

private var missing: Set<String> = []
private func call<T>(_ object: NSObject, _ name: String, _ type: T.Type, _ act: (T, Selector) -> Void) {
    let selector = NSSelectorFromString(name)
    guard object.responds(to: selector), let code = object.method(for: selector) else {
        if missing.insert(name).inserted { say("nothing answers to \(name)") }
        return
    }
    act(unsafeBitCast(code, to: type), selector)
}

private enum Signal {
    typealias Hand = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32, UInt32, UInt32, Double, Double, Double, Double, Double, UInt8, UInt8, UInt32) -> Unmanaged<AnyObject>?
    typealias Tip = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32, Double, Double, Double, Double, Double, Double, Double, Double, Double, Double, UInt8, UInt8, UInt32) -> Unmanaged<AnyObject>?
    typealias Append = @convention(c) (AnyObject, AnyObject, UInt32) -> Void
    typealias Field = @convention(c) (AnyObject, UInt32, Int, UInt32) -> Void
    static let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    static func function<T>(_ name: String, _ type: T.Type) -> T? {
        guard let code = dlsym(library, name) else { say("no \(name)"); return nil }
        return unsafeBitCast(code, to: type)
    }
    static let hand = function("IOHIDEventCreateDigitizerEvent", Hand.self), tip = function("IOHIDEventCreateDigitizerFingerEventWithQuality", Tip.self)
    static let append = function("IOHIDEventAppendEvent", Append.self), field = function("IOHIDEventSetIntegerValueWithOptions", Field.self)
    static let builtIn = UInt32(0xB0019), option = UInt32(bitPattern: -268_435_456)

    static func made(_ fingers: [Finger]) -> AnyObject? {
        let time = mach_absolute_time()
        guard let hand, let tip, let append, let field, let whole = hand(nil, time, 3, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 1, 0)?.takeRetainedValue() else { return nil }
        field(whole, builtIn, 1, option)
        for finger in fingers {
            let down: UInt8 = finger.touch.phase == .ended ? 0 : 1, mask: UInt32 = finger.touch.phase == .moved ? 4 : 3
            guard let one = tip(nil, time, UInt32(finger.number + 1), 2, mask, finger.at.x, finger.at.y, 0, 0, 0, 5, 5, 1, 1, 1, down, down, 0)?.takeRetainedValue() else { continue }
            field(one, builtIn, 1, option)
            append(whole, one, 0)
        }
        return whole
    }
}

final class Finger {
    /// Or a Pencil.
    static var kind = UITouch.TouchType.direct
    let touch = UITouch(), number: Int
    private(set) var at: CGPoint

    /// What is under a finger. PencilKit wants to know what kind of event asks.
    static func under(_ at: CGPoint, _ window: UIWindow) -> UIView? {
        window.hitTest(at, with: UIApplication.shared.perform(NSSelectorFromString("_touchesEvent"))?.takeUnretainedValue() as? UIEvent)
    }

    /// What answers to a finger there. SwiftUI's gestures aren't on a view, but on what this finds.
    static func responder(_ at: CGPoint, _ window: UIWindow) -> AnyObject? {
        typealias Make = @convention(c) (AnyClass, Selector, CGPoint, Double, AnyObject?) -> Unmanaged<AnyObject>?
        typealias Hit = @convention(c) (AnyObject, Selector, AnyObject?) -> Unmanaged<AnyObject>?
        let name = NSSelectorFromString("contextWithPoint:radius:event:"), hit = NSSelectorFromString("_hitTestWithContext:")
        guard let kind = NSClassFromString("_UIHitTestContext"), let way = class_getClassMethod(kind, name), let code = window.method(for: hit) else { return nil }
        let event = UIApplication.shared.perform(NSSelectorFromString("_touchesEvent"))?.takeUnretainedValue()
        let context = unsafeBitCast(method_getImplementation(way), to: Make.self)(kind, name, at, 0, event)?.takeUnretainedValue()
        return unsafeBitCast(code, to: Hit.self)(window, hit, context)?.takeUnretainedValue()
    }

    init(_ at: CGPoint, _ window: UIWindow, _ number: Int) {
        (self.at, self.number) = (at, number)
        let under = Self.under(at, window)
        call(touch, "setWindow:", One.self) { $0(touch, $1, window) }
        call(touch, "setTapCount:", Number.self) { $0(touch, $1, 1) }
        call(touch, "_setLocationInWindow:resetPrevious:", Spotted.self) { $0(touch, $1, at, true) }
        call(touch, "setView:", One.self) { $0(touch, $1, under) }
        if let one = Self.responder(at, window) { call(touch, "_setResponder:", One.self) { $0(touch, $1, one) } }
        call(touch, "setPhase:", Number.self) { $0(touch, $1, UITouch.Phase.began.rawValue) }
        if Self.kind != .direct { call(touch, "_setType:", Number.self) { $0(touch, $1, Self.kind.rawValue) } }
        if CommandLine.arguments.contains("pointer") { call(touch, "_setType:", Number.self) { $0(touch, $1, UITouch.TouchType.indirectPointer.rawValue) } }
        call(touch, "_setIsTapToClick:", Flag.self) { $0(touch, $1, false) }
        call(touch, "setTimestamp:", Time.self) { $0(touch, $1, ProcessInfo.processInfo.systemUptime) }
        call(touch, "setGestureView:", One.self) { $0(touch, $1, under) }
        mark()
    }

    /// The how manieth tap at this place.
    func tap(_ count: Int) { call(touch, "setTapCount:", Number.self) { $0(touch, $1, count) } }

    func mark() {
        guard let event = Signal.made([self]) else { return }
        call(touch, "_setHidEvent:", Raw.self) { $0(touch, $1, Unmanaged.passUnretained(event).toOpaque()) }
    }

    func be(_ phase: UITouch.Phase, _ new: CGPoint? = nil, when: Double? = nil) {
        call(touch, "setTimestamp:", Time.self) { $0(touch, $1, when ?? ProcessInfo.processInfo.systemUptime) }
        if let new {
            at = new
            call(touch, "_setLocationInWindow:resetPrevious:", Spotted.self) { $0(touch, $1, new, false) }
        }
        call(touch, "setPhase:", Number.self) { $0(touch, $1, phase.rawValue) }
    }

    static func send(_ fingers: [Finger]) {
        guard let event = UIApplication.shared.perform(NSSelectorFromString("_touchesEvent"))?.takeUnretainedValue() as? UIEvent else { return say("no event for touches") }
        call(event, "_clearTouches", Nothing.self) { $0(event, $1) }
        if let signal = Signal.made(fingers) { call(event, "_setHIDEvent:", Raw.self) { $0(event, $1, Unmanaged.passUnretained(signal).toOpaque()) } }
        for finger in fingers { call(event, "_addTouch:forDelayedDelivery:", Add.self) { $0(event, $1, finger.touch, false) } }
        UIApplication.shared.sendEvent(event)
    }
}

/// What one finger does: when it lands, where it goes and when, and when it leaves.
struct Glide {
    var from: CGPoint
    var to: CGPoint
    /// Places on the way, for one that isn't straight.
    var by: [CGPoint] = []
    var land = 0.0
    var start = 0.06
    var long = 0.3
    var lift = 0.02
    var cancelled = false
}

/// Writes down what the gestures decide.
final class Ear: NSObject {
    var told: [String] = []
    var begun = CACurrentMediaTime()
    /// Every step of a pan is told, with its numbers.
    var close = false
    private var heard: Set<ObjectIdentifier> = []

    func listen(to view: UIView) {
        for gesture in view.gestureRecognizers ?? [] where heard.insert(ObjectIdentifier(gesture)).inserted { gesture.addTarget(self, action: #selector(seen)) }
        view.subviews.forEach(listen)
    }

    /// SwiftUI brings some only when a finger has come down.
    func hear(_ gesture: UIGestureRecognizer) { if heard.insert(ObjectIdentifier(gesture)).inserted { gesture.addTarget(self, action: #selector(seen)) } }

    @objc private func seen(_ gesture: UIGestureRecognizer) {
        if "\(type(of: gesture))".contains("WK") { return }
        let state = ["possible", "began", "changed", "ended", "cancelled", "failed"][gesture.state.rawValue]
        if state == "changed", told.last?.contains("\(name(gesture)) changed") == true { return }
        if state != "changed", let pan = gesture as? UIPanGestureRecognizer, let rail = gesture.view as? UIScrollView {
            return tell("\(name(gesture)) \(state) at \(Int(rail.contentOffset.x)), speed \(Int(pan.velocity(in: rail.superview).x))")
        }
        if state != "changed", let pan = gesture as? UIPanGestureRecognizer { return tell("\(name(gesture)) \(state) after \(Int(pan.translation(in: nil).x)), speed \(Int(pan.velocity(in: nil).x))") }
        tell("\(name(gesture)) \(state) (\(gesture.numberOfTouches))")
    }

    func name(_ gesture: UIGestureRecognizer) -> String {
        let on = gesture.view.map { "\(type(of: $0))".replacingOccurrences(of: "(unknown context at", with: "") } ?? "nothing"
        return "\(type(of: gesture))[\(on)]"
    }

    func tell(_ text: String) { told.append(String(format: "%.0f ", (CACurrentMediaTime() - begun) * 1000) + text) }
}

extension Try {
    func touches() async {}

    /// Who hears of a finger, and what is under it.
    func hearing(_ finger: Finger, _ ear: Ear) -> String {
        (finger.touch.gestureRecognizers ?? []).map { "\(ear.name($0))\($0.isEnabled ? "" : " off") \(["possible", "began", "changed", "ended", "cancelled", "failed"][$0.state.rawValue])" }.joined(separator: ", ")
    }

    /// Fingers that go their ways at once. `steady`: what an iPad says too, even when the app is late to hear of it: when each step was made.
    func play(_ ways: [Glide], _ ear: Ear? = nil, steady: Bool = false, half: ((Double) -> Void)? = nil) async {
        guard let window = view.window else { return }
        var fingers: [Finger?] = ways.map { _ in nil }, left = Set<Int>()
        let begun = CACurrentMediaTime(), born = ProcessInfo.processInfo.systemUptime
        ear?.begun = begun
        var asked = false, now = 0.0, last = begun
        while left.count < ways.count {
            // While the app is busy the finger waits: on an iPad nothing that it does meanwhile gets lost.
            let time = CACurrentMediaTime()
            (now, last) = (now + min(time - last, 0.04), time)
            var changed = false, gone: [Int] = []
            for (index, way) in ways.enumerated() where !left.contains(index) {
                guard let finger = fingers[index] else {
                    guard now >= way.land else { continue }
                    fingers[index] = Finger(way.from, window, index)
                    changed = true
                    continue
                }
                if now >= way.start + way.long + way.lift {
                    finger.be(way.cancelled ? .cancelled : .ended, when: steady ? born + now : nil)
                    gone.append(index)
                    changed = true
                    continue
                }
                let part = min(max((now - way.start) / max(way.long, 0.001), 0), 1)
                let all = [way.from] + way.by + [way.to], step = part * Double(all.count - 1), index = min(Int(step), all.count - 2), a = all[index], b = all[index + 1]
                let at = CGPoint(x: a.x + (b.x - a.x) * (step - Double(index)), y: a.y + (b.y - a.y) * (step - Double(index)))
                if hypot(at.x - finger.at.x, at.y - finger.at.y) > 0.4 {
                    finger.be(.moved, at, when: steady ? born + now : nil)
                    changed = true
                } else {
                    finger.be(.stationary, when: steady ? born + now : nil)
                }
            }
            let often = now < 0.16 && CommandLine.arguments.contains("often")
            if often, changed { for finger in fingers.compactMap({ $0 }) { told("finger at \(Int(finger.at.x)) \(Int(finger.at.y)), \(finger.touch.phase.rawValue), before: " + (finger.touch.gestureRecognizers ?? []).map { "\(type(of: $0)) \($0.state.rawValue)" }.joined(separator: ", ")) } }
            if changed { Finger.send(fingers.compactMap { $0 }) }
            if often, changed { for finger in fingers.compactMap({ $0 }) { told("after: " + (finger.touch.gestureRecognizers ?? []).map { "\(type(of: $0)) \($0.state.rawValue)" }.joined(separator: ", ")) } }
            if changed, let ear, ear.close {
                for finger in fingers.compactMap({ $0 }) {
                    for case let pan as UIPanGestureRecognizer in finger.touch.gestureRecognizers ?? [] where !(pan.view is UIScrollView) {
                        ear.hear(pan)
                        ear.tell("at \(Int(now * 1000)): x \(Int(finger.at.x)) \(["possible", "began", "changed", "ended", "cancelled", "failed"][pan.state.rawValue]) way \(Int(pan.translation(in: nil).x)) speed \(Int(pan.velocity(in: nil).x))")
                    }
                }
            }
            if !asked, let ear, now > (ways.map { $0.start + $0.long * 0.6 }.max() ?? 0) {
                asked = true
                for finger in fingers.compactMap({ $0 }) { ear.tell("finger \(finger.number) at \(finger.at) on \(finger.touch.view.map { "\(type(of: $0))" } ?? "nothing") is heard by \(hearing(finger, ear))") }
            }
            half?(now)
            for index in gone {
                left.insert(index)
                fingers[index] = nil
            }
            try? await Task.sleep(for: .milliseconds(7))
        }
    }
}
