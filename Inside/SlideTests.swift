import CoreGraphics
import PDFKit
import XCTest
@testable import SquaredNotebook

/// A small zip without packing, to put together slides that nobody would make by hand.
struct Zip {
    var files: [(name: String, data: Data, says: Int?)] = []
    mutating func add(_ name: String, _ text: String) { files.append((name, Data(text.utf8), nil)) }
    var data: Data {
        var out = Data(), list = Data()
        func put(_ value: Int, _ bytes: Int, _ to: inout Data) { for at in 0..<bytes { to.append(UInt8(truncatingIfNeeded: value >> (8 * at))) } }
        for file in files {
            let start = out.count, name = Data(file.name.utf8), size = file.says ?? file.data.count
            put(0x0403_4b50, 4, &out); put(20, 2, &out); put(0, 2, &out); put(0, 2, &out); put(0, 4, &out); put(0, 4, &out)
            put(file.data.count, 4, &out); put(size, 4, &out); put(name.count, 2, &out); put(0, 2, &out)
            out += name + file.data
            put(0x0201_4b50, 4, &list); put(20, 2, &list); put(20, 2, &list); put(0, 2, &list); put(file.says == nil ? 0 : 8, 2, &list); put(0, 4, &list); put(0, 4, &list)
            put(file.data.count, 4, &list); put(size, 4, &list); put(name.count, 2, &list); put(0, 2, &list); put(0, 2, &list); put(0, 2, &list); put(0, 2, &list); put(0, 4, &list); put(start, 4, &list)
            list += name
        }
        let start = out.count
        out += list
        put(0x0605_4b50, 4, &out); put(0, 4, &out); put(files.count, 2, &out); put(files.count, 2, &out); put(list.count, 4, &out); put(start, 4, &out); put(0, 2, &out)
        return out
    }

    private static let rels = "xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"", kind = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"
    /// Slides with one slide, on which these shapes are.
    static func deck(_ shapes: String, links: String = "", size: String = "cx=\"9144000\" cy=\"6858000\"") -> Zip {
        var zip = Zip()
        zip.add("_rels/.rels", "<Relationships \(rels)><Relationship Id=\"r1\" Type=\"\(kind)officeDocument\" Target=\"ppt/presentation.xml\"/></Relationships>")
        zip.add("ppt/presentation.xml", "<p:presentation xmlns:p=\"p\" xmlns:r=\"r\"><p:sldIdLst><p:sldId id=\"256\" r:id=\"r1\"/></p:sldIdLst><p:sldSz \(size)/></p:presentation>")
        zip.add("ppt/_rels/presentation.xml.rels", "<Relationships \(rels)><Relationship Id=\"r1\" Type=\"\(kind)slide\" Target=\"slides/slide1.xml\"/></Relationships>")
        zip.add("ppt/slides/slide1.xml", "<p:sld xmlns:p=\"p\" xmlns:a=\"a\" xmlns:r=\"r\"><p:cSld><p:spTree>\(shapes)</p:spTree></p:cSld></p:sld>")
        zip.add("ppt/slides/_rels/slide1.xml.rels", "<Relationships \(rels)>\(links)</Relationships>")
        return zip
    }
    static func box(_ text: String, x: String = "100000", wide: String = "3000000") -> String {
        "<p:sp><p:spPr><a:xfrm><a:off x=\"\(x)\" y=\"100000\"/><a:ext cx=\"\(wide)\" cy=\"900000\"/></a:xfrm><a:prstGeom prst=\"rect\"/></p:spPr><p:txBody><a:bodyPr/><a:p><a:r><a:rPr sz=\"1800\"/><a:t>\(text)</a:t></a:r></a:p></p:txBody></p:sp>"
    }
    static func picture(_ target: String, outside: Bool = false) -> (shape: String, link: String) {
        ("<p:pic><p:blipFill><a:blip r:embed=\"r7\"/></p:blipFill><p:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"3000000\" cy=\"3000000\"/></a:xfrm></p:spPr></p:pic>",
         "<Relationship Id=\"r7\" Type=\"\(kind)image\" Target=\"\(target)\"\(outside ? " TargetMode=\"External\"" : "")/>")
    }
}

/// PowerPoint files, whole and damaged. They come from strangers, so nothing in them may close the app or reach out of it.
final class SlideTests: NightCase {
    func testALecture() throws {
        let made = try XCTUnwrap(PDFDocument(data: try Slides.pdf(Night.file("Lecture 5.pptx"))))
        XCTAssertEqual(made.pageCount, 6)
        XCTAssertFalse((made.string ?? "").isEmpty, "the words of the slides can be found")
    }

    func testASmallDeck() throws {
        let made = try XCTUnwrap(PDFDocument(data: try Slides.pdf(Zip.deck(Zip.box("Hello שלום")).data)))
        XCTAssertEqual(made.pageCount, 1)
        XCTAssertTrue(made.string?.contains("Hello") == true, made.string ?? "")
    }

    func testStrangeNumbers() {
        for number in ["-1", "0", "NaN", "inf", "1e308", "-9223372036854775808", "99999999999999999999", "", "abc", "50%", "1e11"] {
            for size in ["cx=\"\(number)\" cy=\"\(number)\"", "cx=\"9144000\" cy=\"6858000\""] {
                Night.trying("number \(number) \(size)")
                _ = try? Slides.pdf(Zip.deck(Zip.box("x", x: number, wide: number), size: size).data)
                _ = try? Slides.pdf(Zip.deck("<p:sp><p:spPr><a:xfrm rot=\"\(number)\"><a:off x=\"0\" y=\"0\"/><a:ext cx=\"900000\" cy=\"900000\"/></a:xfrm><a:prstGeom prst=\"roundRect\"><a:avLst><a:gd name=\"adj\" fmla=\"val \(number)\"/></a:avLst></a:prstGeom><a:ln w=\"\(number)\"/></p:spPr><p:txBody><a:bodyPr lIns=\"\(number)\"><a:normAutofit fontScale=\"\(number)\"/></a:bodyPr><a:p><a:pPr lvl=\"\(number)\" marL=\"\(number)\"/><a:r><a:rPr sz=\"\(number)\" baseline=\"\(number)\"/><a:t>x</a:t></a:r></a:p></p:txBody></p:sp>", size: size).data)
            }
        }
    }

    /// A few lines that would grow to gigabytes, files from outside, and shapes in shapes in shapes.
    func testTrapsInTheXML() throws {
        func timed(_ what: String, _ zip: Zip, _ most: Double = 20) {
            Night.trying(what)
            let start = Date.now
            let made = try? Slides.pdf(zip.data)
            XCTAssertLessThan(Date.now.timeIntervalSince(start), most, what)
            XCTAssertFalse(made.flatMap { PDFDocument(data: $0)?.string }?.contains("NIGHT-SECRET") ?? false, "\(what): a file from outside is shown")
        }
        var laughs = Zip.deck(""), names = "<!ENTITY a0 \"ha\">"
        for at in 1...12 { names += "<!ENTITY a\(at) \"" + String(repeating: "&a\(at - 1);", count: 10) + "\">" }
        laughs.files.removeAll { $0.name == "ppt/slides/slide1.xml" }
        laughs.add("ppt/slides/slide1.xml", "<!DOCTYPE x [\(names)]><p:sld xmlns:p=\"p\" xmlns:a=\"a\"><p:cSld><p:spTree>\(Zip.box("&a12;"))</p:spTree></p:cSld></p:sld>")
        timed("entities in entities", laughs)
        let secret = URL.documentsDirectory.appending(path: "secret.txt")
        try Data("NIGHT-SECRET".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }
        var reads = Zip.deck("")
        reads.files.removeAll { $0.name == "ppt/slides/slide1.xml" }
        reads.add("ppt/slides/slide1.xml", "<!DOCTYPE x [<!ENTITY s SYSTEM \"\(secret.absoluteString)\"><!ENTITY w SYSTEM \"http://127.0.0.1:8787/leak?from=xml\">]><p:sld xmlns:p=\"p\" xmlns:a=\"a\"><p:cSld><p:spTree>\(Zip.box("&s;&w;"))</p:spTree></p:cSld></p:sld>")
        timed("a file from outside", reads)
        timed("groups in groups", Zip.deck(String(repeating: "<p:grpSp><p:grpSpPr/>", count: 5000) + Zip.box("deep") + String(repeating: "</p:grpSp>", count: 5000)))
        timed("many shapes", Zip.deck(String(repeating: Zip.box("many"), count: 5000)), 60)
        for target in ["http://127.0.0.1:8787/leak?from=picture", "../../../../../../etc/passwd", secret.path] {
            for outside in [true, false] {
                let picture = Zip.picture(target, outside: outside)
                timed("a picture from \(target)", Zip.deck(picture.shape, links: picture.link))
            }
        }
        // It leads to itself.
        let own = Zip.picture("slide1.xml")
        timed("a slide in itself", Zip.deck(own.shape, links: own.link))
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/night/stub/leaked.txt"), "opening slides must not call anyone")
    }

    /// A small file that says it is huge.
    func testAZipThatSaysItIsHuge() {
        for says in [599_000_000, 2_000_000_000, 0xFFFF_FFFF] {
            var zip = Zip.deck(Zip.picture("../media/a.png").shape, links: Zip.picture("../media/a.png").link)
            zip.files.append(("ppt/media/a.png", Data(repeating: 7, count: 500), says))
            Night.trying("a zip that says it has \(says) bytes")
            var before = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
            _ = try? Slides.pdf(zip.data)
            withUnsafeMutablePointer(to: &before) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { _ = task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
            XCTAssertLessThan(before.ledger_phys_footprint_peak, 1_500_000_000, "most memory that was ever used")
        }
    }

    private func spoil(_ rounds: Int, _ salt: UInt64, _ change: (inout Data, inout Dice) -> Void) throws {
        let good = try Night.file("Lecture 5.pptx")
        var dice = Dice(Night.seed &* 31 &+ salt)
        for round in 0..<rounds {
            var bad = good
            change(&bad, &dice)
            Night.trying("slides \(name) \(round), seed \(Night.seed)", bad)
            autoreleasepool { _ = try? Slides.pdf(bad) }
        }
    }
    func testSlidesWithWrongBytes() throws { try spoil(250, 1) { bad, dice in for _ in 0..<Int.random(in: 1...40, using: &dice) { bad[Int.random(in: 0..<bad.count, using: &dice)] = .random(in: 0...255, using: &dice) } } }
    func testSlidesCutShort() throws { try spoil(120, 2) { bad, dice in bad = bad.prefix(Int.random(in: 0..<bad.count, using: &dice)) } }
    func testSlidesWithAWrongList() throws { try spoil(400, 3) { bad, dice in for _ in 0..<Int.random(in: 1...12, using: &dice) { bad[bad.count - 1 - Int.random(in: 0..<min(4500, bad.count), using: &dice)] = .random(in: 0...255, using: &dice) } } }

    /// The XML itself with parts moved, doubled and taken away.
    func testSlidesWithWrongXML() throws {
        let package = try Package(try Night.file("Lecture 5.pptx"))
        let names = ["_rels/.rels", "ppt/presentation.xml", "ppt/_rels/presentation.xml.rels", "ppt/theme/theme1.xml", "ppt/slideMasters/slideMaster1.xml", "ppt/slideMasters/_rels/slideMaster1.xml.rels"]
            + (1...6).flatMap { ["ppt/slides/slide\($0).xml", "ppt/slides/_rels/slide\($0).xml.rels"] } + (1...4).map { "ppt/charts/chart\($0).xml" } + (1...11).flatMap { ["ppt/slideLayouts/slideLayout\($0).xml", "ppt/slideLayouts/_rels/slideLayout\($0).xml.rels"] }
        let parts = names.compactMap { name in package.data(name).map { (name, String(decoding: $0, as: UTF8.self)) } }
        XCTAssertGreaterThan(parts.count, 20)
        var dice = Dice(Night.seed &* 7)
        let numbers = ["-1", "0", "99999999999", "1e300", "NaN", "", "x", "-2147483649"]
        for round in 0..<250 {
            var zip = Zip()
            for (name, text) in parts {
                var text = text
                if Int.random(in: 0..<3, using: &dice) == 0 {
                    for _ in 0..<Int.random(in: 1...5, using: &dice) {
                        let all = Array(text.matches(of: /="[-0-9]+"/))
                        guard let one = all.randomElement(using: &dice) else { break }
                        text.replaceSubrange(one.range, with: "=\"\(numbers.randomElement(using: &dice)!)\"")
                    }
                    let tags = Array(text.matches(of: /<[ap]:\w+\/>/))
                    if let one = tags.randomElement(using: &dice) { text.replaceSubrange(one.range, with: Bool.random(using: &dice) ? "" : String(text[one.range]) + String(text[one.range])) }
                }
                zip.add(name, text)
            }
            let data = zip.data
            Night.trying("XML \(round), seed \(Night.seed)", data)
            autoreleasepool { _ = try? Slides.pdf(data) }
        }
    }

    // MARK: The old picture formats of Windows

    private func paint(_ data: Data) {
        let context = CGContext(data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        autoreleasepool { Metafile.draw(data, in: CGRect(x: 0, y: 0, width: 200, height: 200), context) }
    }
    private func number(_ value: Int, _ bytes: Int) -> Data { Data((0..<bytes).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }

    /// Records of the right kind with the wrong length and with random numbers in them.
    private func old(_ kinds: [Int], _ salt: UInt64, _ rounds: Int = 1500) {
        var dice = Dice(Night.seed &* 13 &+ salt)
        for round in 0..<rounds {
            var data = number(0x9AC6_CDD7, 4) + Data(count: 18) + number(1, 2) + number(9, 2) + Data(count: 14)
            for _ in 0..<Int.random(in: 1...6, using: &dice) {
                let words = Int.random(in: 0...24, using: &dice), says = Int.random(in: 0..<4, using: &dice) == 0 ? Int.random(in: 0...60, using: &dice) : words + 3
                data += number(says, 4) + number(kinds.randomElement(using: &dice)!, 2) + Data((0..<words * 2).map { _ in Bool.random(using: &dice) ? 0 : .random(in: 0...255, using: &dice) })
            }
            Night.trying("WMF \(round), seed \(Night.seed)", data)
            paint(data)
        }
    }
    func testOldPicturesLines() { old([0x020B, 0x020C, 0x0213, 0x0214, 0x0324, 0x0325, 0x0538, 0x041B, 0x0418, 0x061C, 0x0817, 0x081A, 0x0830], 1) }
    func testOldPicturesWords() { old([0x02FB, 0x012D, 0x0521, 0x0A32, 0x012E, 0x0209], 2) }
    func testOldPicturesBitmaps() { old([0x0F43, 0x0B41, 0x0940, 0x061D], 3) }
    func testOldPicturesTools() { old([0x02FA, 0x02FC, 0x00F7, 0x06FF, 0x012D, 0x01F0, 0x001E, 0x0127], 4) }

    private func new(_ kinds: [Int], _ salt: UInt64, _ rounds: Int = 1500) {
        var dice = Dice(Night.seed &* 17 &+ salt)
        for round in 0..<rounds {
            var data = number(1, 4) + number(88, 4) + Data(count: 32) + number(0x464D_4520, 4) + Data(count: 44)
            for _ in 0..<Int.random(in: 1...6, using: &dice) {
                let words = Int.random(in: 0...40, using: &dice), says = Int.random(in: 0..<5, using: &dice) == 0 ? Int.random(in: 8...200, using: &dice) : words * 4 + 8
                data += number(kinds.randomElement(using: &dice)!, 4) + number(says, 4) + Data((0..<words * 4).map { _ in Bool.random(using: &dice) ? 0 : .random(in: 0...255, using: &dice) })
            }
            data += number(14, 4) + number(20, 4) + Data(count: 12)
            Night.trying("EMF \(round), seed \(Night.seed)", data)
            paint(data)
        }
    }
    func testNewPicturesLines() { new([2, 3, 4, 5, 6, 7, 8, 27, 54, 42, 43, 44, 45, 46, 47, 55, 85, 86, 87, 88, 89, 90, 91], 5) }
    func testNewPicturesWords() { new([82, 83, 84, 22, 24, 37], 6) }
    func testNewPicturesBitmaps() { new([76, 77, 78, 80, 81, 114], 7) }
    func testNewPicturesRest() { new(Array(1...122).filter { $0 != 14 }, 8, 4000) }
}
