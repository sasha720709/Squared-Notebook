import PDFKit
import PencilKit
import UIKit

extension Try {
    /// "pauses held": a finger that is held on a printed page selects the word under it, and where there is none, a menu
    /// opens. How long does the app stand still for that, also on a page with thousands of words?
    func pausesWhileHeld() async {
        let pulse = Pulse(), sheet = CGRect(x: 0, y: 0, width: 595, height: 842), middle = CGPoint(x: 297, y: 421)
        defer { pulse.stop() }
        func write(_ text: String, _ at: CGPoint, _ size: Double) {
            (text as NSString).draw(at: at, withAttributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.black])
        }
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<5 {
                context.beginPage()
                switch page {
                case 0:
                    for line in 0..<45 where abs(line - 23) > 2 { write("These are the words of an ordinary page, and line \(line) is one of them.", CGPoint(x: 40, y: 30 + Double(line) * 17), 11) }
                case 1, 2:
                    // A plan: short words all over it, one by one.
                    for index in 0..<(page == 1 ? 3_000 : 12_000) {
                        let x = 10 + Double(index * 7919 % 5700) / 10, y = 10 + Double(index * 104_729 % 8200) / 10
                        if abs(y - middle.y) > 40 { write("K\(index)", CGPoint(x: x, y: y), 3) }
                    }
                case 3:
                    // A large table.
                    for row in 0..<200 {
                        let y = 10 + Double(row) * 4
                        if abs(y - middle.y) > 40 { write((0..<60).map { String(row * $0 + 100) }.joined(separator: "  "), CGPoint(x: 10, y: y), 3) }
                    }
                default: UIBezierPath(rect: CGRect(x: 100, y: 100, width: 100, height: 100)).stroke()
                }
                if page < 4 { write("Semester", CGPoint(x: middle.x - 80, y: middle.y - 22), 36) }
            }
        }
        let file = URL.temporaryDirectory.appending(path: "Words.pdf")
        try! pdf.write(to: file)
        let book = try! await store.importPages(file, in: nil)
        open(book.id)
        await wait(1)
        guard let window = view.window else { return say("WRONG no window") }
        /// Where a place of the paper is in the window.
        func place(_ x: Double, _ y: Double) -> CGPoint? {
            strip.page.map { page in
                let part = CGRect(x: x / sheet.width * page.size.width, y: y / sheet.height * page.size.height, width: 0, height: 0)
                return page.convert(page.place(of: part).origin, to: nil)
            }
        }
        for (index, name) in ["an ordinary page", "a plan with 3,000 words", "a plan with 12,000 words", "a table with 12,000 numbers"].enumerated() {
            desk.go(to: index)
            await wait(1.5)
            guard let at = place(middle.x, middle.y), let page = strip.page, page.id == book.pages[index], let print = book.print(page.id) else {
                check(false, "\(name) isn't there")
                continue
            }
            // As it was before, where the app waited for it.
            let from = CACurrentMediaTime(), all = Wording(Papers.file(book.id, print.file), print.page, filling: page.size)
            say("\(name): its words are read in \(Int((CACurrentMediaTime() - from) * 1000)) ms\(all == nil ? ", and there are none" : "")")
            for time in ["the first time", "again"] {
                await wait(0.3)
                _ = pulse.take()
                let begun = CACurrentMediaTime(), finger = Finger(at, window, 0)
                Finger.send([finger])
                var there: Double?
                while there == nil, CACurrentMediaTime() - begun < 12 {
                    await wait(0.02)
                    if page.keeps { there = CACurrentMediaTime() - begun }
                }
                check(there != nil, "\(name), held \(time): the word under the finger isn't selected")
                await wait(0.2)
                finger.be(.ended)
                Finger.send([finger])
                await wait(0.6)
                check(page.keeps, "\(name), held \(time): the word is let go with the finger")
                say("\(name), held \(time): selected after \(Int((there ?? 0) * 1000)) ms, " + pulse.take())
                page.deselect()
                check(!page.keeps, "\(name): the word stays selected")
            }
        }
        // Where nothing is printed, and beside the words.
        for (index, x, y, name) in [(4, 300.0, 500.0, "a page without words"), (0, 60.0, 421.0, "beside the words")] {
            desk.go(to: index)
            await wait(1.5)
            guard let at = place(x, y) else { continue }
            let finger = Finger(at, window, 0)
            Finger.send([finger])
            await wait(0.9)
            check(desk.squeezed != nil, "\(name): no menu opens")
            check(strip.page?.keeps == false, "\(name): something is selected")
            finger.be(.ended)
            Finger.send([finger])
            await wait(0.4)
            check(desk.squeezed != nil, "\(name): the menu goes with the finger")
            desk.closeMenu()
            await wait(0.4)
        }
        // All views are new, and the finger is gone before the words are there.
        open(book.id)
        await wait(1)
        desk.go(to: 2)
        await wait(1.5)
        if let at = place(middle.x, middle.y), let page = strip.page {
            let finger = Finger(at, window, 0)
            Finger.send([finger])
            await wait(0.54)
            finger.be(.ended)
            Finger.send([finger])
            let before = page.keeps
            await wait(2)
            say("gone at once: \(before ? "already selected" : page.keeps ? "selected a moment later" : "nothing is selected")")
        }
        say("pauses held: \(wrong) things wrong")
    }
}
