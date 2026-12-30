import CryptoKit
import PDFKit
import PencilKit
import XCTest
@testable import SquaredNotebook

/// The same numbers for the same seed, so that whatever goes wrong can be done again.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum Night {
    static let folder = URL(filePath: "/tmp/night")
    /// Another one every night.
    static let seed = UInt64((try? String(contentsOf: folder.appending(path: "seed.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 1
    static func file(_ name: String) throws -> Data { try Data(contentsOf: folder.appending(path: "files").appending(path: name)) }
    /// What is being tried right now, for the case that the app closes over it.
    static func trying(_ what: String, _ data: Data? = nil) {
        try? Data(what.utf8).write(to: folder.appending(path: "trying.txt"))
        if let data { try? data.write(to: folder.appending(path: "trying.bin")) }
    }
    static func note(_ text: String) {
        let url = folder.appending(path: "notes.txt")
        if !FileManager.default.fileExists(atPath: url.path) { try? Data().write(to: url) }
        guard let file = try? FileHandle(forWritingTo: url) else { return }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data((text + "\n").utf8))
        try? file.close()
    }
}

class NightCase: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
        executionTimeAllowance = 600
        Night.trying(name)
    }

    /// Waits until everything has been written to the disk.
    func settle() { Disk.queue.sync {} }

    @MainActor func empty() {
        settle()
        for place in [Disk.root, Disk.bin, Disk.outbox, Disk.library] { try? FileManager.default.removeItem(at: place) }
        for key in ["sheet", "sheet.gray", "sheet.tint", "reading"] { UserDefaults.standard.removeObject(forKey: key) }
    }

    func stroke(_ points: Int = 20, at start: CGPoint = CGPoint(x: 100, y: 100), wide: Double = 200, _ ink: PKInk = PKInk(.pen, color: .black)) -> PKStroke {
        let step: Double = wide / Double(max(points - 1, 1))
        let path: [PKStrokePoint] = (0..<points).map { (n: Int) -> PKStrokePoint in
            let spot = CGPoint(x: start.x + step * Double(n), y: start.y + (n % 2 == 0 ? 6 : -6))
            return PKStrokePoint(location: spot, timeOffset: Double(n) * 0.01, size: CGSize(width: 4, height: 4), opacity: 1, force: 1, azimuth: 0, altitude: 1.5)
        }
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: path, creationDate: .now))
    }

    func temporary(_ name: String, _ data: Data) throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name)
        try Disk.write(data, to: url)
        return url
    }

    func pdf(_ pages: Int, size: CGSize = CGSize(width: 595, height: 842)) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { context in
            for page in 0..<pages {
                context.beginPage()
                ("Page \(page + 1)" as NSString).draw(at: CGPoint(x: 40, y: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 24)])
            }
        }
    }

    /// Every file that the app keeps, wherever it is.
    func everyFile() -> [URL] {
        let home = URL(filePath: NSHomeDirectory())
        return (FileManager.default.enumerator(at: home, includingPropertiesForKeys: [.isRegularFileKey])?.allObjects as? [URL] ?? []).filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
    }
}
