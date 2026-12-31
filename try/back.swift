import SwiftUI
import UIKit

private struct Came: View {
    @Bindable var spot: Spot
    var body: some View { FolderView(id: spot.path.compactMap { if case .folder(let id) = $0 { id } else { nil } }.last, path: $spot.path) }
    @Observable final class Spot { var path: [Route] = [] }
}

extension Try {
    /// "back 12": swipes to the folder above, fast and slow: what every picture costs under the finger and afterwards, and
    /// how long the longest one stands still. So many notebooks lie on the main page.
    func back() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), spot = Came.Spot(), home = Home.shared
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let many = CommandLine.arguments.compactMap(Int.init).first ?? 12, right = CommandLine.arguments.contains("right")
        home.open = false
        let one = store.addFolder("Third semester", in: nil), all = ["Algorithms", "Computer systems", "Data bases", "Programming", "Statistics", "Logic"].map { store.addFolder($0, in: one.id) }
        for index in 0..<many + 2 {
            let book = make(1, down: false)
            store.update(book) { ($0.name, $0.cover, $0.folder) = ("Notebook \(index)", index % 3 == 0 ? "waves.navy" : nil, index < 2 ? all[5].id : nil) }
            store.touch(book)
        }
        let host = UIHostingController(rootView: AnyView(NavigationStack { Came(spot: spot) }.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Tabs()).environment(Talk()).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
        host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        let size = CGSize(width: 1180, height: 820)
        view.window?.frame.size = CGSize(width: 1180, height: 900)
        host.view.frame = CGRect(origin: .zero, size: size)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(2)
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 0.5
            shots.append((name, UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        func at(_ all: [Double], _ part: Double) -> String { let sorted = all.sorted(); return sorted.isEmpty ? "-" : short(sorted[min(sorted.count - 1, Int(Double(sorted.count) * part))]) }
        func lifts(_ view: UIView) -> [UILongPressGestureRecognizer] {
            (view.gestureRecognizers ?? []).filter { "\(type(of: $0))".contains("DragLift") }.compactMap { $0 as? UILongPressGestureRecognizer } + view.subviews.flatMap(lifts)
        }
        let goals: [(String, UUID, UUID?)] = [("to a folder", all[5].id, one.id), ("to Main", one.id, nil)]
        for (name, long) in [("fast", 0.1), ("slow", 0.4)] {
            for (goal, from, to) in goals {
                var work = [[Double](), []], gaps = [[Double](), []], first: [Double] = []
                for round in 0..<6 {
                    spot.path = Route.to(from, in: store)
                    await wait(1.6)
                    for lift in lifts(host.view) { lift.minimumPressDuration = 0.5 }
                    let all = Meter()
                    if round < 5 { all.start(); await wait(0.1) }
                    let pulled = Meter(), after = Meter(), pictures = round == 5
                    var shown = !pictures
                    if !pictures { pulled.start() }
                    let a = 420.0, b = 620.0
                    await play([Glide(from: CGPoint(x: right ? size.width - a : a, y: 600), to: CGPoint(x: right ? size.width - b : b, y: 603), start: 0.02, long: long, lift: 0)]) { now in
                        if !shown, now > long * 0.8 { shown = true; shot("\(name) \(goal), under the finger") }
                    }
                    let lift = CACurrentMediaTime() * 1000
                    pulled.stop()
                    if !pictures { after.start() }
                    if pictures { for index in 0..<4 { await wait(0.05); shot("\(name) \(goal), \(index)") } }
                    await wait(0.7)
                    after.stop()
                    all.stop()
                    if round < 5 { say("STOPS \(name) \(goal) \(round + 1): \(all.stops(lift))") }
                    for (index, one) in [pulled, after].enumerated() { work[index] += one.work; gaps[index] += one.gaps }
                    first.append(max(after.gaps.max() ?? 0, 0))
                    check(spot.path == Route.to(to, in: store), "\(name) \(goal): it didn't go there")
                    if pictures { shot("\(name) \(goal), there") }
                }
                for (index, when) in ["under the finger", "afterwards"].enumerated() {
                    say("BACK \(name) \(goal), \(when): \(work[index].count) pictures; work, ms: middle \(at(work[index], 0.5)), slow \(at(work[index], 0.9)), most \(at(work[index], 1)); apart: middle \(at(gaps[index], 0.5)), slow \(at(gaps[index], 0.9)), most \(at(gaps[index], 1))")
                }
                say("    longest stop in each round: " + first.map { short($0) }.joined(separator: " "))
            }
        }
        say("back: \(wrong) things wrong")
    }
}
