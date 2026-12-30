import PencilKit
import UIKit

/// What happened to the ink of each canvas, and when.
enum Leaf {
    static var on = false
    /// With 0 the repair does nothing.
    static var mode = 1
    static var times = 0, spent = 0.0, made = 0, making = 0.0
    static var notes: [(at: Double, view: ObjectIdentifier, what: String)] = []
    static func note(_ view: AnyObject, _ what: String) { if on { notes.append((CACurrentMediaTime(), ObjectIdentifier(view), what)) } }
}

extension Try {
    /// Empty pages that show ink, and how many dark points each.
    func haunted() -> [(index: Int, view: PageView, many: Int)] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
        guard let picture = image.cgImage else { return [] }
        let wide = picture.width, high = picture.height
        var bytes = [UInt8](repeating: 0, count: wide * high * 4)
        CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
        return alive().compactMap { one in
            guard one.view.drawing.strokes.isEmpty else { return nil }
            let part = one.place.intersection(CGRect(x: 0, y: 102, width: strip.room.width, height: Double(high) - 102)).intersection(one.view.convert(one.view.bounds, to: strip))
            guard !part.isNull, part.width > 4, part.height > 4 else { return nil }
            var many = 0
            for row in Int(part.minY) + 1..<Int(part.maxY) - 1 { for column in Int(part.minX) + 1..<Int(part.maxX) - 1 where bytes[(row * wide + column) * 4] < 90 && bytes[(row * wide + column) * 4 + 2] < 90 { many += 1 } }
            return many > 0 ? (one.index, one.view, many) : nil
        }
    }

    /// Goes to an empty page of a real notebook and zooms it at once or a little later. With 0 as the app was before.
    func visit() async {
        for down in [true, false] {
            let book = make(12, down: down)
            for (index, page) in (store[book]?.pages ?? []).enumerated() where index % 2 == 1 { try! Disk.write(PKDrawing().dataRepresentation(), to: Disk.ink(book, page)) }
            for mode in [0, 1] {
                Leaf.mode = mode
                open(book)
                await wait(1.2)
                for pause in [0.0, 0.05, 0.3, 1.5] {
                    var during = 0, soon = 0, late = 0, again = 0, tried = 0
                    (Leaf.times, Leaf.spent, Leaf.made, Leaf.making) = (0, 0, 0, 0)
                    for round in 0..<10 {
                        // From a page with ink, a near one or one far away.
                        desk.go(to: [0, 6, 2, 8, 4][round % 5])
                        await wait(0.7)
                        desk.go(to: [1, 9, 5, 3, 11][round % 5])
                        // To a neighbour it glides.
                        await wait(pause)
                        func zoom() async { for step in 0..<20 { strip.page?.canvas.zoomScale *= step < 10 ? 0.97 : 1.02; await wait(0.012) } }
                        await zoom()
                        tried += 1
                        if !haunted().isEmpty { during += 1 }
                        await wait(0.3)
                        if !haunted().isEmpty { soon += 1 }
                        await wait(0.6)
                        if !haunted().isEmpty { late += 1 }
                        await zoom()
                        if !haunted().isEmpty { again += 1 }
                    }
                    say("\(down ? "down" : "side"), \(mode == 0 ? "any canvas" : "a canvas without ink"), zoomed \(pause) s after the page came: ghosts of \(tried): right after the zoom \(during), 0.3 s later \(soon), 0.9 s later \(late), zoomed once more \(again); \(Leaf.made) new, \(short(Leaf.making * 1000 / Double(max(Leaf.made, 1)))) ms each, \(Leaf.times) pages brought, \(short(Leaf.spent * 1000 / Double(max(Leaf.times, 1)))) ms each")
                }
            }
        }
        fflush(stdout)
        exit(0)
    }

    /// One canvas goes from a page with ink to an empty one, and is zoomed at once: by the next empty page, or by fingers.
    func haunt() async {
        for down in [true, false] {
            let book = make(3, down: down)
            open(book)
            await wait(1.2)
            guard let page = strip.page else { return }
            let id = page.id, place = page.canvas.contentOffset
            func load(_ ink: PKDrawing, _ near: Double) { page.load(id, ink, nil, nil, Paper.size, .squares, .blue, [], [], board: false, at: down ? (near, place) : nil); if !down { page.canvas.zoomScale *= near } }
            if CommandLine.arguments.contains("later") {
                // How long after the page has come can a zoom bring the old ink back?
                for mode in CommandLine.arguments.contains("final") ? [1] : [0, 1, 2] {
                    for pause in [0.0, 0.3, 1.5] {
                        var during = 0, soon = 0, late = 0, again = 0
                        for _ in 0..<6 {
                            Leaf.mode = mode
                            load(grid, 1)
                            await wait(0.4)
                            load(PKDrawing(), 1.3)
                            await wait(pause)
                            func zoom() async { for step in 0..<20 { page.canvas.zoomScale *= step < 10 ? 0.97 : 1.02; await wait(0.012) } }
                            await zoom()
                            if !haunted().isEmpty { during += 1 }
                            await wait(0.3)
                            if !haunted().isEmpty { soon += 1 }
                            await wait(0.6)
                            if !haunted().isEmpty { late += 1 }
                            await zoom()
                            if !haunted().isEmpty { again += 1 }
                        }
                        say("\(down ? "down" : "side"), \(["without the repair", "with the repair", "also at each step of the zoom"][mode]), zoomed \(pause) s after the page came: ghosts of 6: right after the zoom \(during), 0.3 s later \(soon), 0.9 s later \(late), zoomed once more \(again)\(Leaf.times > 0 ? ", \(Leaf.times) times drawn anew, \(short(Leaf.spent * 1000 / Double(Leaf.times))) ms each" : "")")
                        (Leaf.times, Leaf.spent) = (0, 0)
                    }
                }
                continue
            }
            for mode in CommandLine.arguments.contains("final") ? [1] : [0, 1] {
                for way in ["another empty page at once", "after 10 ms", "after 25 ms", "after 60 ms", "zoomed by fingers", "zoomed a little later"] {
                    var soon = 0, late = 0
                    for _ in 0..<10 {
                        Leaf.mode = mode
                        load(grid, 1)
                        await wait(0.3)
                        load(PKDrawing(), 1.6)
                        switch way {
                        case "after 10 ms": await wait(0.01)
                        case "after 25 ms": await wait(0.025)
                        case "after 60 ms": await wait(0.06)
                        case "zoomed a little later": await wait(0.05)
                        default: break
                        }
                        if way.hasPrefix("zoomed") {
                            for step in 0..<20 {
                                page.canvas.zoomScale *= step < 10 ? 0.97 : 1.02
                                await wait(0.012)
                            }
                        } else { load(PKDrawing(), 1) }
                        await wait(0.2)
                        if !haunted().isEmpty { soon += 1 }
                        await wait(0.7)
                        if !haunted().isEmpty { late += 1 }
                    }
                    say("\(down ? "down" : "side"), \(mode == 0 ? "without" : "with") the repair, \(way): ghosts \(soon) of 10 at first, \(late) of 10 a little later")
                }
            }
        }
        fflush(stdout)
        exit(0)
    }

    /// Leafs through pages too fast for their ink to be drawn, and tries what takes away ink that stays behind.
    func leaf() async {
        let dot = PKDrawing(strokes: [grid.strokes[0]])
        let remedies: [(String, (PageView) -> Void)] = [
            ("empty again", { $0.canvas.drawing = PKDrawing() }),
            ("a dot and empty", { $0.canvas.drawing = dot; $0.canvas.drawing = PKDrawing() }),
            ("a dot, later empty", { one in one.canvas.drawing = dot; DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { one.canvas.drawing = PKDrawing() } }),
            ("scrolled", { $0.canvas.contentOffset.y += 1; $0.canvas.contentOffset.y -= 1 }),
            ("hidden for a moment", { one in one.canvas.isHidden = true; DispatchQueue.main.async { one.canvas.isHidden = false } })
        ]
        var tried: [String: (Int, Int)] = [:]
        for down in [true, false] {
            let book = make(12, down: down, wide: [2, 3, 6, 7, 10])
            for (index, page) in (store[book]?.pages ?? []).enumerated() where index % 2 == 1 { try! Disk.write(PKDrawing().dataRepresentation(), to: Disk.ink(book, page)) }
            open(book)
            await wait(1.2)
            var found = 0, turns = 0, told = 0, first = 0
            let end = CACurrentMediaTime() + 170
            while CACurrentMediaTime() < end {
                turns += 1
                Leaf.notes = []
                Leaf.on = true
                let begun = CACurrentMediaTime(), pause = [0.03, 0.06, 0.12, 0.2].randomElement()!
                let all = (0..<Int.random(in: 2...4)).map { _ in Int.random(in: 0..<12) } + [[1, 3, 5, 7, 9, 11].randomElement()!]
                for index in all {
                    Leaf.note(self, "go \(index)")
                    desk.go(to: index)
                    await wait(pause)
                }
                await wait(0.5)
                if !haunted().isEmpty { first += 1 }
                await wait(0.6)
                var ghosts = haunted()
                Leaf.on = false
                guard !ghosts.isEmpty else { continue }
                found += 1
                if told < 6, let one = ghosts.first {
                    told += 1
                    say("ghost on page \(one.index), \(one.many) dark points, after \(all) every \(pause) s, hidden \(one.view.isHidden), alpha \(one.view.alpha), zoom \(short(one.view.canvas.zoomScale)), strokes \(one.view.canvas.drawing.strokes.count)")
                    say("    " + Leaf.notes.filter { $0.view == ObjectIdentifier(one.view) || $0.view == ObjectIdentifier(self) }.map { "\(Int(($0.at - begun) * 1000)) \($0.what)" }.joined(separator: ", "))
                }
                await wait(1.5)
                ghosts = haunted()
                if ghosts.isEmpty { tried["by itself", default: (0, 0)].0 += 1; continue }
                tried["by itself", default: (0, 0)].1 += 1
                for (name, remedy) in remedies.shuffled() {
                    for one in ghosts { remedy(one.view) }
                    await wait(0.7)
                    ghosts = haunted()
                    if ghosts.isEmpty { tried[name, default: (0, 0)].0 += 1; break }
                    tried[name, default: (0, 0)].1 += 1
                }
            }
            say("\(down ? "down" : "side"): \(turns) times leafed through, ghosts \(found) times, \(first) half a second earlier")
        }
        for (name, count) in tried.sorted(by: { $0.key < $1.key }) { say("  \(name): helped \(count.0), didn't \(count.1)") }
        fflush(stdout)
        exit(0)
    }
}
