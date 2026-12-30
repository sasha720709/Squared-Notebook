import SwiftUI
import UIKit

extension Try {
    /// The first start: the welcome over the home screen, what lies under it, and whether the signs jump afterwards.
    func hello() async {
        if CommandLine.arguments.contains("heads") {
            let doer = Doer(.organizing).wrappedValue
            say("somebody for organizing: \(doer.ready), at work \(Organizing.shared.work != nil), key window \(view.window?.isKeyWindow == true), app \(UIApplication.shared.applicationState.rawValue), look \(view.traitCollection.activeAppearance.rawValue)")
            let all = VStack(spacing: 20) {
                PaneHead(title: "Ready", action: "Set it up", ready: true, close: {}) {}
                PaneHead(title: "Not ready", action: "Set it up", ready: false, close: {}) {}
                Button("Bordered, ready") {}.buttonStyle(.borderedProminent)
                Button("Bordered, not ready") {}.buttonStyle(.borderedProminent).disabled(true)
            }.padding(30).background(Color.white)
            for active in [false, true] {
                let host = UIHostingController(rootView: all)
                if active { host.traitOverrides.activeAppearance = .active }
                addChild(host)
                host.view.frame = CGRect(x: 0, y: 0, width: 520, height: 320)
                view.addSubview(host.view)
                host.didMove(toParent: self)
                await wait(0.8)
                shots.append(("active \(active)", UIGraphicsImageRenderer(size: host.view.bounds.size).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
                host.willMove(toParent: nil); host.view.removeFromSuperview(); host.removeFromParent()
            }
            high = true
            return
        }
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        for key in ["welcomed", "news", "clues", "ai.asked"] { UserDefaults.standard.removeObject(forKey: key) }
        let first = First.shared
        first.begin(store)
        check(first.open, "no welcome at the first start")
        func put(_ all: some View, _ size: CGSize, dark: Bool = false) -> UIViewController {
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading)))
            addChild(host)
            host.overrideUserInterfaceStyle = dark ? .dark : .light
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            return host
        }
        func away(_ host: UIViewController) {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        func shot(_ host: UIViewController, _ part: CGRect? = nil, _ scale: CGFloat = 1) -> UIImage {
            let format = UIGraphicsImageRendererFormat(), part = part ?? host.view.bounds
            format.scale = scale
            return UIGraphicsImageRenderer(size: part.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds.offsetBy(dx: -part.minX, dy: -part.minY), afterScreenUpdates: false) }
        }
        let home = put(LibraryView(), CGSize(width: 1180, height: 820))
        await wait(0.9)
        shots.append(("home at 0.9 s", shot(home)))
        await wait(2.6)
        shots.append(("home at 3.5 s", shot(home)))
        first.done()
        check(UserDefaults.standard.integer(forKey: "news") == News.updates.count, "the news would open")
        let start = CACurrentMediaTime()
        await wait(1.2)
        shots.append(("after Start", shot(home)))
        // The sign of the settings jumps after two seconds.
        var frames: [(Double, UIImage)] = []
        while CACurrentMediaTime() - start < 2.9 {
            let now = CACurrentMediaTime() - start
            if now > 1.9 { frames.append((now, shot(home, CGRect(x: 0, y: 700, width: 300, height: 120)))) }
            await wait(0.03)
        }
        say("jumps of settings \(first.jumps[.settings] ?? 0), \(frames.count) pictures of it")
        // All of them on one sheet, four beside each other.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let shown = frames.filter { $0.0 > 1.95 }
        shots.append(("the settings jump", UIGraphicsImageRenderer(size: CGSize(width: 1180, height: Double((shown.count + 4) / 5) * 80), format: format).image { _ in
            for (index, one) in shown.enumerated() {
                let at = CGPoint(x: Double(index % 5) * 236, y: Double(index / 5) * 80)
                UIGraphicsGetCurrentContext()?.saveGState()
                UIBezierPath(rect: CGRect(x: at.x, y: at.y, width: 230, height: 76)).addClip()
                one.1.draw(at: CGPoint(x: at.x, y: at.y - 44))
                (String(format: "%.2f", one.0) as NSString).draw(at: CGPoint(x: at.x + 180, y: at.y + 30), withAttributes: [.font: UIFont.systemFont(ofSize: 13)])
                UIGraphicsGetCurrentContext()?.restoreGState()
            }
        }))
        await wait(5.5)
        say("jumps of settings \(first.jumps[.settings] ?? 0), of customize \(first.jumps[.customize] ?? 0)")
        check(first.jumps[.settings] == 3, "the settings jumped \(first.jumps[.settings] ?? 0) times")
        // A notebook is opened and closed: now it is the turn of Customize.
        first.leave()
        first.home()
        await wait(2.5)
        check((first.jumps[.customize] ?? 0) == 1, "customize jumped \(first.jumps[.customize] ?? 0) times")
        first.found(.settings)
        await wait(3)
        check(first.jumps[.ai] == 2, "the AI jumped \(first.jumps[.ai] ?? 0) times")
        check((UserDefaults.standard.stringArray(forKey: "clues") ?? []).isEmpty, "something would come again: \(UserDefaults.standard.stringArray(forKey: "clues") ?? [])")
        first.begin(store)
        check(!first.open, "the welcome would come again")
        away(home)
        for (name, size, dark, low) in [("upright", CGSize(width: 820, height: 880), false, false), ("iPhone", CGSize(width: 393, height: 852), false, false), ("iPhone on its side", CGSize(width: 852, height: 393), false, true), ("small iPhone on its side", CGSize(width: 667, height: 375), true, true), ("a very small window", CGSize(width: 420, height: 440), false, false)] {
            let one = put(low ? AnyView(Welcome().environment(\.verticalSizeClass, .compact)) : AnyView(Welcome()), size, dark: dark)
            await wait(3.4)
            shots.append((name, shot(one)))
            away(one)
        }
        let organize = put(ZStack { Color.gray.opacity(0.4); OrganizeView() }, CGSize(width: 620, height: 360))
        await wait(0.8)
        shots.append(("Organize without an AI", shot(organize)))
        away(organize)
        say("hello: \(wrong) things wrong")
        high = true
    }
}
