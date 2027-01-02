import os
import PencilKit
import UIKit

/// Ink that is drawn without the graphics chip.
///
/// PencilKit needs the chip for its pictures, and what an app gives to it while it isn't on the screen is thrown away
/// without a word: the picture would be there, with nothing written on it. A notebook goes to our cloud just after the app
/// was left, so that is when Claude's pictures are made. Then the lines are drawn from here, only a little plainer.
enum Nib {
    private struct Place {
        var away = false
        /// How often the app was left.
        var times = 0
    }

    private static let place = OSAllocatedUnfairLock(initialState: Place())

    @MainActor static func listen() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in place.withLock { $0 = Place(away: true, times: $0.times + 1) } }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in place.withLock { $0.away = false } }
        // It can be on the screen while another app is the one in use.
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in
            let times = place.withLock { $0.times }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { place.withLock { if $0.times == times { $0.away = false } } }
        }
    }

    /// A picture that PencilKit draws. Nil if the app wasn't on the screen all the while: then nobody knows what is on it.
    static func sure(_ draw: () -> UIImage) -> UIImage? {
        let before = place.withLock { $0 }
        guard !before.away else { return nil }
        let image = draw()
        return place.withLock { $0.times } == before.times ? image : nil
    }

    // MARK: What an ink looks like

    /// So many times as thick as its points are large, and so much more. How much it covers. And how flat its nib is: a line
    /// that goes the way the pen leans is only so many times as thick as one that goes across.
    struct Look {
        var times = 1.0, more = 0.0, covers = 1.0, flat = 1.0
    }

    /// As on macOS 26, until this system was looked at.
    private static let usual: [PKInk.InkType: Look] = [
        .pen: Look(times: 2, more: -4), .monoline: Look(times: 2, more: -4), .fountainPen: Look(times: 2, more: -4, flat: 0.25), .marker: Look(times: 1.35, covers: 0.8, flat: 0.37),
        .pencil: Look(times: 1.7), .watercolor: Look(times: 1.6), .crayon: Look(times: 1.5, covers: 0.9),
    ]
    private static let known = OSAllocatedUnfairLock<[String: Look]?>(initialState: nil)
    private static let key = "nib.made"

    static func look(_ ink: PKInk.InkType) -> Look {
        let all = known.withLock { known in
            if let known { return known }
            let kept = UserDefaults.standard.dictionary(forKey: key)?["looks"] as? [String: [Double]] ?? [:]
            let all = kept.filter { $0.value.count == 4 }.mapValues { Look(times: $0[0], more: $0[1], covers: $0[2], flat: $0[3]) }
            known = all
            return all
        }
        return all[ink.rawValue] ?? usual[ink] ?? Look()
    }

    /// Looks at three lines of every ink that PencilKit draws, once for every version of the system.
    static func learn() async {
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        guard UserDefaults.standard.dictionary(forKey: key)?["system"] as? String != system else { return }
        let before = place.withLock { $0 }
        let all = await Studio.make {
            var all: [String: [Double]] = [:]
            // Thin and thick, as people write with it.
            var inks: [(PKInk.InkType, Double, Double)] = [(.pen, 3, 8), (.monoline, 3, 8), (.fountainPen, 3, 8), (.pencil, 3, 10), (.marker, 10, 30), (.watercolor, 6, 24), (.crayon, 6, 24)]
            if #available(iOS 26, *) { inks.append((.reed, 3, 8)) }
            for (ink, thin, thick) in inks {
                guard let one = line(ink, thin, across: true), let two = line(ink, thick, across: true), let along = line(ink, thick, across: false) else { continue }
                let times = (two.thick - one.thick) / (thick - thin), more = one.thick - times * thin, flat = along.thick / two.thick
                // Further away than this, it wasn't what was drawn.
                guard (0.1...4).contains(times), abs(more) < 12, (0.05...20).contains(flat) else { continue }
                all[ink.rawValue] = [times, more, (one.covers + two.covers) / 2, (0.85...1.18).contains(flat) ? 1 : flat]
            }
            return all
        }
        // If the app was left in the middle of it, some are missing. They are looked at next time.
        guard !all.isEmpty, !before.away, place.withLock({ $0.times }) == before.times else { return }
        UserDefaults.standard.set(["system": system, "looks": all], forKey: key)
        known.withLock { $0 = nil }
    }

    /// How thick a line of points of this size is, and how much it covers. It goes across the way the pen leans, or along it.
    private static func line(_ ink: PKInk.InkType, _ size: Double, across: Bool) -> (thick: Double, covers: Double)? {
        let points = (0...40).map { PKStrokePoint(location: CGPoint(x: 20 + 2 * Double($0), y: 40), timeOffset: Double($0) / 100, size: CGSize(width: size, height: size), opacity: 1, force: 1, azimuth: across ? .pi / 2 : 0, altitude: 1) }
        let line = PKDrawing(strokes: [PKStroke(ink: PKInk(ink, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))])
        let image = sure {
            var image = UIImage()
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent { image = line.image(from: CGRect(x: 40, y: 0, width: 40, height: 80), scale: 2) }
            return image
        }
        guard let picture = image?.cgImage else { return nil }
        let wide = picture.width, high = picture.height
        let context = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
        guard high > 0, let bytes = context?.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let rows = (0..<high).map { row in (0..<wide).reduce(0.0) { $0 + Double(bytes[(row * wide + $1) * 4 + 3]) } / 255 / Double(wide) }
        guard let covers = rows.max(), covers > 0.05 else { return nil }
        return (rows.reduce(0, +) / covers * 80 / Double(high), covers)
    }

    // MARK: Drawing

    /// A part of a page, as `PKDrawing.image(from:scale:)` gives it.
    static func draw(_ drawing: PKDrawing, _ box: CGRect, _ scale: CGFloat, dark: Bool) -> UIImage {
        guard box.width > 0, box.height > 0, !box.isInfinite, scale > 0 else { return UIImage() }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque, format.preferredRange) = (scale, false, .standard)
        return UIGraphicsImageRenderer(size: box.size, format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: -box.minX, y: -box.minY)
            for stroke in drawing.strokes where stroke.renderBounds.intersects(box) { draw(stroke, in: context, scale, dark) }
        }
    }

    private static func draw(_ stroke: PKStroke, in context: CGContext, _ scale: CGFloat, _ dark: Bool) {
        let look = look(stroke.ink.inkType), color = Ink.seen(stroke.ink.color, dark), path = stroke.path, move = stroke.transform
        // No finer than can be seen.
        let grown = abs(move.a * move.d - move.b * move.c).squareRoot(), step = min(max(1.3 / (scale * (grown.isFinite && grown > 0.01 ? grown : 1)), 0.5), 24)
        let parts = stroke.mask == nil ? [Array(path.interpolatedPoints(by: .distance(step)))] : stroke.maskedPathRanges.map { Array(path.interpolatedPoints(in: $0, by: .distance(step))) }
        context.saveGState()
        context.concatenate(move)
        // What is highlighted can be read through it.
        if stroke.ink.inkType == .marker, !dark { context.setBlendMode(.multiply) }
        for points in parts where !points.isEmpty {
            let covers = points.reduce(0) { $0 + min(max($1.opacity, 0), 1) } / CGFloat(points.count)
            context.setFillColor(color.withAlphaComponent(color.cgColor.alpha * covers * look.covers).cgColor)
            context.addPath(outline(points, look))
            context.fillPath()
        }
        context.restoreGState()
    }

    private static func outline(_ points: [PKStrokePoint], _ look: Look) -> CGPath {
        func half(_ point: PKStrokePoint) -> Double { max(look.times * (point.size.width + point.size.height) / 2 + look.more, 0.4) / 2 }
        guard look.flat != 1 else { return Line.outline(points.map { ($0.location, half($0)) }) }
        // A flat nib is a round one that was pressed together, and so is its line. Where the pen leans another way, the next
        // piece begins.
        let path = CGMutablePath()
        var from = 0
        repeat {
            let turn = points[from].azimuth, to = points[from...].firstIndex { abs(sin($0.azimuth - turn)) > 0.1 } ?? points.count - 1
            let lean = CGAffineTransform(rotationAngle: turn), press = lean.inverted().concatenating(CGAffineTransform(scaleX: 1, y: look.flat)).concatenating(lean), loose = press.inverted()
            path.addPath(Line.outline(points[from...to].map { ($0.location.applying(loose), half($0)) }), transform: press)
            from = to
        } while from < points.count - 1
        return path
    }
}
