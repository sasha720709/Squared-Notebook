import AppKit
import PDFKit
let d = URL(filePath: CommandLine.arguments[1]), pdf = try! Data(contentsOf: d.appending(path: "pdf"))
var bad = 0
func check(_ what: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", what); if !ok { bad += 1 } }
func open(_ n: String) -> Zip? { try? Zip(d.appending(path: n + ".zip")) }
let out = d.appending(path: "out.pdf")
func same(_ z: Zip?, _ name: String) -> Bool {
    guard let z, let e = z.entries.first(where: { $0.name == name }) else { return false }
    return (try? z.take(e, to: out)) != nil && (try? Data(contentsOf: out)) == pdf
}
let good = open("good")
check("list", good?.entries.map { ($0.folders + [$0.name]).joined(separator: "|") } == ["Uni|Math|Algebra.pdf", "Uni|מתמטיקה|חשבון.pdf", "Top.pdf", "Uni|a.goodnotes"])
check("title", good?.entries.first?.title == "Algebra" && good?.entries.last?.ending == "goodnotes")
for n in ["Algebra.pdf", "חשבון.pdf", "Top.pdf"] { check("take \(n)", same(good, n)) }
check("evil", open("evil")?.entries.map { ($0.folders + [$0.name]).joined(separator: "|") } == ["up.pdf", "etc|abs.pdf", "a|b|c.pdf", "win.pdf"])
check("stored", same(open("stored"), "s.pdf"))
check("streamed", same(open("stream"), "w.pdf"))
check("zip64", same(open("big64"), "Top.pdf"))
check("cut", open("cut") == nil)
check("not a zip", open("not") == nil)
check("flipped bit", open("flipped") != nil && !same(open("flipped"), "s.pdf"))
check("lies about its size", open("lies") != nil && !same(open("lies"), "Top.pdf"))
check("ditto", same(open("ditto"), "Inner.pdf") && open("ditto")?.entries.first?.folders == ["Folder"])

// A page with ink above it, as another app may leave it.
func dark(_ data: Data) -> Int {
    let page = CGPDFDocument(CGDataProvider(data: data as CFData)!)!.page(at: 1)!
    var px = [UInt8](repeating: 255, count: 200 * 200)
    let c = CGContext(data: &px, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 200, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
    c.drawPDFPage(page)
    c.flush()
    return px.filter { $0 < 128 }.count
}
let raw = NSMutableData()
var box = CGRect(x: 0, y: 0, width: 200, height: 200)
let c = CGContext(consumer: CGDataConsumer(data: raw)!, mediaBox: &box, nil)!
c.beginPDFPage(nil); c.fill(CGRect(x: 0, y: 0, width: 10, height: 10)); c.endPDFPage(); c.closePDF()
let plain = raw as Data, doc = PDFDocument(data: plain)!
let ink = PDFAnnotation(bounds: box, forType: .ink, withProperties: nil), path = NSBezierPath()
path.move(to: CGPoint(x: 30, y: 100)); path.line(to: CGPoint(x: 170, y: 100))
ink.add(path); ink.color = .black
let border = PDFBorder(); border.lineWidth = 8; ink.border = border
doc.page(at: 0)!.addAnnotation(ink)
let above = doc.dataRepresentation()!
check("nothing above a plain page", Burn.flat(plain) == nil)
print("dark points: plain \(dark(plain)), with ink above \(dark(above)), burnt \(Burn.flat(above).map(dark) ?? -1)")
check("ink is found", Burn.needed(above))
check("ink is on the page", (Burn.flat(above).map(dark) ?? 0) > dark(plain) + 800)
check("only once", Burn.flat(above).map { !Burn.needed($0) } ?? false)
exit(bad == 0 ? 0 : 1)
