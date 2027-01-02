import PDFKit
import PencilKit
import XCTest
@testable import SquaredNotebook

/// Ink, paper, PDFs, pictures, and the file a notebook is brought back from.
@MainActor
final class PageTests: NightCase {
    func testInkComesBackTheSame() throws {
        empty()
        let store = Store(), book = store.add("Ink", in: nil), page = book.pages[0]
        let strokes = (0..<40).map { stroke(30, at: CGPoint(x: 60, y: 40 + Double($0) * 25), wide: 600, PKInk([.pen, .marker, .monoline, .fountainPen][$0 % 4], color: [.black, .systemBlue, .systemRed][$0 % 3])) }
        try Disk.queue.sync { try Disk.write(PKDrawing(strokes: strokes).dataRepresentation(), to: Disk.ink(book.id, page)) }
        let back = Disk.drawing(book.id, page)
        XCTAssertEqual(back.strokes.count, 40)
        XCTAssertEqual(back.bounds.width, PKDrawing(strokes: strokes).bounds.width, accuracy: 1)
    }

    func testUnreadableInkIsNeverWrittenOver() throws {
        empty()
        let store = Store(), book = store.add("Damaged", in: nil), page = book.pages[0], junk = Data("this is not ink".utf8)
        try Disk.queue.sync { try Disk.write(junk, to: Disk.ink(book.id, page)) }
        XCTAssertTrue(Disk.drawing(book.id, page).strokes.isEmpty)
        XCTAssertEqual(try Data(contentsOf: Disk.ink(book.id, page).appendingPathExtension("unreadable")), junk)
    }

    func testEveryPaperBecomesAPage() throws {
        empty()
        let store = Store(), book = store.add("Papers", in: nil), pages = Sheet.allCases.map { _ in UUID() }
        store.update(book.id) {
            $0.pages = pages + pages.map { _ in UUID() }
            $0.sheets = Dictionary(uniqueKeysWithValues: $0.pages.enumerated().map { ($1.uuidString, Sheet.allCases[$0 % Sheet.allCases.count]) })
            $0.grays = Set($0.pages.suffix(pages.count).map(\.uuidString))
        }
        let made = try XCTUnwrap(PDFDocument(data: Export.pdf(try XCTUnwrap(store[book.id]))))
        XCTAssertEqual(made.pageCount, Sheet.allCases.count * 2)
    }

    func testAWhiteboardWithThings() throws {
        empty()
        let store = Store(), book = store.add("Board", in: nil, board: true), page = book.pages[0]
        var things = Thing.Kind.allCases.enumerated().map { Thing($1, from: CGPoint(x: 50_000 + Double($0) * 200, y: 50_000), to: CGPoint(x: 50_150 + Double($0) * 200, y: 50_120), color: "#000000") }
        for at in things.indices { things[at].words = "שלום Hello 👋 " + String(repeating: "word ", count: at * 12); things[at].grow() }
        // The far corners, nothing at all, and something of no size.
        things.append(Thing(.line, from: .zero, to: .zero, color: "nonsense"))
        things.append(Thing(.box, from: CGPoint(x: 99_990, y: 99_990), to: CGPoint(x: 100_000, y: 100_000), color: ""))
        store.update(book.id) { $0.things = [page.uuidString: things] }
        let now = try XCTUnwrap(store[book.id])
        XCTAssertNotNil(PDFDocument(data: Export.pdf(now)))
        let picture = Export.picture(now, page, scale: 2)
        XCTAssertLessThanOrEqual(max(picture.size.width * picture.scale, picture.size.height * picture.scale), 4100, "a picture of a whole whiteboard must not need all memory")
        settle()
        XCTAssertEqual(Store()[book.id]?.things(page), things)
    }

    func testPackAndUnpack() async throws {
        empty()
        let store = Store(), file = try temporary("Sheet.pdf", pdf(3)), book = try await store.importPages(file, in: nil)
        try Disk.queue.sync { try Disk.write(PKDrawing(strokes: [stroke(), stroke(at: CGPoint(x: 100, y: 400))]).dataRepresentation(), to: Disk.ink(book.id, book.pages[1])) }
        let data = try Export.pack(book)
        try FileManager.default.removeItem(at: Disk.ink(book.id, book.pages[1]))
        let back = try Export.unpack(data)
        XCTAssertEqual(back.pages, book.pages)
        XCTAssertEqual(Disk.drawing(book.id, book.pages[1]).strokes.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: Papers.file(book.id, try XCTUnwrap(book.papers.first)).path))
    }

    /// What comes from iCloud is laid ready first. Until it is put in place, the old pages stay as they are.
    func testLaidReadyIsNotInPlaceYet() throws {
        empty()
        let store = Store(), book = store.add("Two iPads", in: nil), page = book.pages[0]
        func write(_ count: Int) throws { try Disk.queue.sync { try Disk.write(PKDrawing(strokes: (0..<count).map { stroke(at: CGPoint(x: 100, y: 100 + 50 * $0)) }).dataRepresentation(), to: Disk.ink(book.id, page)) } }
        func strokes() -> Int { Disk.queue.sync { Disk.drawing(book.id, page).strokes.count } }
        try write(3)
        let data = try Export.pack(book)
        try write(1)
        let ready = try Export.lay(data)
        XCTAssertEqual(strokes(), 1, "it was put in place too early")
        try Export.put(ready.files, book.id)
        XCTAssertEqual(strokes(), 3)
        XCTAssertFalse(FileManager.default.fileExists(atPath: ready.files.path))
        XCTAssertEqual(Store()[book.id]?.pages, book.pages)
    }

    func testDamagedPacksAreTurnedDown() throws {
        empty()
        let store = Store(), book = store.add("Pack", in: nil), good = try Export.pack(book)
        XCTAssertThrowsError(try Export.unpack(Data()))
        XCTAssertThrowsError(try Export.unpack(Data("hello".utf8)))
        XCTAssertThrowsError(try Export.unpack(good.prefix(good.count / 2)))
        var dice = Dice(Night.seed)
        for round in 0..<400 {
            var bad = good
            for _ in 0..<Int.random(in: 1...6, using: &dice) { bad[Int.random(in: 0..<bad.count, using: &dice)] = UInt8.random(in: 0...255, using: &dice) }
            Night.trying("pack \(round), seed \(Night.seed)", bad)
            _ = try? Export.unpack(bad)
        }
    }

    func testPicturesAndPDFsOfAllKinds() async throws {
        empty()
        let store = Store()
        for (name, data, pages) in [("one.pdf", pdf(1), 1), ("wide.pdf", pdf(2, size: CGSize(width: 2000, height: 300)), 2), ("tall.pdf", pdf(1, size: CGSize(width: 100, height: 5000)), 1), ("tiny.pdf", pdf(1, size: CGSize(width: 3, height: 3)), 1)] {
            let book = try await store.importPages(try temporary(name, data), in: nil)
            XCTAssertEqual(book.pages.count, pages, name)
            XCTAssertNotNil(PDFDocument(data: Export.pdf(book)), name)
        }
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 200)) }
        for (name, data) in [("a.png", picture.pngData()), ("a.jpg", picture.jpegData(compressionQuality: 0.8)), ("a.heic", picture.heicData())] {
            guard let data else { continue }
            let book = try await store.importPages(try temporary(name, data), in: nil)
            XCTAssertEqual(book.pages.count, 1, name)
        }
    }

    func testTurnedPDFPages() async throws {
        empty()
        let source = try XCTUnwrap(PDFDocument(data: pdf(4))), store = Store()
        for at in 0..<4 { source.page(at: at)?.rotation = at * 90 }
        let book = try await store.importPages(try temporary("turned.pdf", try XCTUnwrap(source.dataRepresentation())), in: nil)
        let tall = book.pages.compactMap { book.print($0)?.tall }
        XCTAssertGreaterThan(tall[0], 1); XCTAssertLessThan(tall[1], 1); XCTAssertGreaterThan(tall[2], 1); XCTAssertLessThan(tall[3], 1)
    }

    /// A page is turned while something is still being laid on it. In the hand there it would hold all pages, and no tap could put it down.
    func testALeftPageTakesNothingInTheHand() async throws {
        empty()
        let store = Store(), book = store.add("Left", in: nil), desk = Desk()
        store.update(book.id) { $0.pages += [UUID(), UUID()] }
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        desk.open(book.id, in: store, reading: false)
        desk.strip.frame = CGRect(x: 0, y: 0, width: 700, height: 900)
        window.addSubview(desk.strip)
        defer { desk.strip.removeFromSuperview() }
        try await Task.sleep(for: .seconds(0.6))
        func lay() -> Picture { Picture(file: "none.pdf", box: CGRect(x: 100, y: 100, width: 120, height: 90)) }
        let old = try XCTUnwrap(desk.strip.page)
        old.add(lay())
        XCTAssertTrue(old.grips, "what was laid down isn't in the hand")
        desk.go(to: 1)
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(old.grips, "a page was turned with something in the hand")
        let now = try XCTUnwrap(desk.strip.page)
        XCTAssertFalse(now === old, "the page wasn't turned")
        old.add(lay())
        XCTAssertFalse(old.grips, "a page that was left has something in the hand, and no page turns any more")
        XCTAssertEqual(old.pictures.count, 2, "what was laid on it is gone")
        now.add(lay())
        XCTAssertTrue(now.grips)
    }

    func testFilesThatAreNoPDF() async throws {
        empty()
        let store = Store(), good = pdf(2), locked = try XCTUnwrap(PDFDocument(data: good)), place = URL.temporaryDirectory.appending(path: "locked.pdf")
        XCTAssertTrue(locked.write(to: place, withOptions: [.userPasswordOption: "secret", .ownerPasswordOption: "secret"]))
        for (name, data) in [("empty.pdf", Data()), ("text.pdf", Data("hello".utf8)), ("half.pdf", good.prefix(200)), ("locked.pdf", try Data(contentsOf: place)), ("text.png", Data("hello".utf8)), ("empty.pptx", Data()), ("text.pptx", Data("hello".utf8)), ("old.pptx", Data([0xD0, 0xCF, 0x11, 0xE0] + [UInt8](repeating: 0, count: 600)))] {
            do {
                _ = try await store.importPages(try temporary(name, data), in: nil)
                XCTFail("\(name) was taken in")
            } catch { XCTAssertGreaterThan(error.localizedDescription.count, 10, "\(name) needs a message that helps") }
        }
        XCTAssertTrue(store.notebooks.isEmpty, "a file that couldn't be opened must leave nothing behind")
    }

    func testDamagedPDFs() async throws {
        empty()
        let good = try Night.file("Homework 3.pdf"), store = Store()
        var dice = Dice(Night.seed)
        for round in 0..<150 {
            var bad = good
            for _ in 0..<Int.random(in: 1...30, using: &dice) { bad[Int.random(in: 0..<bad.count, using: &dice)] = UInt8.random(in: 0...255, using: &dice) }
            Night.trying("PDF \(round), seed \(Night.seed)", bad)
            if let book = try? await store.importPages(try temporary("bad.pdf", bad), in: nil) {
                _ = Export.pdf(book)
                try? FileManager.default.removeItem(at: Disk.folder(book.id))
            }
        }
    }

    func testABookOfThreeHundredPages() async throws {
        empty()
        let store = Store(), file = try temporary("book.pdf", pdf(300)), start = Date.now
        let book = try await store.importPages(file, in: nil), taken = Date.now.timeIntervalSince(start)
        XCTAssertEqual(book.pages.count, 300)
        let again = Date.now, made = Export.pdf(book)
        Night.note("300 pages: taken in in \(taken) s, written as a PDF in \(Date.now.timeIntervalSince(again)) s, \(made.count / 1000) KB")
        XCTAssertLessThan(taken, 10)
        let twin = await store.twin(of: file); XCTAssertNotNil(twin, "the same file is known again")
    }

    func testAFullPageIsSavedFast() throws {
        empty()
        let store = Store(), book = store.add("Full", in: nil)
        let strokes = (0..<3000).map { stroke(20, at: CGPoint(x: Double($0 % 20) * 40, y: Double($0 / 20) * 7), wide: 35) }
        let start = Date.now
        try Disk.queue.sync { try Disk.write(PKDrawing(strokes: strokes).dataRepresentation(), to: Disk.ink(book.id, book.pages[0])) }
        let saved = Date.now.timeIntervalSince(start), read = Date.now
        XCTAssertEqual(Disk.drawing(book.id, book.pages[0]).strokes.count, 3000)
        Night.note("3000 strokes: saved in \(saved) s, read in \(Date.now.timeIntervalSince(read)) s")
        XCTAssertLessThan(saved, 2)
    }

    func testPhotos() throws {
        empty()
        let store = Store(), book = store.add("Photos", in: nil), page = book.size(book.pages[0])
        for size in [CGSize(width: 1, height: 1), CGSize(width: 6000, height: 40), CGSize(width: 40, height: 6000), CGSize(width: 4032, height: 3024)] {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { UIColor.blue.setFill(); $0.fill(CGRect(origin: .zero, size: size)) }
            let kept = try Picture.keep(image, in: book.id, at: CGPoint(x: 5000, y: -300), on: page)
            XCTAssertTrue(CGRect(origin: .zero, size: page).insetBy(dx: -1, dy: -1).contains(kept.box), "a photo of \(size) lies at \(kept.box)")
            XCTAssertNotNil(kept.page(book.id))
        }
        XCTAssertThrowsError(try Picture.keep(UIImage(), in: book.id, at: .zero, on: page))
    }

    func testLinesOfHandwriting() {
        let lines = (0..<6).map { row in (0..<8).map { stroke(12, at: CGPoint(x: 40 + Double($0) * 60, y: 80 + Double(row) * 70), wide: 40) } }
        XCTAssertEqual(Handwriting.lines(PKDrawing(strokes: lines.flatMap { $0 })).count, 6)
        XCTAssertTrue(Handwriting.lines(PKDrawing()).isEmpty)
        XCTAssertTrue(Handwriting.lines(PKDrawing(strokes: [stroke(1, wide: 0)])).count <= 1)
    }

    /// Scratching over something deletes it. A wavy line through it doesn't, and writing doesn't either.
    func testWhatCountsAsScratchingOut() {
        func drawn(_ long: Double, _ at: (Double) -> CGPoint) -> PKStroke {
            let path: [PKStrokePoint] = (0...Int(long)).map { (n: Int) -> PKStrokePoint in
                PKStrokePoint(location: at(Double(n)), timeOffset: Double(n) * 0.004, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: 1.5)
            }
            return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: path, creationDate: .now))
        }
        // How far to the side it goes with each line of `high`.
        func zigzag(_ high: Double, _ aside: Double, _ wide: Double) -> PKStroke {
            drawn(wide / aside * 10) { n in
                let line = n / 10, part = line.truncatingRemainder(dividingBy: 2)
                return CGPoint(x: 100 + line * aside, y: 100 + high * (part < 1 ? part : 2 - part))
            }
        }
        for (high, wave) in [(12.0, 60.0), (16, 40), (22, 62), (8, 30)] {
            let line = drawn(250) { CGPoint(x: 100 + $0, y: 100 + high / 2 * sin($0 / wave * 2 * .pi)) }
            XCTAssertNil(Stroke.scratch(line), "a wavy line, \(high) high, a wave of \(wave), deletes")
        }
        XCTAssertNil(Stroke.scratch(drawn(250) { CGPoint(x: 100 + $0, y: 100) }), "a straight line deletes")
        for (high, aside) in [(20.0, 4.0), (20, 8), (40, 6), (30, 10)] {
            XCTAssertNotNil(Stroke.scratch(zigzag(high, aside, 120)), "scratching, \(high) high, \(aside) aside, deletes nothing")
        }
        let across = drawn(400) { n in let part = (n / 50).truncatingRemainder(dividingBy: 2); return CGPoint(x: 100 + 90 * (part < 1 ? part : 2 - part), y: 100 + n / 40) }
        XCTAssertNotNil(Stroke.scratch(across), "going to and fro over a word deletes nothing")
    }

    /// A dark page is dark in the PDF, with light ink. The AI gets it as on white paper.
    func testDarkPaperAsAFile() throws {
        empty()
        let store = Store(), book = store.add("Dark", in: nil), page = book.pages[0]
        try Disk.queue.sync { try Disk.write(PKDrawing(strokes: [stroke(40, at: CGPoint(x: 100, y: 300), wide: 500, PKInk(.pen, color: .black))]).dataRepresentation(), to: Disk.ink(book.id, page)) }
        func shades(_ image: UIImage) -> (low: Double, high: Double, middle: Double) {
            let wide = 300, high = 400; var bytes = [UInt8](repeating: 255, count: wide * high)
            let paper = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
            paper.setFillColor(gray: 1, alpha: 1); paper.fill(CGRect(x: 0, y: 0, width: wide, height: high)); paper.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: wide, height: high))
            let all = bytes.sorted(); return (Double(all[0]), Double(all[all.count - 1]), Double(all[all.count / 2]))
        }
        func file() throws -> UIImage { try XCTUnwrap(PDFDocument(data: Export.pdf(try XCTUnwrap(store.notebooks.first { $0.id == book.id })))?.page(at: 0)).thumbnail(of: CGSize(width: 900, height: 1200), for: .mediaBox) }
        let white = shades(try file()); XCTAssertGreaterThan(white.middle, 230, "white paper"); XCTAssertLessThan(white.low, 120, "no ink on white paper")
        store.update(book.id) { $0.lay(.dark, on: page.uuidString) }
        let dark = shades(try file()); XCTAssertLessThan(dark.middle, 70, "the PDF isn't dark"); XCTAssertGreaterThan(dark.high, 140, "the ink on dark paper can't be seen in the PDF")
        let now = try XCTUnwrap(store.notebooks.first { $0.id == book.id }), given = shades(Export.picture(now, page, scale: 1)); XCTAssertGreaterThan(given.middle, 230, "the AI gets a dark picture"); XCTAssertLessThan(given.low, 120, "the AI gets no ink")
        store.update(book.id) { $0.lay(.blue, on: page.uuidString) }; XCTAssertGreaterThan(shades(try file()).middle, 230, "it doesn't get white again")
        let one = try Export.unpack(Export.pack(now)); XCTAssertTrue(one.pages.contains { one.dark($0) }, "a copy of the original isn't dark any more")
    }

    /// A table whose widths, heights and cells don't fit together, from a damaged file or because it got a row while somebody wrote in it.
    func testATableThatDoesNotFit() throws {
        let table = try XCTUnwrap(Cells([["a", "b"], ["c", "d"]], head: true)), made = try JSONEncoder().encode(table)
        XCTAssertEqual(try JSONDecoder().decode(Cells.self, from: made), table, "a table changes when it is kept")
        var longer = Thing(table, at: .zero, wide: 400, most: 700, letters: 18, color: "#000000"); for _ in 0..<70 { longer.addRow() }; longer.addColumn()
        let kept = try XCTUnwrap(longer.table); XCTAssertEqual(try JSONDecoder().decode(Cells.self, from: try JSONEncoder().encode(kept)), kept, "a long table changes when it is kept")
        func draw(_ thing: Thing) { _ = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { thing.grid(in: $0.cgContext, dark: false, open: nil) } }
        draw(longer.filled(table.cells)); draw(longer.filled([]))
        for (widths, heights, cells) in [([0.5], [1.0], [["a", "b"], ["c"]]), ([], [], [["a"]]), ([0.2, 0.2, 0.6], [0.3, 0.3, 0.4], [["a"]]), ([-1, 2], [0.5, 0.5], [["a", "b"], ["c", "d"]])] as [([Double], [Double], [[String]])] {
            let file = try JSONSerialization.data(withJSONObject: ["cells": cells, "head": true, "widths": widths, "heights": heights])
            let read = try JSONDecoder().decode(Cells.self, from: file); XCTAssertEqual(read.cells.count, read.rows); XCTAssertTrue(read.cells.allSatisfy { $0.count == read.columns }); XCTAssertEqual(read.words(0, 0), "a")
            draw(Thing(read, at: .zero, wide: 200, most: 700, letters: 18, color: "#000000"))
        }
    }

    /// The highlighter has another colour in the hand on dark paper. In the file it is always the one on white, however often it goes to and fro.
    func testHighlighterOnDarkPaper() throws {
        var dice = Dice(Night.seed); var colours: [String] = Ink.lights
        for _ in 0..<60 { colours.append(String(format: "%06X", Int.random(in: 0...0xFFFFFF, using: &dice))) }
        func far(_ one: String, _ two: String) -> Int {
            let a = Int(one, radix: 16) ?? 0, b = Int(two, radix: 16) ?? 0
            return [0, 8, 16].map { (shift: Int) -> Int in abs((a >> shift) & 255 - (b >> shift) & 255) }.max() ?? 0
        }
        var worst = 0, drift = 0
        for hex in colours {
            var ink = PKDrawing(strokes: [stroke(20, at: CGPoint(x: 100, y: 100), wide: 300, PKInk(.marker, color: Ink.color(hex)))]), first = ""
            for round in 0..<12 {
                ink = Ink.fit(ink, dark: true)
                XCTAssertLessThan(ink.strokes[0].ink.color.cgColor.alpha, 0.95, "\(hex) hides the writing on dark paper")
                ink = Ink.fit(ink, dark: false)
                XCTAssertGreaterThan(ink.strokes[0].ink.color.cgColor.alpha, 0.95, "\(hex) isn't whole on white")
                if round == 0 { first = Ink.hex(ink.strokes[0].ink.color) }
            }
            let last = Ink.hex(ink.strokes[0].ink.color)
            if Ink.lights.contains(hex) { XCTAssertLessThanOrEqual(far(hex, last), 3, "the highlighter \(hex) becomes \(last)") }
            worst = max(worst, far(hex, first)); drift = max(drift, far(first, last))
        }
        Night.note("highlighter on dark paper: at most \(worst) of 255 off after once, \(drift) more after twelve times")
        XCTAssertLessThanOrEqual(drift, 3, "the highlighter changes its colour each time")
        let pens = PKDrawing(strokes: [stroke(10, at: CGPoint(x: 50, y: 50), wide: 100, PKInk(.pen, color: .red))])
        XCTAssertEqual(Ink.fit(pens, dark: true), pens, "a pen is changed too")
    }

    /// Words go by their first letter, not by the language of the app.
    func testWhereWordsBegin() {
        for (words, right) in [("שלום", true), ("مرحبا", true), ("123 שלום", true), ("Hello שלום", false), ("שלום Hello", true), ("Привет", false), ("", false), ("42", false), ("🙂 שלום", true)] {
            var thing = Thing(.text, from: CGPoint(x: 300, y: 300), to: CGPoint(x: 340, y: 330), color: "000000")
            thing.words = words; thing.grow()
            XCTAssertEqual(thing.side == .right, right, "“\(words)”")
            XCTAssertGreaterThan(thing.box.height, 5)
            thing.fit(); XCTAssertGreaterThan(thing.letters, 3)
        }
    }

    /// A bar that was set up stays, also with a button in it that only a newer version knows.
    func testAnArrangedBarStays() throws {
        var few = TopBar.usual; few[.middle] = TopBar.Piece.row(.pen, .marker, .eraser, .lasso); few[.right] = TopBar.Piece.row(.photo, .template, .page, .share, .ai)
        XCTAssertTrue(TopBar(few.data).looks(like: few), "a bar that looks like an early one is replaced")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: few.data) as? [String: Any]), groups = try XCTUnwrap(json["groups"] as? [String: [[String: Any]]])
        groups["middle"]?.insert(["item": "from.the.future", "size": 1], at: 1); json["groups"] = groups
        XCTAssertTrue(TopBar(try JSONSerialization.data(withJSONObject: json)).looks(like: few), "one unknown button changes the others")
        for junk in ["", "{}", "[]", "{\"groups\":5}", "{\"groups\":{\"left\":[1,null,\"x\"]}}"] { _ = TopBar(Data(junk.utf8)).data }
    }

    func testTheSetupComesBack() throws {
        let before = Setup.here; defer { for key in Setup.here.keys where before[key] == nil { UserDefaults.standard.removeObject(forKey: key) }; for (key, value) in before { UserDefaults.standard.set(value, forKey: key) } }
        UserDefaults.standard.set(["112233", "445566"], forKey: "inks"); UserDefaults.standard.set("left", forKey: "dock"); UserDefaults.standard.set(TopBar.usual.data, forKey: TopBar.key); UserDefaults.standard.set(7.5, forKey: "pen.width"); UserDefaults.standard.set(false, forKey: "palm")
        let all = Setup.here, back = Setup.unpack(try Setup.pack(all)); XCTAssertEqual(Setup.print(all), Setup.print(back)); XCTAssertGreaterThanOrEqual(back.count, 5)
        for key in all.keys { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set("bottom", forKey: "dock"); Setup.take(back)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "dock"), "bottom", "what is set up here is replaced"); XCTAssertEqual(UserDefaults.standard.stringArray(forKey: "inks"), ["112233", "445566"])
        for junk in [Data(), Data("no list".utf8), Data([0, 1, 2])] { XCTAssertTrue(Setup.unpack(junk).isEmpty) }
        for key in all.keys.map({ $0.lowercased() }) { XCTAssertFalse(key.contains("key") || key.contains("claude") || key.contains("gemini"), "\(key) goes to iCloud") }
    }

    /// Every word of the first notebook is there in every language.
    func testTheFirstNotebookSpeaksEveryLanguage() throws {
        let file = try XCTUnwrap(Bundle.main.url(forResource: "Guide", withExtension: "json")), pages = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        let words = pages.flatMap { $0["things"] as? [[String: Any]] ?? [] }.compactMap { $0["words"] as? String }; XCTAssertEqual(pages.count, 5); XCTAssertGreaterThan(words.count, 10)
        for language in Bundle.main.localizations where language != "en" && language != "Base" {
            let bundle = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)))
            let missing = words.filter { bundle.localizedString(forKey: $0, value: "-", table: nil) == "-" }
            XCTAssertTrue(missing.isEmpty, "\(language): \(missing)")
        }
    }
}
