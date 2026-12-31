import IOSurface
import PencilKit
import SwiftUI
import UIKit

/// What is in the tree of layers, and what of it the screen's own program has to draw apart from the rest.
private struct Census {
    var layers = 0, pixels = 0.0
    var kinds: [String: (count: Int, pixels: Double)] = [:]
    var large: [String: Int] = [:], apart: [String: Int] = [:]

    init(_ root: CALayer) { count(root, root, 1) }

    private mutating func count(_ layer: CALayer, _ root: CALayer, _ copies: Int) {
        guard !layer.isHidden, layer.opacity > 0 else { return }
        layers += copies
        let kind = "\(type(of: layer))" + (layer.delegate.map { " of \(type(of: $0))" } ?? "")
        var wide = 0.0, high = 0.0
        if let contents = layer.contents {
            let thing = contents as CFTypeRef
            if CFGetTypeID(thing) == CGImage.typeID {
                let image = thing as! CGImage
                (wide, high) = (Double(image.width), Double(image.height))
            } else if CFGetTypeID(thing) == IOSurfaceGetTypeID() {
                let surface = thing as! IOSurfaceRef
                (wide, high) = (Double(IOSurfaceGetWidth(surface)), Double(IOSurfaceGetHeight(surface)))
            } else {
                (wide, high) = (layer.bounds.width * layer.contentsScale, layer.bounds.height * layer.contentsScale)
            }
        }
        pixels += wide * high
        var one = kinds[kind] ?? (0, 0)
        one.count += copies
        one.pixels += wide * high
        kinds[kind] = one
        let place = layer.convert(layer.bounds, to: root)
        if max(place.width, place.height) > 2500 { large["\(kind) \(Int(place.width)) x \(Int(place.height))\(layer.masksToBounds ? " cut" : "")\(layer.backgroundColor.map { $0.alpha > 0 ? " coloured" : "" } ?? "")", default: 0] += 1 }
        var why: [String] = []
        if layer.mask != nil { why.append("mask") }
        if layer.compositingFilter != nil { why.append("compositing") }
        if !(layer.filters ?? []).isEmpty { why.append("filters") }
        if !(layer.backgroundFilters ?? []).isEmpty { why.append("filters behind") }
        if layer.shadowOpacity > 0 { why.append("shadow") }
        if layer.shouldRasterize { why.append("raster") }
        if layer.masksToBounds, layer.cornerRadius > 0 { why.append("round") }
        if layer.opacity < 1, !(layer.sublayers ?? []).isEmpty { why.append("opacity") }
        if let shape = layer as? CAShapeLayer, let box = shape.path?.boundingBoxOfPath, max(box.width, box.height) > 3000 { why.append("path \(Int(box.width)) x \(Int(box.height)), line \(short(shape.lineWidth))") }
        if !why.isEmpty { apart["\(why.joined(separator: ", ")): \(kind) \(Int(place.width)) x \(Int(place.height))", default: 0] += 1 }
        let more = (layer as? CAReplicatorLayer)?.instanceCount ?? 1
        for under in layer.sublayers ?? [] { count(under, root, copies * more) }
    }

    func tell(_ name: String) {
        say("\(name): \(layers) layers, \(short(pixels / 1_000_000)) million pixels, \(Try.memory) MB")
        for (kind, one) in kinds.sorted(by: { ($0.value.pixels, $0.value.count) > ($1.value.pixels, $1.value.count) }).prefix(7) { say("    \(one.count) x \(kind), \(short(one.pixels / 1_000_000)) million") }
        for (what, count) in large.sorted(by: { $0.key < $1.key }).prefix(8) { say("    large: \(count) x \(what)") }
        for (what, count) in apart.sorted(by: { $0.key < $1.key }).prefix(10) { say("    apart: \(count) x \(what)") }
    }
}

extension Try {
    static var memory: Int {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let sure = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return sure == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    /// Hard pinches on a whiteboard, one right after the other, so that it gets smaller than it may be. What is drawn then?
    func pinched() async {
        for things in [false, true] {
            for pencil in [false, true] {
                UserDefaults.standard.set(pencil, forKey: "pencil")
                let name = "\(things ? "with things" : "only the word"), \(pencil ? "Pencil" : "fingers write")"
                say("— \(name)")
                let board = store.add("Pinched", in: nil, board: true).id, page = store[board]!.pages[0]
                let middle = CGPoint(x: Board.size.width / 2, y: Board.size.height / 2)
                let strokes = (0..<6).map { index -> PKStroke in
                    let left: Double = middle.x - 200 + Double(index) * 34, high: Double = middle.y - 100
                    var points: [PKStrokePoint] = []
                    for step in 0...16 {
                        let turn: Double = Double(step) * 0.8 + Double(index)
                        let at = CGPoint(x: left + Double(step) * 1.5, y: high + 22 * sin(turn))
                        points.append(PKStrokePoint(location: at, timeOffset: Double(step) * 0.01, size: CGSize(width: 5, height: 5), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2))
                    }
                    return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
                }
                try! Disk.write(PKDrawing(strokes: strokes).dataRepresentation(), to: Disk.ink(board, page))
                if things {
                    let shape = Thing(.box, from: CGPoint(x: middle.x + 60, y: middle.y - 180), to: CGPoint(x: middle.x + 320, y: middle.y - 20), color: "0A84FF")
                    var note = Thing(.note, from: CGPoint(x: middle.x - 220, y: middle.y + 20), to: CGPoint(x: middle.x - 20, y: middle.y + 220), color: "FF9500")
                    note.words = "Hello"
                    var words = Thing(.text, from: CGPoint(x: middle.x + 60, y: middle.y + 60), to: CGPoint(x: middle.x + 200, y: middle.y + 100), color: "000000")
                    words.words = "Hello"
                    words.grow()
                    store.update(board) { $0.things = [page.uuidString: [shape, note, words]] }
                }
                open(board)
                await wait(1.2)
                guard let one = strip.page, let window = view.window else { return check(false, "no page") }
                let canvas = one.canvas
                func zoom() -> String { String(format: "%.4f", canvas.zoomScale) }
                Census(window.layer).tell("opened, zoom \(zoom())")
                one.showAll()
                await wait(0.5)
                say("all of it: zoom \(zoom()), least \(short(canvas.minimumZoomScale))")
                let high = view.bounds.height, at = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
                var least = canvas.zoomScale, asked = 0.0, slow = 0.0, before = CACurrentMediaTime(), low: Census?
                func watch(_: Double) {
                    let now = CACurrentMediaTime()
                    slow = max(slow, now - before)
                    if canvas.zoomScale < least - 0.0005 {
                        least = canvas.zoomScale
                        if now - asked > 0.04 { (low, asked) = (Census(window.layer), now) }
                    }
                    before = CACurrentMediaTime()
                }
                for round in 1...2 {
                    before = CACurrentMediaTime()
                    let ear = Ear()
                    ear.listen(to: view)
                    let far: Double = 0.3 * high, near: Double = 0.03 * high
                    let upper = Glide(from: CGPoint(x: at.x, y: at.y - far), to: CGPoint(x: at.x, y: at.y - near), start: 0.05, long: 0.25)
                    let lower = Glide(from: CGPoint(x: at.x, y: at.y + far), to: CGPoint(x: at.x, y: at.y + near), start: 0.05, long: 0.25)
                    await play([upper, lower], ear, half: watch)
                    say("pinch \(round): zoom \(zoom()), least so far \(String(format: "%.4f", least)), longest pause \(Int(slow * 1000)) ms; \(ear.told.filter { $0.contains("inch") }.suffix(3))")
                }
                low?.tell("while it was smallest, \(String(format: "%.4f", least))")
                var way: [String] = []
                let begun = CACurrentMediaTime()
                for _ in 0..<20 {
                    watch(0)
                    way.append("\(Int((CACurrentMediaTime() - begun) * 1000)):\(zoom())")
                    await wait(0.06)
                }
                say("back: \(way.joined(separator: " ")), longest pause \(Int(slow * 1000)) ms")
                await wait(0.6)
                Census(window.layer).tell("at rest, zoom \(zoom())")
                check(canvas.zoomScale >= canvas.minimumZoomScale - 0.0001, "\(name): it stays at \(zoom())")
                // The canvas zooms by itself below what it may be.
                canvas.minimumZoomScale = 0.01
                for scale in [0.07, 0.05, 0.03, 0.012] {
                    let begun = CACurrentMediaTime()
                    canvas.setZoomScale(scale, animated: false)
                    CATransaction.flush()
                    await wait(0.7)
                    Census(window.layer).tell("put to \(zoom()), \(Int((CACurrentMediaTime() - begun - 0.7) * 1000)) ms late")
                }
                canvas.minimumZoomScale = 0.1
                canvas.setZoomScale(1, animated: false)
                await wait(0.3)
            }
        }
        say("pinched: \(wrong) things wrong")
    }
}
