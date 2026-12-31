import SwiftUI

/// Tape hides what lies under it, ink too, until it is tapped. For everything else it is a line whose letters have a
/// size below zero, which is how wide it is: versions that don't know tape show a line there, and keep it.
extension Thing {
    /// How wide the tape is, if it is some.
    var tape: Double? { kind == .line && letters < 0 ? -letters : nil }

    init(tape wide: Double, from start: CGPoint, to end: CGPoint, color: String) {
        self.init(.line, from: start, to: end, color: color)
        letters = -wide
        // Its box holds all of it, however it lies.
        let long = max(hypot(end.x - start.x, end.y - start.y), 1), across = CGSize(width: abs(end.y - start.y) / long * wide / 2, height: abs(end.x - start.x) / long * wide / 2)
        box = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y)).insetBy(dx: -across.width, dy: -across.height)
        (box.size.width, box.size.height) = (max(box.width, 1), max(box.height, 1))
        from = CGPoint(x: (start.x - box.minX) / box.width, y: (start.y - box.minY) / box.height)
        to = CGPoint(x: (end.x - box.minX) / box.width, y: (end.y - box.minY) / box.height)
    }

    /// A strip that lies straight becomes as wide as its box is pulled.
    mutating func widen() {
        guard tape != nil else { return }
        if abs(from.y - to.y) < 0.001 { letters = -box.height } else if abs(from.x - to.x) < 0.001 { letters = -box.width }
    }

    /// Lifted, only a hint of it is left.
    func stick(in context: CGContext, lifted: Bool) {
        guard let wide = tape else { return }
        let a = CGPoint(x: box.minX + from.x * box.width, y: box.minY + from.y * box.height), b = CGPoint(x: box.minX + to.x * box.width, y: box.minY + to.y * box.height)
        let long = max(hypot(b.x - a.x, b.y - a.y), 1), color = Ink.color(color)
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: a.x, y: a.y)
        context.rotate(by: atan2(b.y - a.y, b.x - a.x))
        // Torn off at both ends.
        let teeth = max(Int((wide / 6).rounded()), 2), step = wide / Double(teeth), deep = min(2.5, long / 4)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -wide / 2))
        path.addLine(to: CGPoint(x: long, y: -wide / 2))
        for tooth in 0..<teeth {
            path.addLine(to: CGPoint(x: long - deep, y: -wide / 2 + (Double(tooth) + 0.5) * step))
            path.addLine(to: CGPoint(x: long, y: -wide / 2 + Double(tooth + 1) * step))
        }
        path.addLine(to: CGPoint(x: 0, y: wide / 2))
        for tooth in 0..<teeth {
            path.addLine(to: CGPoint(x: deep, y: wide / 2 - (Double(tooth) + 0.5) * step))
            path.addLine(to: CGPoint(x: 0, y: wide / 2 - Double(tooth + 1) * step))
        }
        path.closeSubpath()
        context.addPath(path)
        context.setFillColor(color.withAlphaComponent(lifted ? 0.14 : 1).cgColor)
        context.fillPath()
        if lifted {
            context.addPath(path)
            context.setStrokeColor(color.withAlphaComponent(0.9).cgColor)
            context.setLineWidth(1.2)
            context.setLineDash(phase: 0, lengths: [5, 4])
            return context.strokePath()
        }
        context.addPath(path)
        context.clip()
        context.setStrokeColor(UIColor(white: 1, alpha: 0.2).cgColor)
        context.setLineWidth(5)
        var x = -wide
        while x < long + wide {
            context.move(to: CGPoint(x: x, y: wide / 2))
            context.addLine(to: CGPoint(x: x + wide, y: -wide / 2))
            x += 16
        }
        context.strokePath()
    }

    /// The tape of a page, over its ink.
    static func cover(_ things: [Thing], in context: CGContext, lifted: Bool = false) { for thing in things where thing.tape != nil { thing.stick(in: context, lifted: lifted) } }
}

enum Tape {
    static let colours = ["F7B7C3", "FFD98A", "BFE3B4", "AFD6F5", "D6C3F0", "F6B58A", "C8B59B", "B9BEC7", "E8606A", "3F4A5A"]

    /// Nearly level or upright, it lies straight.
    static func straight(_ start: CGPoint, _ end: CGPoint) -> CGPoint {
        let wide = abs(end.x - start.x), high = abs(end.y - start.y)
        return high < wide * 0.14 ? CGPoint(x: end.x, y: start.y) : wide < high * 0.14 ? CGPoint(x: start.x, y: end.y) : end
    }
}
