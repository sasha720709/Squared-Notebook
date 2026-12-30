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
    let touch = UITouch(), number: Int
    private(set) var at: CGPoint

    /// What is under a finger. PencilKit wants to know what kind of event asks.
    static func under(_ at: CGPoint, _ window: UIWindow) -> UIView? {
        let event = UIApplication.shared.perform(NSSelectorFromString("_touchesEvent"))?.takeUnretainedValue() as? UIEvent
        let plain = window.hitTest(at, with: nil), told = window.hitTest(at, with: event)
        if !Finger.said {
            Finger.said = true
            say("under the finger: \(plain.map { "\(type(of: $0))" } ?? "nothing"), asked with an event of kind \(event?.type.rawValue ?? -1): \(told.map { "\(type(of: $0))" } ?? "nothing")")
            var part = told
            while let one = part, !(one is StripView) {
                say("  \(type(of: one)) \(one.frame), touches \(one.isUserInteractionEnabled), listens \((one.gestureRecognizers ?? []).map { "\(type(of: $0))\($0.isEnabled ? "" : " off")" })")
                if one is PKCanvasView { for sub in one.subviews { say("    has \(type(of: sub)) \(sub.frame), touches \(sub.isUserInteractionEnabled), hidden \(sub.isHidden), holds \(sub.subviews.map { "\(type(of: $0)) \($0.frame) \($0.isUserInteractionEnabled)" })") } }
                part = one.superview
            }
        }
        return told
    }
    static var said = false

    init(_ at: CGPoint, _ window: UIWindow, _ number: Int) {
        (self.at, self.number) = (at, number)
        let under = Self.under(at, window)
        call(touch, "setWindow:", One.self) { $0(touch, $1, window) }
        call(touch, "setTapCount:", Number.self) { $0(touch, $1, 1) }
        call(touch, "_setLocationInWindow:resetPrevious:", Spotted.self) { $0(touch, $1, at, true) }
        call(touch, "setView:", One.self) { $0(touch, $1, under) }
        call(touch, "setPhase:", Number.self) { $0(touch, $1, UITouch.Phase.began.rawValue) }
        if CommandLine.arguments.contains("pointer") { call(touch, "_setType:", Number.self) { $0(touch, $1, UITouch.TouchType.indirectPointer.rawValue) } }
        call(touch, "_setIsTapToClick:", Flag.self) { $0(touch, $1, false) }
        call(touch, "setTimestamp:", Time.self) { $0(touch, $1, ProcessInfo.processInfo.systemUptime) }
        call(touch, "setGestureView:", One.self) { $0(touch, $1, under) }
        mark()
    }

    func mark() {
        guard let event = Signal.made([self]) else { return }
        call(touch, "_setHidEvent:", Raw.self) { $0(touch, $1, Unmanaged.passUnretained(event).toOpaque()) }
    }

    func be(_ phase: UITouch.Phase, _ new: CGPoint? = nil) {
        call(touch, "setTimestamp:", Time.self) { $0(touch, $1, ProcessInfo.processInfo.systemUptime) }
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
struct Way {
    var from: CGPoint
    var to: CGPoint
    var land = 0.0
    var start = 0.06
    var long = 0.3
    var lift = 0.02
}

/// Writes down what the gestures decide.
final class Ear: NSObject {
    var told: [String] = []
    var begun = CACurrentMediaTime()
    private var heard: Set<ObjectIdentifier> = []

    func listen(to view: UIView) {
        for gesture in view.gestureRecognizers ?? [] where heard.insert(ObjectIdentifier(gesture)).inserted { gesture.addTarget(self, action: #selector(seen)) }
        view.subviews.forEach(listen)
    }

    @objc private func seen(_ gesture: UIGestureRecognizer) {
        if "\(type(of: gesture))".contains("WK") { return }
        let state = ["possible", "began", "changed", "ended", "cancelled", "failed"][gesture.state.rawValue]
        if state == "changed", told.last?.contains("\(name(gesture)) changed") == true { return }
        if state != "changed", let pan = gesture as? UIPanGestureRecognizer, let rail = gesture.view as? UIScrollView {
            return tell("\(name(gesture)) \(state) at \(Int(rail.contentOffset.x)), speed \(Int(pan.velocity(in: rail.superview).x))")
        }
        tell("\(name(gesture)) \(state) (\(gesture.numberOfTouches))")
    }

    func name(_ gesture: UIGestureRecognizer) -> String {
        let on = gesture.view.map { "\(type(of: $0))".replacingOccurrences(of: "(unknown context at", with: "") } ?? "nothing"
        return "\(type(of: gesture))[\(on)]"
    }

    func tell(_ text: String) { told.append(String(format: "%.0f ", (CACurrentMediaTime() - begun) * 1000) + text) }
}

/// A notebook the way the app opens it, on top of another page.
struct Opened: View {
    let id: UUID
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            Color.gray.onAppear { if path.isEmpty { path = [.notebook(id)] } }
                .navigationDestination(for: Route.self) { route in if case .notebook(let id) = route { NotebookView(id: id, path: $path).id(id) } }
        }
    }
}

extension StripView {
    /// What the pages lie on, side by side.
    var rail: UIScrollView? {
        func first(_ view: UIView) -> UIScrollView? {
            for part in view.subviews { if let one = part as? UIScrollView ?? first(part) { return one } }
            return nil
        }
        return first(self)
    }
}

extension Try {
    /// Who hears of this finger.
    func hearing(_ finger: Finger, _ ear: Ear) -> String {
        (finger.touch.gestureRecognizers ?? []).map { "\(ear.name($0))\($0.isEnabled ? "" : " off") \(["possible", "began", "changed", "ended", "cancelled", "failed"][$0.state.rawValue])" }.joined(separator: ", ")
    }

    func play(_ ways: [Way], _ ear: Ear? = nil, asks: Bool = false, half: ((Double) -> Void)? = nil) async {
        guard let window = view.window else { return }
        var asked = !asks
        var fingers: [Finger?] = ways.map { _ in nil }, left = Set<Int>()
        let begun = CACurrentMediaTime()
        ear?.begun = begun
        var round = begun
        while left.count < ways.count {
            let now = CACurrentMediaTime() - begun
            if CACurrentMediaTime() - round > 0.03 { ear?.tell("    held up for \(Int((CACurrentMediaTime() - round) * 1000)) ms") }
            round = CACurrentMediaTime()
            var changed = false, gone: [Int] = []
            for (index, way) in ways.enumerated() where !left.contains(index) {
                guard let finger = fingers[index] else {
                    guard now >= way.land else { continue }
                    fingers[index] = Finger(way.from, window, index)
                    ear?.tell("finger \(index) down")
                    changed = true
                    continue
                }
                if now >= way.start + way.long + way.lift {
                    finger.be(.ended)
                    ear?.tell("finger \(index) up")
                    gone.append(index)
                    changed = true
                    continue
                }
                let part = min(max((now - way.start) / max(way.long, 0.001), 0), 1)
                let at = CGPoint(x: way.from.x + (way.to.x - way.from.x) * part, y: way.from.y + (way.to.y - way.from.y) * part)
                if hypot(at.x - finger.at.x, at.y - finger.at.y) > 0.4 {
                    finger.be(.moved, at)
                    changed = true
                } else {
                    finger.be(.stationary)
                }
            }
            if changed {
                let sent = CACurrentMediaTime()
                Finger.send(fingers.compactMap { $0 })
                if CACurrentMediaTime() - sent > 0.015 { ear?.tell("    that took \(Int((CACurrentMediaTime() - sent) * 1000)) ms") }
            }
            half?(now)
            if !asked, now > (ways.map { $0.start + $0.long * 0.6 }.max() ?? 0), let ear {
                asked = true
                for finger in fingers.compactMap({ $0 }) { ear.tell("    finger \(finger.number) is heard by \(hearing(finger, ear))") }
                if let rail = found(StripView.self, in: window)?.rail { ear.tell("    pages at \(Int(rail.contentOffset.x)), drags \(rail.isDragging), turns the page \(rail.isPagingEnabled), enabled \(rail.isScrollEnabled)") }
            }
            for index in gone {
                left.insert(index)
                fingers[index] = nil
            }
            try? await Task.sleep(for: .milliseconds(7))
        }
    }

    func found<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let one = view as? T { return one }
        for part in view.subviews { if let one = found(type, in: part) { return one } }
        return nil
    }

    /// One and two fingers with every tool, where no Pencil has ever touched.
    func touches() async {
        UserDefaults.standard.set(false, forKey: "pencil")
        for key in ["bar", "bar.solid", "dock"] { UserDefaults.standard.removeObject(forKey: key) }
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        let short = CommandLine.arguments.contains("short")
        for down in [false, true] {
            let book = make(5, down: down)
            let host = UIHostingController(rootView: Opened(id: book).environment(store).environment(cloud).environment(icloud).environment(reading))
            addChild(host)
            host.view.frame = view.bounds
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(2)
            guard let strip = found(StripView.self, in: host.view), let desk = strip.desk else { say("no pages"); continue }
            say("\(down ? "downwards" : "sideways"), fingers write: \(strip.fingers), open \(desk.at), window \(view.window?.bounds.size ?? .zero)")
            var stack = strip.next
            while let one = stack, !(one is UINavigationController) { stack = one.next }
            if let stack = stack as? UINavigationController {
                say("  edge \(stack.interactivePopGestureRecognizer.map { "\($0.isEnabled)" } ?? "none")")
                if #available(iOS 26, *) { say("  content \(stack.interactiveContentPopGestureRecognizer.map { "\($0.isEnabled)" } ?? "none")") }
            }
            let ear = Ear()
            if CommandLine.arguments.contains("ruler") {
                desk.pick(.pen)
                desk.go(to: 2)
                await wait(0.8)
                desk.rule()
                await wait(1.5)
                say("ruler on: \(strip.page?.canvas.isRulerActive == true)")
                func chain(_ view: UIView?) -> String {
                    var names: [String] = [], part = view
                    while let one = part { names.append("\(type(of: one))\((one.gestureRecognizers ?? []).isEmpty ? "" : " [" + one.gestureRecognizers!.map { "\(type(of: $0))" }.joined(separator: ", ") + "]")"); part = one.superview }
                    return names.joined(separator: " < ")
                }
                func rulers(_ view: UIView) {
                    if "\(type(of: view))".contains("Ruler") { say("  \(view.convert(view.bounds, to: nil)) \(chain(view))") }
                    view.subviews.forEach(rulers)
                }
                if let window = view.window { rulers(window) }
                ear.listen(to: view.window!)
                for at in [CGPoint(x: 420, y: 480), CGPoint(x: 300, y: 480), CGPoint(x: 420, y: 700)] {
                    say("  at \(at): \(chain(Finger.under(at, view.window!)).prefix(300))")
                }
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
                continue
            }
            func ready(_ tool: Tool) async {
                desk.pick(tool)
                desk.go(to: 2)
                await wait(0.4)
                strip.page?.fitWidth()
                await wait(0.4)
                // From the top of the page.
                if !down, let canvas = strip.page?.canvas { canvas.setContentOffset(CGPoint(x: canvas.contentOffset.x, y: -canvas.contentInset.top), animated: false) }
                await wait(0.1)
                ear.listen(to: view.window!)
                ear.told = []
            }
            func state() -> (strokes: Int, near: Double, at: Int, things: Int) {
                (strip.page?.drawing.strokes.count ?? -1, Double(strip.page?.canvas.zoomScale ?? 0), desk.at, strip.page?.things.count ?? -1)
            }
            func tell(_ name: String, _ before: (strokes: Int, near: Double, at: Int, things: Int), long: Bool) {
                let after = state()
                say("\(name): zoom \(String(format: "%.2f", before.near)) to \(String(format: "%.2f", after.near)), page \(before.at) to \(after.at), strokes \(before.strokes) to \(after.strokes), things \(before.things) to \(after.things)")
                if long { for line in ear.told { say("      " + line) } }
            }
            let middle = CGPoint(x: 420, y: 520)
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: middle.x + x, y: middle.y + y) }
            func place() -> CGRect { strip.page?.whole(in: view) ?? .zero }
            var before = state(), was = place()
            func start(_ tool: Tool, _ near: Double = 1) async {
                await ready(tool)
                if near != 1 {
                    strip.page?.zoom(by: near)
                    await wait(0.6)
                }
                (before, was) = (state(), place())
                ear.told = []
            }
            /// What came of it, and all that was heard if it isn't what it should be.
            func judge(_ name: String, _ right: ((strokes: Int, near: Double, at: Int, things: Int), CGRect) -> Bool) {
                let now = state(), is_ = place(), good = right(now, is_)
                if !good { wrong += 1 }
                say("\(good ? "right" : "WRONG") \(name): zoom \(String(format: "%.2f", before.near)) to \(String(format: "%.2f", now.near)), page \(before.at) to \(now.at), strokes \(before.strokes) to \(now.strokes), things \(before.things) to \(now.things), page at \(Int(was.minX)),\(Int(was.minY)) then \(Int(is_.minX)),\(Int(is_.minY)), zooms \(strip.zooms)")
                if !good || !short { return good ? () : ear.told.prefix(24).forEach { say("      " + $0) } }
                for line in ear.told { say("      " + line) }
            }
            func shoot(_ name: String) {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                shots.append((name, UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
            }
            await start(.pen)
            await play([Way(from: at(-100, 0), to: at(100, 30))], ear, asks: true)
            await wait(1.2)
            judge("one finger writes") { now, place in now.at == before.at && abs(now.near - before.near) < 0.01 && abs(place.minX - was.minX) < 1 && abs(place.minY - was.minY) < 1 }
            let sets: [(Tool, [Double])] = short ? [(.pen, [0, 0.05])] : CommandLine.arguments.contains("brief") ? [(.pen, [0, 0.05]), (.lasso, [0.05])] : [(.pen, [0, 0.05, 0.3]), (.lasso, [0, 0.05]), (.marker, [0.05]), (.eraser, [0.05]), (.shape, [0.05])]
            for (tool, lates) in sets {
                for late in lates {
                    let ms = "\(Int(late * 1000)) ms apart"
                    await start(tool)
                    await play([Way(from: at(-40, -10), to: at(-160, -30), start: late + 0.06), Way(from: at(40, 10), to: at(160, 30), land: late, start: late + 0.06)], ear, asks: short)
                    await wait(0.7)
                    judge("\(tool.rawValue), spread, \(ms)") { now, _ in now.near > before.near * 2 && now.strokes == before.strokes && now.things == before.things && now.at == before.at }
                    await start(tool, 2.5)
                    await play([Way(from: at(-160, 0), to: at(-70, 0), start: late + 0.06), Way(from: at(160, 0), to: at(70, 0), land: late, start: late + 0.06)], ear)
                    await wait(0.8)
                    judge("\(tool.rawValue), together, \(ms)") { now, _ in now.near < before.near * 0.65 && now.strokes == before.strokes && now.things == before.things && now.at == before.at }
                    await start(tool)
                    // Upwards, and it goes on for a while.
                    await play([Way(from: at(-40, 100), to: at(-40, -60), start: late + 0.06, long: 0.2, lift: 0), Way(from: at(40, 100), to: at(40, -60), land: late, start: late + 0.06, long: 0.2, lift: 0)], ear)
                    await wait(1.5)
                    judge("\(tool.rawValue), upwards, \(ms)") { now, place in abs(now.near - before.near) < 0.12 && (down && now.at > before.at || now.strokes == before.strokes && now.things == before.things && place.minY < was.minY - 200) }
                    if !down {
                        for (name, x, rests) in [("on", -300.0, false), ("back", 300.0, false), ("on slowly", -360.0, true), ("a little", -120.0, true)] {
                            await start(tool)
                            await play([Way(from: at(-x / 2 - 40, -40), to: at(x / 2 - 40, -40), start: late + 0.06, long: 0.2, lift: rests ? 0.2 : 0), Way(from: at(-x / 2 + 40, 40), to: at(x / 2 + 40, 40), land: late, start: late + 0.06, long: 0.2, lift: rests ? 0.2 : 0)], ear)
                            await wait(0.9)
                            let to = before.at + (name == "a little" ? 0 : x < 0 ? 1 : -1)
                            judge("\(tool.rawValue), \(name), \(ms)") { now, place in now.at == to && abs(now.near - before.near) < 0.01 && abs(place.minX - was.minX) < 1 }
                        }
                    }
                    for fingers in [2, 3] {
                        await start(tool)
                        // Something to take back, and to bring again.
                        if strip.page?.drawing.strokes.isEmpty == false { strip.page?.wipe() }
                        await wait(0.4)
                        if fingers == 3 { desk.undo() }
                        await wait(0.4)
                        (before, was) = (state(), place())
                        ear.told = []
                        await play((0..<fingers).map { index in
                            let from = at(Double(index) * 80 - 60, Double(index % 2) * 40), land = index == 0 ? 0 : late / Double(fingers - index)
                            return Way(from: from, to: from, land: land, start: late + 0.06 + Double(index) * 0.012, long: 0)
                        }, ear)
                        await wait(1)
                        judge("\(tool.rawValue), \(fingers) fingers tap, \(ms)") { now, _ in (fingers == 2 ? now.strokes > before.strokes : now.strokes < before.strokes) && now.at == before.at && abs(now.near - before.near) < 0.01 && now.things == before.things }
                    }
                }
            }
            if CommandLine.arguments.contains("refused") {
                // How it looks while the app itself zooms.
                for (name, one, other) in [("closer", (40.0, 170.0), (0.0, 0.0)), ("away", (170.0, 60.0), (0.0, 0.0))] {
                    if strip.page?.drawing.strokes.isEmpty == true { desk.undo() }
                    await wait(0.6)
                    await start(.pen, name == "away" ? 2.5 : 1)
                    var many = 0
                    await play([Way(from: at(-one.0, -10), to: at(-one.1, -30), long: 1), Way(from: at(one.0, 10), to: at(one.1, 30), long: 1)], ear) { now in
                        guard now > 0.3 + Double(many) * 0.35, many < 2 else { return }
                        many += 1
                        shoot("\(down ? "down" : "side") \(name) \(Int(now * 1000)) ms, near \(String(format: "%.2f", strip.page?.near ?? 0))")
                    }
                    await wait(0.8)
                    shoot("\(down ? "down" : "side") \(name) at rest, near \(String(format: "%.2f", strip.page?.near ?? 0))")
                    _ = other
                }
            }
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        say("\(wrong) wrong")
        if shots.isEmpty {
            fflush(stdout)
            exit(0)
        }
    }
}
