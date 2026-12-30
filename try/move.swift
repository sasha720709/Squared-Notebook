import SwiftUI
import UIKit

extension Try {
    /// The page about moving from another app, in some languages.
    func move() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        var some: [UIImage] = []
        for language in ["en", "de", "ru", "he"] {
            let all = NavigationStack { MovePage {} }.environment(store).environment(cloud).environment(icloud).environment(reading)
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight)
            let host = UIHostingController(rootView: all)
            host.traitOverrides.activeAppearance = .active
            addChild(host)
            host.view.frame = CGRect(x: 0, y: 0, width: 540, height: 760)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            some.append(UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) })
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("moving", UIGraphicsImageRenderer(size: CGSize(width: 1100, height: 1530), format: format).image { _ in
            for (index, one) in some.enumerated() { one.draw(at: CGPoint(x: index % 2 * 550, y: index / 2 * 770)) }
        }))
        high = true
        say("move: \(wrong) things wrong")
    }
}
