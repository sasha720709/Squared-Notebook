import CoreGraphics
import Foundation

enum Papers {
    private static let turns = NSLock()
    /// The size of a page the way it is turned.
    private static func shown(_ page: CGPDFPage) -> CGSize {
        let box = page.getBoxRect(.cropBox).size
        return page.rotationAngle % 180 == 0 ? box : CGSize(width: box.height, height: box.width)
    }

    /// Draws a page so that it fills `size`, with the origin at the top left.
    static func draw(_ page: CGPDFPage, filling size: CGSize, in context: CGContext) {
        let shown = shown(page)
        guard shown.width > 0, shown.height > 0 else { return }
        context.saveGState()
        context.concatenate(turn(page, filling: size))
        context.clip(to: page.getBoxRect(.cropBox))
        turns.withLock { context.drawPDFPage(page) }
        context.restoreGState()
    }

    /// From the paper in the file to a page of this size, with the origin at the top left.
    static func turn(_ page: CGPDFPage, filling size: CGSize) -> CGAffineTransform {
        let box = page.getBoxRect(.cropBox), shown = shown(page), angle = ((Int(page.rotationAngle) % 360) + 360) % 360
        let whole = CGAffineTransform(translationX: 0, y: size.height).scaledBy(x: size.width / shown.width, y: -size.height / shown.height)
        let turned = switch angle {
        case 90: whole.translatedBy(x: 0, y: shown.height).rotated(by: -.pi / 2)
        case 180: whole.translatedBy(x: shown.width, y: shown.height).rotated(by: .pi)
        case 270: whole.translatedBy(x: shown.width, y: 0).rotated(by: .pi / 2)
        default: whole
        }
        return turned.translatedBy(x: -box.minX, y: -box.minY)
    }
}
