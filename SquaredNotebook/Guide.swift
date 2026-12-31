import PencilKit
import SwiftUI

/// The first notebook: five pages about the app, to write on and to throw away. It comes once, to someone who has just
/// begun. Everywhere it is one and the same notebook, so that a second iPad doesn't get another one, and once it was
/// deleted it stays deleted. Its pages are drawn by welcome-notebook/make.py, outside of this repository.
@MainActor
enum Guide {
    nonisolated static let id = UUID(uuidString: "0BE21717-0000-4000-8000-000000000001")!
    /// Nothing was ever written in an older one, so whatever has another date is newer and wins.
    nonisolated static let born = Date(timeIntervalSinceReferenceDate: 820_281_600)
    /// Since when it is waited for.
    private static let key = "guide"
    private static var store: Store?
    private static var icloud: ICloud?
    private static var work: Task<Void, Never>?

    /// The app made it here, and nobody has written in it: nothing gets lost with it. One that was taken out of the bin
    /// is wanted, and is no longer fresh.
    nonisolated static func fresh(_ book: Notebook) -> Bool { book.id == id && book.changed == born && book.saved != nil }

    /// When the app opens. It may have been closed before the notebook came.
    static func begin(_ store: Store, _ icloud: ICloud) {
        (self.store, self.icloud) = (store, icloud)
        if UserDefaults.standard.object(forKey: key) != nil { come() }
    }

    /// After the welcome. An iPhone gets it from the iPad.
    static func welcome() {
        guard !Phone.here else { return }
        UserDefaults.standard.set(Date.now, forKey: key)
        come()
    }

    private static func come() {
        work?.cancel()
        work = Task {
            guard let store, let icloud, let since = UserDefaults.standard.object(forKey: key) as? Date else { return }
            // Whether this is really someone new, the clouds know, if they can be reached. If it only says so later, the
            // notebook goes again.
            for _ in 0..<40 where icloud.on && icloud.reachable != false && !icloud.compared || Vault.shared.on && !Vault.shared.compared {
                try? await Task.sleep(for: .seconds(0.5))
                guard !Task.isCancelled else { return }
            }
            UserDefaults.standard.removeObject(forKey: key)
            guard !Versions.shared.buried(id), icloud.coming == 0, Vault.shared.coming == 0, store.notebooks.allSatisfy({ $0.changed > since }), !store.bin.contains(where: { $0.id == id }) else { return }
            make(in: store)
        }
    }

    /// Who asks for the welcome once more also gets this back.
    static func again() {
        guard !Phone.here, let store, store[id] == nil else { return }
        if store.bin.contains(where: { $0.id == id }) {
            store.putBack(id)
        } else {
            make(in: store)
            // It was asked for, so an older word that it was deleted doesn't count.
            store.update(id, quietly: true) { $0.saved = nil }
        }
    }

    // MARK: The pages

    private struct Page: Decodable {
        struct Stroke: Decodable {
            var way: Double?
            var color: String
            /// Where it goes, and how wide it is there.
            var p: [[Double]]
        }
        struct Words: Decodable {
            var way: Double?
            var kind: Thing.Kind
            var box: [Double]
            var words: String
            var letters: Double
            var color: String
        }
        var sheet: Sheet
        var ink: [Stroke]
        var things: [Words]
    }

    private static func make(in store: Store) {
        guard let url = Bundle.main.url(forResource: "Guide", withExtension: "json"), let data = try? Data(contentsOf: url),
              let pages = try? JSONDecoder().decode([Page].self, from: data), !pages.isEmpty else { return }
        var book = Notebook(id: id, name: String(localized: "Welcome to Open Write"), changed: born)
        book.pages = pages.indices.map { UUID(uuidString: "0BE21717-0000-4000-8000-0000000001" + String(format: "%02d", $0))! }
        book.saved = born
        var sheets: [String: Sheet] = [:], things: [String: [Thing]] = [:], inks: [(UUID, Data)] = []
        for (page, one) in zip(book.pages, pages) {
            sheets[page.uuidString] = one.sheet
            things[page.uuidString] = one.things.map(thing)
            inks.append((page, PKDrawing(strokes: one.ink.map(stroke)).dataRepresentation()))
        }
        (book.sheets, book.things) = (sheets, things)
        do {
            // What is left of an earlier one would come before it.
            try Disk.queue.sync { for (page, ink) in inks { try Disk.write(ink, to: Disk.root.appending(path: id.uuidString).appending(path: page.uuidString + ".ink")) } }
        } catch { return }
        withAnimation(.glide) { store.adopt(book) }
        store.changed()
    }

    /// Where words are read from the right, the pages are mirrored. What must not be, such as a formula, has a way that
    /// it is moved by instead.
    private static func across(_ x: Double, _ way: Double?) -> Double { Tongue.backwards ? way.map { x + $0 } ?? Paper.size.width - x : x }

    private static func stroke(_ line: Page.Stroke) -> PKStroke {
        var nodes = line.p.enumerated().map { index, node in
            // PencilKit draws a pen half as wide as its points, and two more.
            let wide = (node[2] + 4) / 2
            return PKStrokePoint(location: CGPoint(x: across(node[0], line.way), y: node[1]), timeOffset: Double(index) / 100, size: CGSize(width: wide, height: wide), opacity: 1, force: 1, azimuth: 0, altitude: 1.2)
        }
        // Without this it would begin and end a little inside.
        if let first = nodes.first, let last = nodes.last { nodes = [first, first] + nodes + [last, last] }
        return PKStroke(ink: PKInk(.pen, color: Ink.color(line.color)), path: PKStrokePath(controlPoints: nodes, creationDate: born))
    }

    private static func thing(_ one: Page.Words) -> Thing {
        // Without a private AI for this iPad there is only one way.
        let alone = "For that I need an AI: your own key from an AI company. You set it up once, in Settings, under AI."
        let key = one.words.hasPrefix("For that I need an AI") && !LocalAI.fits ? alone : one.words
        let left = across(one.box[0], one.way), right = across(one.box[0] + one.box[2], one.way)
        var new = Thing(one.kind, from: CGPoint(x: left, y: one.box[1]), to: CGPoint(x: right, y: one.box[1] + one.box[3]), color: one.color)
        // The words are in the catalogue by hand, because they come out of a file.
        (new.words, new.letters) = (Bundle.main.localizedString(forKey: key, value: key, table: nil), one.letters)
        new.fit()
        return new
    }
}
