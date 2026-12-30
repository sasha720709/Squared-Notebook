import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// The five pages of the welcome notebook: as they are in a notebook, and as they are printed.
    func guide() async {
        let icloud = ICloud(store)
        say("language \(Tongue.now), backwards \(Tongue.backwards)")
        Guide.begin(store, icloud)
        let start = CACurrentMediaTime()
        Guide.again()
        say("made in \(short((CACurrentMediaTime() - start) * 1000)) ms")
        guard let book = store[Guide.id] else { return check(false, "no welcome notebook") }
        say("“\(book.name)”, \(book.pages.count) pages, first in the list: \(store.recent.first?.id == book.id)")
        check(!Guide.fresh(book), "one that was asked for counts as fresh")
        // The words fit into their boxes.
        for (index, page) in book.pages.enumerated() {
            let things = book.things(page), drawing = Disk.drawing(book.id, page)
            say("page \(index + 1): \(drawing.strokes.count) strokes, \(things.count) things, letters \(things.compactMap(\.letters).map { short($0) }.joined(separator: " "))")
            check(drawing.strokes.count > 0, "page \(index + 1) has no ink")
            let paper = CGRect(origin: .zero, size: book.size(page))
            check(paper.insetBy(dx: -2, dy: -2).contains(drawing.bounds), "page \(index + 1): ink outside of the paper, \(drawing.bounds)")
            for thing in things { check(paper.contains(thing.box), "page \(index + 1): “\(thing.words.prefix(30))” is outside of the paper, \(thing.box)") }
        }
        var live: [UIImage] = [], print: [UIImage] = []
        let size = CGSize(width: 600, height: 856)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.4
        for (index, page) in book.pages.enumerated() {
            open(book.id)
            desk.strip.frame = CGRect(origin: .zero, size: size)
            desk.bar = 0
            desk.strip.layoutIfNeeded()
            desk.go(to: index)
            await wait(1.8)
            say("page \(desk.at + 1) of \(desk.count), zoom \(desk.zoom)")
            check(desk.at == index, "page \(desk.at) and not \(index)")
            live.append(UIGraphicsImageRenderer(size: size, format: format).image { _ in desk.strip.drawHierarchy(in: desk.strip.bounds, afterScreenUpdates: false) })
            print.append(Export.picture(book, page, scale: 1, shown: true))
        }
        let sheet = UIGraphicsImageRendererFormat()
        sheet.scale = 1
        let wide = 840.0, high = 1200.0
        shots.append((Tongue.now, UIGraphicsImageRenderer(size: CGSize(width: Double(live.count) * wide, height: high * 2), format: sheet).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: Double(live.count) * wide, height: high * 2))
            for (index, one) in live.enumerated() { one.draw(in: CGRect(x: Double(index) * wide, y: 0, width: 840, height: 1198)) }
            for (index, one) in print.enumerated() { one.draw(in: CGRect(x: Double(index) * wide, y: high, width: 840, height: 1188)) }
        }))
        self.high = true
        say("guide: \(wrong) things wrong")
    }
}
