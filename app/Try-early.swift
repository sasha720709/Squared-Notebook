import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// Pulling past the first page adds one before it, sideways and downwards. The rest has to stay what it was.
    func early() async {
        high = false
        typealias Ways = (name: String, down: Bool, wide: Set<Int>)
        let ways: [Ways] = [("side", false, []), ("down", true, []), ("slides down", true, [0, 1, 2, 3]), ("slides side", false, [0, 1, 2, 3])]
        func rail() -> UIScrollView? { strip.subviews.first?.subviews.compactMap { $0 as? UIScrollView }.first }
        /// Pulls by this much past the first page, or past the last one, as a finger would, and lets go.
        func pull(_ by: Double, end: Bool = false, name: String? = nil) async {
            if strip.down {
                guard let view = strip.page else { return check(false, "no page to pull") }
                let canvas = view.canvas
                strip.begins(view)
                let low = -canvas.contentInset.top, high = canvas.contentSize.height + canvas.contentInset.bottom - canvas.bounds.height
                for part in [0.3, 0.6, 1] { canvas.contentOffset.y = end ? max(high, low) + by * part : low - by * part; await wait(0.03) }
                if let name { await wait(0.35); photo(name) }
                var goal = CGPoint(x: canvas.contentOffset.x, y: end ? high : low)
                let old = view.whole(in: self.view).minY, count = desk.count
                view.scrollViewWillEndDragging(canvas, withVelocity: .zero, targetContentOffset: &goal)
                view.scrollViewDidEndDragging(canvas, willDecelerate: false)
                if abs(by) <= 66 { canvas.contentOffset = goal } else if !end {
                    // The page that was pulled stays under the finger, and from there it makes room for the new one.
                    for _ in 0..<20 where desk.count == count { await Task.yield() }
                    let new = view.whole(in: self.view).minY
                    if desk.count > count { say("  let go at \(short(old)), then at \(short(new))"); check(new > old - 12, "the pulled page jumps from \(short(old)) to \(short(new))") }
                }
            } else {
                guard let rail = rail() else { return check(false, "no rail") }
                strip.scrollViewWillBeginDragging(rail)
                let far = rail.contentSize.width - rail.bounds.width
                for part in [0.3, 0.6, 1] { rail.contentOffset.x = end ? far + by * part : -by * part; await wait(0.03) }
                if let name { await wait(0.35); photo(name) }
                var goal = CGPoint(x: end ? far : 0, y: 0)
                strip.scrollViewWillEndDragging(rail, withVelocity: .zero, targetContentOffset: &goal)
                strip.scrollViewDidEndDragging(rail, willDecelerate: false)
                if abs(by) <= 66 { rail.contentOffset = goal }
            }
        }
        func photo(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }
        for way in ways {
            let name = way.name, book = make(4, down: way.down, wide: way.wide), old = store[book]!.pages
            // Each page can be told from the others.
            for (index, page) in old.enumerated() { try! Disk.write(PKDrawing(strokes: grid.strokes + grid.strokes.prefix(index + 1)).dataRepresentation(), to: Disk.ink(book, page)) }
            store.update(book) {
                $0.marks = [old[1]]
                $0.sheets = [old[0].uuidString: .dots, old[2].uuidString: .lines]
            }
            func whole(_ what: String, new: Int, last: Int = 0) {
                guard let now = store[book] else { return check(false, "\(what): no notebook") }
                check(now.pages.count == 4 + new + last && Array(now.pages.dropFirst(new).prefix(4)) == old, "\(what): the pages aren't the same behind the new ones: \(now.pages.count)")
                check(Set(now.pages).count == now.pages.count && desk.count == now.pages.count, "\(what): \(desk.count) pages said")
                check(now.marks == [old[1]] && now.sheet(old[2]) == .lines && now.sheet(old[0]) == .dots && now.sheet(old[1]) == .squares, "\(what): bookmarks or paper moved")
                for (index, page) in old.enumerated() {
                    let ink = Disk.queue.sync { Disk.drawing(book, page) }.strokes.count
                    check(ink == grid.strokes.count + index + 1, "\(what): page \(index) has \(ink) strokes")
                }
                for page in now.pages.prefix(new) {
                    check(Disk.queue.sync { Disk.drawing(book, page) }.strokes.isEmpty, "\(what): the new page isn't empty")
                    check(now.wide(page) == !way.wide.isEmpty && now.sheet(page) == .dots, "\(what): the new page has another shape or paper")
                }
            }
            open(book)
            await wait(1.3)
            look("\(name): opened", at: 0, keep: true)
            await pull(50)
            await wait(0.6)
            look("\(name): pulled a little", at: 0)
            whole("\(name): pulled a little", new: 0)
            await pull(84, name: "\(name): pulled by 84")
            await wait(0.12)
            photo("\(name): on its way")
            await wait(1.2)
            look("\(name): one before", at: 0, keep: true)
            whole("\(name): one before", new: 1)
            check(strip.page?.id == store[book]?.pages[0] && strip.page?.drawing.strokes.isEmpty == true, "\(name): the new page isn't the open one")
            desk.go(to: 1)
            await wait(1)
            look("\(name): the old first one", at: 1)
            check(strip.page?.id == old[0] && strip.page?.drawing.strokes.count == grid.strokes.count + 1, "\(name): page 2 isn't the old first one")
            desk.go(to: 0)
            await wait(1)
            // A touch stops the pages on the way there.
            await pull(84)
            await wait(0.05)
            if let rail = rail(), !strip.down {
                rail.setContentOffset(CGPoint(x: rail.bounds.width, y: 0), animated: false)
                strip.scrollViewDidEndDragging(rail, willDecelerate: false)
                check(desk.at == 1 && strip.page?.id == store[book]?.pages[1], "\(name): stopped on the way: \(desk.at) is open")
                desk.go(to: 0)
            }
            await wait(1.2)
            look("\(name): two before", at: 0)
            whole("\(name): two before", new: 2)
            await pull(0)
            desk.go(to: 5)
            await wait(1.2)
            await pull(110, end: true)
            await wait(1.4)
            look("\(name): one at the end", at: 6)
            whole("\(name): one at the end", new: 2, last: 1)
            desk.flush()
            open(book)
            await wait(1.2)
            look("\(name): opened again", at: 6)
            whole("\(name): opened again", new: 2, last: 1)
            desk.go(to: 0)
            await wait(1.2)
            // Another page is the open one, although the first is seen.
            if way.down, !way.wide.isEmpty {
                desk.go(to: 1)
                await wait(1.2)
                if let canvas = strip.page?.canvas { canvas.contentOffset.y = -canvas.contentInset.top }
                check(desk.at == 1, "\(name): \(desk.at) is open and not 1")
                await pull(84)
                await wait(1.3)
                look("\(name): three before", at: 0)
                whole("\(name): three before", new: 3, last: 1)
            } else if way.down, let view = strip.page {
                // Whoever zooms means no new page. Zoomed already, it is one.
                strip.begins(view)
                view.canvas.zoomScale *= 1.5
                view.canvas.contentOffset.y = -view.canvas.contentInset.top - 90
                check(!strip.pulled(view), "\(name): zooming adds a page")
                view.canvas.contentOffset.y = -view.canvas.contentInset.top
                await wait(0.3)
                await pull(84, name: "\(name): pulled from near")
                await wait(1.3)
                look("\(name): three before, from near", at: 0)
                whole("\(name): three before", new: 3, last: 1)
            }
            // Switched off, and while it is only read.
            let count = desk.count
            UserDefaults.standard.set(false, forKey: "pull.adds")
            strip.useTool()
            await pull(84)
            await wait(0.6)
            UserDefaults.standard.set(true, forKey: "pull.adds")
            strip.useTool()
            desk.toggleStill()
            await wait(0.6)
            await pull(84)
            await wait(0.6)
            desk.toggleStill()
            check(desk.count == count && store[book]?.pages.count == count, "\(name): a page came although it is switched off, or while it is read")
        }
        say("early: \(wrong) things wrong")
    }
}
