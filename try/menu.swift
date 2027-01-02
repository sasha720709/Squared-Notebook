import SwiftUI
import UIKit

/// How long the main thread works while the menu opens and closes, picture by picture.
final class Meter: NSObject {
    var gaps: [Double] = [], work: [Double] = []
    /// When each picture came.
    var times: [Double] = []
    var each: (() -> Void)?
    /// All stops while something moves: from the first touch until everything has come to rest, and when, seen from the lift.
    func stops(_ lift: Double, until rest: Double = 400) -> String {
        let long = zip(times, gaps).filter { $0.1 > 24 && $0.0 - $0.1 < lift + rest }.map { "\(Int($0.1)) ms at \(Int($0.0 - $0.1 - lift))" }
        return long.isEmpty ? "none" : long.joined(separator: ", ")
    }
    private var link: CADisplayLink?, last = 0.0, spent = 0.0
    static var now: Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }
    func start() { link = CADisplayLink(target: self, selector: #selector(step)); link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); link?.add(to: .main, forMode: .common) }
    func stop() { link?.invalidate() }
    @objc func step(_ link: CADisplayLink) {
        let time = CACurrentMediaTime() * 1000, now = Self.now
        if last > 0 { times.append(time); gaps.append(time - last); work.append(now - spent) }
        each?()
        (last, spent) = (time, now)
    }
}

extension Try {
    /// "menu 40": swipes for the menu, fast and slow, and the button: what every picture costs. "menu 40 beside": in every
    /// picture, whether the menu lies over a file. "right": from right to left.
    func menu() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), home = Home.shared
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let many = CommandLine.arguments.compactMap(Int.init).first ?? 12, right = CommandLine.arguments.contains("right"), beside = CommandLine.arguments.contains("beside")
        for index in 0..<4 { _ = store.addFolder("Semester \(index + 1)", in: nil) }
        for index in 0..<many {
            let book = make(1, down: false)
            store.update(book) { ($0.name, $0.cover) = ("Notebook \(index)", index % 3 == 0 ? "waves.navy" : index % 3 == 1 ? "stripes.sand" : nil) }
            store.touch(book)
        }
        home.open = false
        let host = UIHostingController(rootView: AnyView(LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
        addChild(host)
        let size = CGSize(width: 1180, height: 820)
        view.window?.frame.size = CGSize(width: 1180, height: 900)
        host.view.frame = CGRect(origin: .zero, size: size)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 0.6
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        /// How far the menu reaches over the nearest file, and how far from it that is.
        func over() -> Double? {
            guard let menu = Behind.here("menu itself").last else { return nil }
            func far(_ view: UIView) -> (near: Double, end: Double) {
                let box = view.convert(view.bounds, to: host.view)
                return right ? (size.width - box.maxX, size.width - box.minX) : (box.minX, box.maxX)
            }
            let end = far(menu).end
            guard end > 0, let near = Behind.here("tile").filter({ $0.convert($0.bounds, to: host.view).intersects(host.view.bounds) }).map({ far($0).near }).min() else { return nil }
            return end - near
        }
        await wait(3)
        func at(_ all: [Double], _ part: Double) -> String { let sorted = all.sorted(); return sorted.isEmpty ? "-" : short(sorted[min(sorted.count - 1, Int(Double(sorted.count) * part))]) }
        func tell(_ name: String, _ work: [Double], _ gaps: [Double]) { say("MENU \(name): \(work.count) pictures; work for each, ms: middle \(at(work, 0.5)), slow \(at(work, 0.9)), most \(at(work, 1)); from one to the next: middle \(at(gaps, 0.5)), slow \(at(gaps, 0.9)), most \(at(gaps, 1))") }
        if CommandLine.arguments.contains("sampled") {
            say("SAMPLE now")
            for _ in 0..<60 { home.grab(false); await wait(0.05); home.release(true, speed: 3000); await wait(0.15) }
            return say("sampled")
        }
        if CommandLine.arguments.contains("stops") {
            for (name, long) in [("fast", 0.1), ("slow", 0.4)] {
                for round in 0..<8 {
                    let opens = !home.open, meter = Meter()
                    meter.start()
                    await wait(0.1)
                    let from = opens ? 200.0 : 620, to = opens ? 440.0 : 380
                    await play([Glide(from: CGPoint(x: right ? size.width - from : from, y: 700), to: CGPoint(x: right ? size.width - to : to, y: 703), start: 0.02, long: long, lift: 0)])
                    let lift = CACurrentMediaTime() * 1000
                    await wait(0.8)
                    meter.stop()
                    say("STOPS menu \(name) \(opens ? "in" : "out") \(round + 1): \(meter.stops(lift))")
                    await wait(0.5)
                }
            }
            return
        }
        // Pulls that aren't meant: everything has to go back to where it was, and never further out than the finger has pulled it.
        if CommandLine.arguments.contains("short") {
            func places() -> [ObjectIdentifier: Double] {
                let all = Behind.here("tile").filter { $0.window != nil } + Behind.here("menu itself")
                return Dictionary(all.map { (ObjectIdentifier($0), Double($0.convert($0.bounds, to: host.view).minX)) }) { $1 }
            }
            /// What stands on the screen now. What is made ready below it, or waits out of sight, comes and goes as it likes.
            func near() -> Set<ObjectIdentifier> {
                Set((Behind.here("tile").filter { $0.window != nil && $0.convert($0.bounds, to: host.view).intersects(host.view.bounds) } + Behind.here("menu itself")).map { ObjectIdentifier($0) })
            }
            func seen() -> Int { Behind.here("tile").filter { $0.convert($0.bounds, to: host.view).intersects(host.view.bounds) }.count }
            // Where everything is while it is closed, and while it is open. A file may go to another row, so each has a way of its own.
            var ends: [[ObjectIdentifier: Double]] = []
            for open in [false, true] {
                if home.open != open { home.toggle(false) }
                await wait(1.5)
                ends.append(places())
            }
            for opens in [true, false] {
                if home.open == opens { home.toggle(false) }
                await wait(1.5)
                let before = places(), count = seen(), mine = near(), other = ends[opens ? 1 : 0]
                /// How much of its way each has gone that stood on the screen.
                func shares() -> [Double] {
                    places().compactMap { one, now in
                        guard mine.contains(one), let from = before[one], let to = other[one], abs(to - from) > 60 else { return nil }
                        return (now - from) / (to - from)
                    }
                }
                shot(opens ? "closed, before" : "open, before")
                for (name, by, long, times) in [("60 points", 60.0, 0.4, 1), ("90 points", 90.0, 0.6, 1), ("60 points, twice at once", 60.0, 0.4, 2), ("30 points", 30.0, 0.2, 1)] {
                    let from = opens ? 200.0 : 620.0, to = opens ? from + by : from - by
                    var led = 0.0, most = 0.0, least = 0.0, apart = 0.0, left = 0.0, way: [String] = []
                    let meter = Meter()
                    meter.each = {
                        let all = shares(), high = all.max() ?? 0, low = all.min() ?? 0
                        if let pull = home.pull { (led, left) = (max(led, pull / home.reach), 0) } else if led > 0, left == 0 { left = CACurrentMediaTime() }
                        (most, least, apart) = (max(most, high), min(least, low), max(apart, high - low))
                        if left > 0, way.count < 12 { way.append("\(Int((CACurrentMediaTime() - left) * 1000)): \(String(format: "%.2f", high))") }
                    }
                    meter.start()
                    for _ in 0..<times {
                        await play([Glide(from: CGPoint(x: right ? size.width - from : from, y: 700), to: CGPoint(x: right ? size.width - to : to, y: 702), start: 0.02, long: long, lift: 0.1)])
                        await wait(0.12)
                    }
                    shot("\(opens ? "in" : "out"), \(name), 0.1 s after")
                    await wait(1.2)
                    meter.stop()
                    let after = places(), off = after.compactMap { one, now in mine.contains(one) ? before[one].map { abs(now - $0) } : nil }.max() ?? -1
                    say("SHORT \(opens ? "in" : "out"), \(name): the finger went \(String(format: "%.2f", led)) of the way, the files between \(String(format: "%.2f", least)) and \(String(format: "%.2f", most)), at most \(String(format: "%.2f", apart)) apart; \(short(off)) points off at the end, \(seen()) of \(count) in sight")
                    say("    ms after it left, how far out: \(way.joined(separator: ", "))")
                    check(home.open != opens && home.pull == nil, "\(name): it counts as meant")
                    check(led > 0, "\(name): it wasn't noticed")
                    check(most < led + 0.03 && least > -0.02, "\(opens ? "in" : "out"), \(name): the files went further than the finger")
                    check(apart < 0.03, "\(opens ? "in" : "out"), \(name): the files don't go together")
                    check(off < 1 && seen() == count, "\(opens ? "in" : "out"), \(name): the files aren't where they were")
                    shot("\(opens ? "in" : "out"), \(name), at rest")
                }
            }
            return say("menu short: \(wrong) things wrong")
        }
        for (name, long) in [("fast", 0.1), ("slow", 0.45), ("button", 0)] {
            var pulled = Meter(), after = Meter(), work = [[Double](), []], gaps = [[Double](), []], most = -1000.0, seen = 0
            for round in 0..<8 {
                let opens = !home.open
                (pulled, after) = (Meter(), Meter())
                let ear = Ear()
                ear.close = true
                ear.listen(to: host.view)
                if beside { for one in [pulled, after] { one.each = { if let now = over() { most = max(most, now); seen += 1 } } } }
                if long > 0 {
                    pulled.start()
                    let from = opens ? 200.0 : 620, to = opens ? 440.0 : 380
                    var shown = !(name == "slow" && round < 2)
                    await play([Glide(from: CGPoint(x: right ? size.width - from : from, y: 700), to: CGPoint(x: right ? size.width - to : to, y: 703), start: 0.02, long: long, lift: 0)], ear) { now in
                        if !shown, now > long * 0.55 { shown = true; shot("\(opens ? "in" : "out"), half way") }
                    }
                    pulled.stop()
                    after.start()
                } else { after.start(); home.toggle(false) }
                if name == "fast", round < 2 { await wait(0.06); shot("\(opens ? "in" : "out"), thrown") }
                await wait(0.5)
                after.stop()
                for (index, one) in [pulled, after].enumerated() { work[index] += one.work; gaps[index] += one.gaps }
                await wait(0.4)
                check(home.open == opens, "\(name) \(round + 1): the menu is \(home.open ? "open" : "closed")")
                if home.open != opens { for line in ear.told { say("    " + line) } }
                if home.open != opens { home.toggle(false); await wait(0.6) }
                if name == "fast", round < 2 { shot(home.open ? "open" : "closed") }
            }
            if long > 0 { tell(name + ", under the finger", work[0], gaps[0]) }
            tell(name + ", afterwards", work[1], gaps[1])
            if beside {
                say("    the menu reaches \(short(most)) points over the nearest file, in \(seen) pictures")
                check(seen > 0 && most < 1, "\(name): the menu lies over a file, by \(short(most)) points")
            }
        }
        say("menu: \(wrong) things wrong")
    }
}
