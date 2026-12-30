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
        XCTAssertNotNil(store.twin(of: file), "the same file is known again")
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
}
