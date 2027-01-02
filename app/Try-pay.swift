import SwiftUI
import UIKit

extension Try {
    /// The page about the subscription, before and after paying, with made-up prices.
    func pay() async {
        let one = Subscription.shared, phone = CommandLine.arguments.contains("iphone")
        var some: [UIImage] = []
        func show(_ language: String, _ size: CGSize, dark: Bool = false, paid: Bool = false, free: Bool = true) async {
            one.paid = paid
            let week = ["he": "7 ימים", "ru": "7 дней", "de": "7 Tage", "ar": "٧ أيام"][language] ?? "7 days"
            one.offers = [.init(term: .year, price: "$19.99", monthly: "$1.67", free: free ? week : nil), .init(term: .month, price: "$2.99")]
            let right = language == "he" || language == "ar"
            let page = SubscriptionPage().environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            let host = UIHostingController(rootView: page)
            host.overrideUserInterfaceStyle = dark ? .dark : .light
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.verticalSizeClass = size.height < 500 ? .compact : .regular
            if phone, size.height > 700 { host.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 0) }
            addChild(host)
            host.view.frame = CGRect(origin: CGPoint(x: 0, y: 60), size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1.2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            some.append(UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) })
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        let normal = phone ? CGSize(width: 393, height: 790) : CGSize(width: 620, height: 800)
        await show("en", normal)
        await show("en", normal, paid: true)
        await show("en", normal, dark: true, free: false)
        await show("he", normal)
        await show("ru", normal)
        await show("de", phone ? CGSize(width: 375, height: 647) : normal)
        if phone { await show("en", CGSize(width: 852, height: 393)) } else { await show("ar", normal) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.4
        let wide = normal.width + 20, high = normal.height + 20
        shots.append(("pay", UIGraphicsImageRenderer(size: CGSize(width: wide * 4, height: high * 2), format: format).image { _ in
            for (index, one) in some.enumerated() { one.draw(at: CGPoint(x: Double(index % 4) * wide, y: Double(index / 4) * high)) }
        }))
        // For Apple's review: the size of an iPhone's screen, whole.
        if phone {
            let big = UIGraphicsImageRendererFormat()
            big.scale = 3; big.opaque = true
            let data = UIGraphicsImageRenderer(size: CGSize(width: 393, height: 852), format: big).pngData { _ in
                UIColor.systemBackground.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: 393, height: 852))
                some[0].draw(at: CGPoint(x: 0, y: 62))
            }.base64EncodedString()
            for start in stride(from: 0, to: data.count, by: 4000) { print("P:" + data.dropFirst(start).prefix(4000)) }
        }
        self.high = true
        say("pay: \(wrong) things wrong")
    }
}
