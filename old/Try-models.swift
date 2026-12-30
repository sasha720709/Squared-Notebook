import SwiftUI
import UIKit

extension Try {
    /// The AIs on this device in the settings: none is here, two are, one is coming, in English and German, and on an iPhone.
    func models() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        var some: [UIImage] = []
        let local = LocalAI.shared, all = LocalModel.fitting
        say("fitting: \(all.map(\.name)), usual \(LocalModel.usual.name)")
        func show(_ language: String, _ size: CGSize, _ whole: Bool = false) async {
            let page = NavigationStack { if whole { AISettings() } else { LocalSettings() } }.environment(store).environment(cloud).environment(icloud).environment(reading)
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight)
            let host = UIHostingController(rootView: page)
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 500 ? .compact : .regular
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1.2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            some.append(UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) })
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        let normal = CGSize(width: 540, height: 860)
        await show("en", normal)
        if let last = all.last {
            (local.coming, local.state) = (last, .coming(0.42))
            await show("de", normal)
            local.coming = nil
        }
        for one in all.suffix(3) { one.here = true }
        if let second = all.dropFirst().first { local.use(second) }
        await show("en", normal)
        await show("he", normal)
        if let last = all.last {
            local.use(last)
            check(LocalAI.chosen == last && Job.naming.name == last.family, "chosen \(LocalAI.chosen.name), quick notes by \(Job.naming.name)")
            await show("en", CGSize(width: 390, height: 860))
            await show("en", normal, true)
            local.remove(last)
            check(LocalAI.chosen != last && LocalAI.ready, "after it was deleted: \(LocalAI.chosen.name), ready \(LocalAI.ready)")
        }
        for one in all { local.remove(one) }
        check(!LocalAI.ready && local.state == .away && local.here.isEmpty, "all were deleted: ready \(LocalAI.ready), \(local.state)")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("models", UIGraphicsImageRenderer(size: CGSize(width: 1650, height: 1740), format: format).image { _ in
            for (index, one) in some.enumerated() { one.draw(at: CGPoint(x: index % 3 * 550, y: index / 3 * 870)) }
        }))
        high = true
        say("models: \(wrong) things wrong")
    }
}
