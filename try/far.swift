import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// A whiteboard seen from far away: how long it takes until everything on it is there.
    func far() async {
        let board = store.add("Far", in: nil, board: true).id, page = store[board]!.pages[0]
        let middle = CGPoint(x: Board.size.width / 2, y: Board.size.height / 2)
        let places = [CGPoint(x: 0, y: 0), CGPoint(x: 2500, y: 300), CGPoint(x: -600, y: 2600), CGPoint(x: -2600, y: -1500)].map { CGPoint(x: middle.x + $0.x, y: middle.y + $0.y) }
        func line(_ from: CGPoint, _ to: CGPoint) -> PKStroke {
            let points = (0...20).map { step in
                let part = Double(step) / 20
                return PKStrokePoint(location: CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part), timeOffset: part * 0.4, size: CGSize(width: 24, height: 24), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
        }
        let ink = PKDrawing(strokes: places.flatMap { [line(CGPoint(x: $0.x - 150, y: $0.y), CGPoint(x: $0.x + 150, y: $0.y)), line(CGPoint(x: $0.x, y: $0.y - 150), CGPoint(x: $0.x, y: $0.y + 150))] })
        try! Disk.write(ink.dataRepresentation(), to: Disk.ink(board, page))
        open(board)
        func picture() -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
        }
        /// How many of the crosses that have to be in sight are seen.
        func seen() -> (Int, Int, UIImage) {
            let image = picture()
            guard let one = strip.page, let raw = image.cgImage else { return (0, 0, image) }
            let wide = raw.width, high = raw.height
            var bytes = [UInt8](repeating: 0, count: wide * high * 4)
            CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(raw, in: CGRect(x: 0, y: 0, width: wide, height: high))
            var sight = 0, there = 0
            for place in places {
                let box = one.convert(one.place(of: CGRect(x: place.x - 150, y: place.y - 150, width: 300, height: 300)), to: view)
                guard box.minX > 0, box.minY > 70, box.maxX < Double(wide), box.maxY < Double(high) else { continue }
                sight += 1
                var dark = 0
                for row in Int(box.minY)..<Int(box.maxY) { for column in Int(box.minX)..<Int(box.maxX) where bytes[(row * wide + column) * 4] < 150 { dark += 1 } }
                if dark > Int(box.width) { there += 1 }
            }
            return (there, sight, image)
        }
        func until(_ name: String) async {
            let begun = CACurrentMediaTime()
            var last = (0, 0, UIImage())
            while CACurrentMediaTime() - begun < 20 {
                last = seen()
                if last.1 > 0, last.0 == last.1 { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            let took = CACurrentMediaTime() - begun
            say("\(name): zoom \(short(Double(strip.page?.canvas.zoomScale ?? 0))), \(last.0) of \(last.1) crosses after \(Int(took * 1000)) ms")
            check(last.1 > 0 && last.0 == last.1, "\(name): \(last.0) of \(last.1) crosses are there")
            shots.append((name, last.2))
        }
        await until("opened")
        for (name, part) in [("half", 0.5), ("a quarter", 0.5), ("as far as it goes", 0.1), ("nearer", 3), ("near", 4), ("all at once", 0.02)] {
            strip.page?.zoom(by: part)
            await wait(0.45)
            await until(name)
        }
        // Left and opened again.
        open(board)
        await until("opened again")
        say("far: \(wrong) things wrong")
    }
}
