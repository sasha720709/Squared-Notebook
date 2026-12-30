import SwiftUI
import UIKit

/// Where a sign of the editor really is: a view behind it, asked when it is needed.
struct Truth: UIViewRepresentable {
    let item: BarItem
    func makeUIView(context: Context) -> UIView { let view = UIView(); view.isUserInteractionEnabled = false; return view }
    func updateUIView(_ view: UIView, context: Context) { Spots.views[item] = Spots.Held(view) }
}

extension Spots {
    final class Held { weak var view: UIView?; init(_ view: UIView) { self.view = view } }
    static var views: [BarItem: Held] = [:]
    static var log: [String] = []
    /// What the editor itself believes, written down when it looks for a button.
    static var state: [BarItem: CGRect] = [:]
    static var begun = CACurrentMediaTime()

    static func note(_ item: BarItem, _ box: CGRect) {
        signs[item] = box
        guard [.home, .pen, .share, .closer].contains(item) else { return }
        log.append("\(Int((CACurrentMediaTime() - begun) * 1000)) ms \(item.rawValue) \(Int(box.minX)),\(Int(box.minY)) \(Int(box.width))x\(Int(box.height))")
    }
}

extension Try {
    /// The editor opened as a person does it: out of the sheet "Appearance", in front of everything.
    func over() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        for key in ["bar", "bar.board", "bar.canvas", "dock", "bar.solid", "bar.glass"] { UserDefaults.standard.removeObject(forKey: key) }
        for solid in [true, false] {
            say("--- \(solid ? "with" : "without") a bar")
            UserDefaults.standard.set(solid, forKey: "bar.solid")
            UserDefaults.standard.removeObject(forKey: "bar")
            (Spots.signs, Spots.zones, Spots.views, Spots.log, Spots.begun) = ([:], [:], [:], [], CACurrentMediaTime())
            let host = UIHostingController(rootView: Customize().environment(store).environment(cloud).environment(icloud).environment(reading))
            host.modalPresentationStyle = .formSheet
            present(host, animated: true)
            await wait(4)
            for line in Spots.log { say("  \(line)") }
            var top: UIViewController = self
            while let next = top.presentedViewController { top = next }
            guard let window = top.view.window else { return check(false, "no window") }
            say("windows: \(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).map { "\(type(of: $0)) \($0.bounds.size)" })")
            say("in front: \(type(of: top)), \(top.modalPresentationStyle.rawValue), \(top.view.bounds.size), begins at \(top.view.convert(CGPoint.zero, to: nil)), safe \(top.view.safeAreaInsets)")
            func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
            guard let pad = all(top.view).first(where: { "\(type(of: $0))" == "Pad" }) else { return check(false, "no pad") }
            say("pad \(pad.convert(pad.bounds, to: nil)), in the window: \(pad.window === window)")
            var off: [String] = []
            for (item, held) in Spots.views.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                guard let view = held.view, view.window != nil else { off.append("\(item.rawValue): no view"); continue }
                let real = view.convert(view.bounds, to: pad), box = Spots.signs[item] ?? .null
                if hypot(real.midX - box.midX, real.midY - box.midY) > 2 { off.append("\(item.rawValue): measured \(Int(box.midX)),\(Int(box.midY)), is at \(Int(real.midX)),\(Int(real.midY))") }
            }
            say("\(Spots.views.count) signs, \(off.count) not where they were measured")
            for line in off.prefix(12) { say("  \(line)") }
            check(off.isEmpty, "signs aren't where they were measured")
            _ = pad.point(inside: CGPoint(x: 1, y: 1), with: nil)
            let lost = Spots.state.filter { Spots.signs[$0.key] != $0.value }.sorted { $0.key.rawValue < $1.key.rawValue }
            say("the editor knows \(Spots.state.count) signs, \(lost.count) of them wrong")
            for (item, box) in lost.prefix(12) { say("  \(item.rawValue): believes \(Int(box.midX)),\(Int(box.midY)), was told \(Int(Spots.signs[item]?.midX ?? 0)),\(Int(Spots.signs[item]?.midY ?? 0))") }
            check(lost.isEmpty, "the editor has forgotten where signs are")
            shots.append(("over the sheet, \(solid ? "with" : "without") a bar", UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }))
            func place(_ item: BarItem) -> String { TopBar(UserDefaults.standard.data(forKey: "bar") ?? Data(), .book).place(of: item).map { "\($0.zone.rawValue) \($0.index)" } ?? "away" }
            // Away with one from each place, by a finger where it really is.
            for item in [BarItem.pen, .share, .read] {
                guard let view = Spots.views[item]?.view else { check(false, "no \(item.rawValue)"); continue }
                let from = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil), finger = Finger(from, window, 0)
                Finger.send([finger])
                for step in 1...10 {
                    try? await Task.sleep(for: .milliseconds(20))
                    finger.be(.moved, CGPoint(x: from.x, y: from.y + 25 * Double(step)))
                    Finger.send([finger])
                }
                await wait(0.3)
                finger.be(.ended)
                Finger.send([finger])
                await wait(0.9)
                say("\(item.rawValue) at \(Int(from.x)),\(Int(from.y)) heard by \(finger.touch.view.map { "\(type(of: $0))" } ?? "nothing"): \(place(item))")
                check(place(item) == "away", "\(item.rawValue) can't be carried")
            }
            dismiss(animated: false)
            await wait(1)
        }
        for (name, small, moves) in [("grown at once", CGSize(width: 541, height: 600), false), ("grown while it moves", CGSize(width: 541, height: 600), true), ("from nothing", CGSize.zero, false), ("from nothing, moving", CGSize.zero, true), ("narrower while it moves", CGSize(width: 840, height: 900), true)] {
            say("--- \(name)")
            UserDefaults.standard.set(true, forKey: "bar.solid")
            UserDefaults.standard.removeObject(forKey: "bar")
            (Spots.signs, Spots.zones, Spots.views, Spots.log, Spots.begun, Spots.state) = ([:], [:], [:], [], CACurrentMediaTime(), [:])
            let host = UIHostingController(rootView: BarEditor().environment(store).environment(cloud).environment(icloud).environment(reading))
            host.traitOverrides.activeAppearance = .active
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: small)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            host.view.layoutIfNeeded()
            await wait(0.05)
            let large = name.hasPrefix("narrower") ? CGRect(x: 0, y: 0, width: 541, height: 900) : view.bounds
            if moves {
                UIView.animate(withDuration: 0.5) {
                    host.view.frame = large
                    host.view.layoutIfNeeded()
                }
            } else { host.view.frame = large }
            await wait(2)
            for line in Spots.log { say("  \(line)") }
            compare(host.view)
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        say("over: \(wrong) things wrong")
    }

    /// Where the signs are, where they were measured, and what the editor believes.
    func compare(_ view: UIView) {
        func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
        guard let pad = all(view).first(where: { "\(type(of: $0))" == "Pad" }) else { return check(false, "no pad") }
        var off: [String] = []
        for (item, held) in Spots.views.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            guard let view = held.view, view.window != nil else { off.append("\(item.rawValue): no view"); continue }
            let real = view.convert(view.bounds, to: pad), box = Spots.signs[item] ?? .null
            if hypot(real.midX - box.midX, real.midY - box.midY) > 2 { off.append("\(item.rawValue): measured \(Int(box.midX)),\(Int(box.midY)), is at \(Int(real.midX)),\(Int(real.midY))") }
        }
        say("\(Spots.views.count) signs, \(off.count) not where they were measured")
        for line in off.prefix(30) { say("  \(line)") }
        check(off.isEmpty, "signs aren't where they were measured")
        _ = pad.point(inside: CGPoint(x: 1, y: 1), with: nil)
        let lost = Spots.state.filter { Spots.signs[$0.key] != $0.value }
        say("the editor knows \(Spots.state.count) signs, \(lost.count) of them wrong")
        check(lost.isEmpty, "the editor has forgotten where signs are")
    }
}
