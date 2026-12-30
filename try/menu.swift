import SwiftUI
import UIKit

/// How long the main thread works while the menu opens and closes, picture by picture.
private final class Meter: NSObject {
    var gaps: [Double] = [], work: [Double] = []
    private var link: CADisplayLink?, last = 0.0, spent = 0.0
    static var now: Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }
    func start() { link = CADisplayLink(target: self, selector: #selector(step)); link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); link?.add(to: .main, forMode: .common) }
    func stop() { link?.invalidate() }
    @objc func step(_ link: CADisplayLink) {
        let time = CACurrentMediaTime() * 1000, now = Self.now
        if last > 0 { gaps.append(time - last); work.append(now - spent) }
        (last, spent) = (time, now)
    }
}

extension Try {
    func menu() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let many = CommandLine.arguments.compactMap(Int.init).first ?? 12
        for index in 0..<4 { _ = store.addFolder("Semester \(index + 1)", in: nil) }
        for index in 0..<many {
            let book = make(1, down: false)
            store.update(book) { ($0.name, $0.cover) = ("Notebook \(index)", index % 3 == 0 ? "waves.navy" : index % 3 == 1 ? "stripes.sand" : nil) }
            store.touch(book)
        }
        Home.shared.open = false
        let host = UIHostingController(rootView: AnyView(LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading)))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        if CommandLine.arguments.contains("hebrew") { host.traitOverrides.layoutDirection = .rightToLeft }
        addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 1180, height: 820)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 0.6
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        await wait(4)
        var gaps: [Double] = [], work: [Double] = []
        for _ in 0..<8 {
            let meter = Meter()
            meter.start()
            Home.shared.toggle(false)
            await wait(0.5)
            meter.stop()
            gaps += meter.gaps; work += meter.work
            await wait(0.5)
        }
        let sorted = work.sorted(), wide = gaps.sorted()
        func at(_ all: [Double], _ part: Double) -> String { all.isEmpty ? "-" : short(all[min(all.count - 1, Int(Double(all.count) * part))]) }
        say("MENU \(CommandLine.arguments.dropFirst().joined(separator: " ")): \(work.count) pictures in 8 moves; work for each, ms: middle \(at(sorted, 0.5)), slow \(at(sorted, 0.9)), most \(at(sorted, 1)), all \(short(work.reduce(0, +))); from one to the next, ms: middle \(at(wide, 0.5)), slow \(at(wide, 0.9)), most \(at(wide, 1))")
        if CommandLine.arguments.contains("seen") {
            shot("closed")
            for name in ["opening", "closing"] {
                Home.shared.toggle(false)
                await wait(0.12); shot(name + " early"); await wait(0.12); shot(name + " later"); await wait(1); shot(name + " done")
            }
            if let pages = Self.scrolls(host.view).max(by: { $0.bounds.width < $1.bounds.width }) {
                pages.setContentOffset(CGPoint(x: 0, y: pages.contentSize.height - pages.bounds.height), animated: false)
                await wait(1); shot("at the end")
                Home.shared.toggle(false)
                await wait(0.15); shot("at the end, opening"); await wait(1); shot("at the end, open")
            }
        }
        high = true
    }
    private static func scrolls(_ view: UIView) -> [UIScrollView] { view.subviews.flatMap { ($0 as? UIScrollView).map { [$0] } ?? [] + scrolls($0) } }
}
