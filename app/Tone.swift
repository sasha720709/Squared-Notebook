import PencilKit
import UIKit

/// How light it is under the ink of a page, place by place.
///
/// On paper a highlighter lies under the words: what is dark stays dark. PencilKit lays it over them, because it knows
/// nothing of what is printed. So the ink is multiplied with print and pictures, but only where none of it would get
/// lost in something dark.
struct Tone {
    /// In how many parts the page is looked at, each way. A line of words is still lighter than what counts as dark.
    private static let parts = 48, least = UInt8(115)
    private let places: [UInt8]
    private let size: CGSize
    private let light: Bool

    /// From what lies on the white page. A whiteboard is too large to be looked at like this.
    init?(_ size: CGSize, _ things: [(image: UIImage, box: CGRect)]) {
        let parts = Self.parts, fine = 4, side = parts * fine
        guard !things.isEmpty, size.width > 0, size.height > 0, size.width < 10_000, let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let across = Double(side) / size.width, down = Double(side) / size.height
        for thing in things {
            guard let image = thing.image.cgImage else { continue }
            context.draw(image, in: CGRect(x: thing.box.minX * across, y: Double(side) - thing.box.maxY * down, width: thing.box.width * across, height: thing.box.height * down))
        }
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var sums = [Int](repeating: 0, count: parts * parts)
        for row in 0..<side { for column in 0..<side { sums[row / fine * parts + column / fine] += Int(bytes[row * side + column]) } }
        let places = sums.map { UInt8($0 / (fine * fine)) }
        self.places = places
        light = !places.contains { $0 < Self.least }
        self.size = size
    }

    /// Whether it is dark at a point of the page.
    func dark(_ point: CGPoint) -> Bool {
        guard !light, point.x.isFinite, point.y.isFinite else { return false }
        let last = Double(Self.parts - 1)
        let column = min(max((point.x / size.width * Double(Self.parts)).rounded(.down), 0), last), row = min(max((point.y / size.height * Double(Self.parts)).rounded(.down), 0), last)
        return places[Int(row) * Self.parts + Int(column)] < Self.least
    }

    /// Whether nothing is to be seen in this part of the page: it is as light everywhere.
    func empty(_ box: CGRect) -> Bool {
        guard !box.isNull, !box.isInfinite else { return false }
        func reach(_ from: CGFloat, _ to: CGFloat, of whole: CGFloat) -> ClosedRange<Int> {
            let first = min(max(Int((from / whole * CGFloat(Self.parts)).rounded(.down)), 0), Self.parts - 1)
            return first...min(max(Int((to / whole * CGFloat(Self.parts)).rounded(.down)), first), Self.parts - 1)
        }
        let columns = reach(box.minX, box.maxX, of: size.width)
        let seen = reach(box.minY, box.maxY, of: size.height).flatMap { row in columns.map { places[row * Self.parts + $0] } }
        return seen.max()! - seen.min()! < 3
    }

    /// Whether a line would get lost if it were multiplied with what lies under it.
    func sinks(_ stroke: PKStroke) -> Bool {
        let path = stroke.path, ink = stroke.ink
        guard !light else { return Self.sinks(0, of: path.count, ink.color, ink.inkType == .marker) }
        let looks = stride(from: 0, to: path.count, by: max(1, path.count / 24)).map { dark(path[$0].location.applying(stroke.transform)) }
        return Self.sinks(looks.filter { $0 }.count, of: looks.count, ink.color, ink.inkType == .marker)
    }

    /// The same for a line with so many points over something dark. A highlighter may cross that, but what a pen writes
    /// there has to be seen. White is there to cover something, and black can't get any darker.
    static func sinks(_ dark: Int, of all: Int, _ color: UIColor, _ marker: Bool) -> Bool {
        if marker { return dark * 2 > all }
        let bright = bright(color)
        return bright > 0.9 || bright > 0.15 && (dark > 1 || dark == all && all > 0)
    }

    static func bright(_ color: UIColor) -> Double {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return 0.3 * red + 0.59 * green + 0.11 * blue
    }
}
