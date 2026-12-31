import CryptoKit
import PDFKit
import SwiftUI

/// The readable copy in our cloud, for Claude while the app is closed: what every page says, and a picture of it. The ink
/// itself never goes there, and nothing ever comes back from it. The cloud compares what there is with what it has, and
/// asks only for what has changed since. So nothing has to be remembered here, and a copy that is lost comes anew.
@MainActor @Observable
final class Mirror {
    static let shared = Mirror()

    /// Nil as long as the user wasn't asked: who had connected Claude before there was a copy agreed only to the last page.
    private(set) var on = UserDefaults.standard.object(forKey: "remote.copy") as? Bool
    /// So many notebooks and files are still on the way.
    private(set) var left = 0
    /// Everything was there when it was compared last.
    private(set) var whole = false
    private(set) var full = false
    /// The settings lie over the home screen: no question can come up there.
    var covered = false

    @ObservationIgnored private var store: Store!
    @ObservationIgnored private var cloud: Cloud!
    @ObservationIgnored private var reading: Reading!
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var again = false
    /// Until it is tried once more, when it didn't work.
    @ObservationIgnored private var pause = 60.0
    /// It was switched off, and the cloud hasn't heard of it yet.
    @ObservationIgnored private var leaving: Bool {
        get { UserDefaults.standard.bool(forKey: "remote.copy.leaving") }
        set { UserDefaults.standard.set(newValue, forKey: "remote.copy.leaving") }
    }

    /// Who was connected already has to be asked.
    var asks: Bool { on == nil && Remote.shared.on && Remote.shared.linked && !Phone.here }
    private var able: Bool { on == true && Remote.shared.on && Remote.shared.linked && !Phone.here }

    func begin(_ store: Store, _ cloud: Cloud, _ reading: Reading) {
        (self.store, self.cloud, self.reading) = (store, cloud, reading)
        let before = store.changed
        store.changed = { [weak self] in
            before()
            self?.later()
        }
    }

    func turn(_ on: Bool) {
        self.on = on
        UserDefaults.standard.set(on, forKey: "remote.copy")
        leaving = !on
        pause = 60
        if on { return later(0) }
        stop()
        Task { await forget() }
    }

    /// Claude isn't connected any more: everything there is gone already.
    func stop() {
        soon?.cancel()
        run?.cancel()
        (soon, run, left, whole, full, again) = (nil, nil, 0, false, false, false)
    }

    private func forget() async {
        guard leaving, (try? await Remote.shared.ask("/app/copy", "DELETE")) != nil, on != true else { return }
        leaving = false
    }

    /// After a change, once it is quiet. While a notebook is open, Claude sees it as it is anyway.
    func later(_ seconds: Double? = nil) {
        if leaving { Task { await forget() } }
        guard able else { return }
        soon?.cancel()
        soon = Task {
            try? await Task.sleep(for: .seconds(seconds ?? (Desk.opened.isEmpty ? 4 : 90)))
            guard !Task.isCancelled else { return }
            soon = nil
            sync()
        }
    }

    @discardableResult func sync() -> Task<Void, Never>? {
        guard able else { return nil }
        if let run {
            again = true
            return run
        }
        let task = Task {
            repeat {
                again = false
                var fine = false
                do { fine = try await exchange() } catch let trouble as Remote.Refused where [409, 507].contains(trouble.status) {
                    // Nothing is connected, or nothing more fits in.
                    again = false
                    break
                } catch {}
                guard !Task.isCancelled else { return }
                if fine { pause = 60 } else {
                    // No connection, or none for so much.
                    again = false
                    if soon == nil { later(pause) }
                    pause = min(pause * 2, 1800)
                }
            } while again && !Task.isCancelled
            if !Task.isCancelled { run = nil }
        }
        run = task
        return task
    }

    // MARK: What there is

    /// Whether everything is there now.
    private func exchange() async throws -> Bool {
        await reading.loaded()
        let wants = try await Remote.shared.ask("/app/library", "PUT", library())["wants"] as? [String] ?? []
        try Task.checkCancellation()
        (left, whole, full) = (wants.count, wants.isEmpty, false)
        for id in wants {
            do {
                if let book = UUID(uuidString: id).flatMap({ store[$0] }) { try await send(book) } else if let document = store.document(id) { try await send(document) }
                try Task.checkCancellation()
                left -= 1
            } catch let trouble as Remote.Refused where trouble.status == 507 {
                full = true
                throw trouble
            } catch let trouble as Remote.Refused where trouble.status == 409 {
                // It has changed or gone in the meantime.
                left -= 1
            } catch let trouble as Remote.Refused where trouble.status < 500 {
                // This one can't be taken. The others can.
            } catch let trouble as URLError where trouble.networkUnavailableReason != nil {
                // So many pictures wait for Wi-Fi. What the others say can go all the same.
            }
        }
        whole = left == 0
        return whole
    }

    private static func time(_ date: Date) -> Int { Int(date.timeIntervalSince1970 * 1000) }
    /// It changes when something is written, and when it was read. The number in front is for a new way of telling it.
    private static func stamp(_ book: Notebook) -> String { "1 \(time(book.changed)) \(book.read.map { time($0) } ?? 0)" }

    private func library() -> [String: Any] {
        var all: [String: Any] = [
            "folders": store.folders.map { folder in
                var one: [String: Any] = ["id": folder.id.uuidString, "name": folder.name]
                one["parent"] = folder.parent?.uuidString
                if folder.pinned == true { one["pinned"] = true }
                return one
            },
            "books": store.recent.map { book in
                var one: [String: Any] = ["id": book.id.uuidString, "name": book.name, "pages": book.pages.count, "used": Self.time(book.seen ?? book.changed), "stamp": Self.stamp(book)]
                one["folder"] = book.folder?.uuidString
                if book.isBoard { one["kind"] = "whiteboard" } else if book.isCanvas { one["kind"] = "canvas" }
                if book.pinned == true { one["pinned"] = true }
                var said = ""
                for (index, page) in book.pages.enumerated() where said.count < 400 {
                    guard let about = reading.texts[book.id]?[page.uuidString]?.about.split(separator: "|").first?.trimmingCharacters(in: .whitespaces), !about.isEmpty else { continue }
                    said += (said.isEmpty ? "" : "; ") + "\(index + 1) " + about
                }
                if !said.isEmpty { one["about"] = String(said.prefix(400)) }
                return one
            },
            // What is still only on Google Drive can't be read here either.
            "files": store.documents.filter { !$0.brief && $0.waiting }.map { document in
                var one: [String: Any] = ["id": document.id, "name": document.name, "stamp": Self.fixed]
                one["folder"] = document.folder?.uuidString
                return one
            },
        ]
        let desk = Desk.opened.last
        if let book = desk.flatMap({ $0.notebook }).flatMap({ store[$0] }) ?? store.recent.first(where: { $0.seen != nil }) {
            all["open"] = ["book": book.id.uuidString, "page": min(max(desk?.at ?? book.open, 0), book.pages.count - 1) + 1] as [String: Any]
        }
        return all
    }

    // MARK: What a notebook says, and how it looks

    /// So many pictures at once wait for a connection that costs nothing.
    private static let many = 20
    /// So much text goes along with one page: all of a book together has to fit into one message.
    nonisolated private static func room(_ pages: Int) -> Int { min(12_000, 1_500_000 / max(pages, 1)) }

    private func send(_ book: Notebook) async throws {
        let texts = reading.texts[book.id] ?? [:], papers = Opened()
        var pages: [[String: Any]] = []
        for page in book.pages {
            pages.append(await Studio.make { Self.leaf(book, page, texts[page.uuidString], papers) })
            try Task.checkCancellation()
        }
        let looks = Dictionary(zip(book.pages.map(\.uuidString), pages.map { $0["stamp"] as? String ?? "" })) { first, _ in first }
        let wants = try await tell(book.id.uuidString, Self.stamp(book), pages)
        for id in wants {
            try Task.checkCancellation()
            guard let page = UUID(uuidString: id), let look = looks[id] else { continue }
            let (picture, sight) = await Studio.make { () -> (Data, Sight) in
                let area = book.area(page), small = Remote.fit(Export.picture(book, page, scale: Sight.scale(area)))
                return (small.data, Sight(page: page, area: area, size: small.size))
            }
            try await show(book.id.uuidString, id, look, picture, sight, large: wants.count > Self.many)
        }
    }

    /// Returns the pages whose pictures are needed.
    @discardableResult private func tell(_ id: String, _ stamp: String, _ pages: [[String: Any]]) async throws -> [String] {
        try await Remote.shared.ask("/app/book/" + id, "PUT", ["stamp": stamp, "pages": pages])["wants"] as? [String] ?? []
    }

    private func show(_ id: String, _ page: String, _ look: String, _ picture: Data, _ sight: Sight?, large: Bool) async throws {
        var way = URLComponents()
        way.path = "/app/leaf/\(id)/\(page)"
        let place = sight.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "null"
        way.queryItems = [URLQueryItem(name: "stamp", value: look), URLQueryItem(name: "sight", value: place)]
        // The page may have changed while its picture was drawn: then it comes with the next round.
        do { try await Remote.shared.send(way.string ?? way.path, picture, large: large) } catch let trouble as Remote.Refused where trouble.status == 409 {}
    }

    /// The PDFs behind the pages of one notebook. They are used by one queue only.
    private final class Opened: @unchecked Sendable {
        private var all: [String: PDFDocument] = [:]
        func text(_ notebook: UUID, _ print: Print) -> String {
            if all[print.file] == nil { all[print.file] = PDFDocument(url: Papers.file(notebook, print.file)) }
            return all[print.file]?.page(at: print.page)?.string ?? ""
        }
    }

    /// What a page says, with a mark that changes whenever it looks different.
    nonisolated private static func leaf(_ book: Notebook, _ page: UUID, _ known: PageText?, _ papers: Opened) -> [String: Any] {
        struct Look: Encodable {
            var print: Print?
            var pictures: [Picture]
            var things: [Thing]
            var sheet: Sheet
            var wide: Bool
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var hash = SHA256()
        if let ink = Disk.queue.sync(execute: { try? Data(contentsOf: Disk.ink(book.id, page)) }) { hash.update(data: ink) }
        hash.update(data: (try? encoder.encode(Look(print: book.print(page), pictures: book.pictures(page), things: book.things(page), sheet: book.sheet(page), wide: book.wide(page)))) ?? Data())
        var one: [String: Any] = ["id": page.uuidString, "stamp": hash.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()]
        one["about"] = known?.about
        one["found"] = known?.found.map { String($0.prefix(room(book.pages.count))) }
        // One that wasn't read yet.
        let text = known?.text ?? book.print(page).map { papers.text(book.id, $0) } ?? ""
        one["text"] = String(text.prefix(room(book.pages.count)))
        return one
    }

    // MARK: Other files

    private func send(_ document: Document) async throws {
        let id = document.id, typed = Typed.of(id)
        // One that can't be read is there all the same, without pages, and isn't asked for again.
        guard let file = try? cloud.file(document) else {
            try await tell(id, Self.fixed, [])
            return
        }
        if document.isText {
            let text = await Studio.make { (try? Data(contentsOf: file, options: .mappedIfSafe)).map { String(decoding: $0.prefix(400_000), as: UTF8.self) } ?? "" }
            try await tell(id, Self.fixed, [["id": "1", "text": String(text.prefix(60_000))]])
            return
        }
        guard Papers.fits(file), (document.size ?? 0) < 300_000_000, let data = try? await Papers.read(file).pdf, let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
            try await tell(id, Self.fixed, [])
            return
        }
        var pages: [[String: Any]] = []
        let count = min(pdf.pageCount, 2000), room = Self.room(count)
        for index in 0..<count {
            // What was typed here is there as LaTeX, with its formulas.
            let text = if let typed { index == 0 ? String(typed.body.prefix(60_000)) : "(The whole text stands with page 1.)" } else { await Studio.make { String((pdf.page(at: index)?.string ?? "").prefix(room)) } }
            var one: [String: Any] = ["id": "\(index + 1)", "text": text]
            // A thick book is read, and looked at only where most of them begin.
            if index < 300 { one["stamp"] = Self.fixed }
            pages.append(one)
            try Task.checkCancellation()
        }
        let wants = try await tell(id, Self.fixed, pages)
        for page in wants {
            try Task.checkCancellation()
            guard let index = Int(page) else { continue }
            let picture = await Studio.make { () -> Data? in
                guard let one = pdf.page(at: index - 1) else { return nil }
                // It may lie on its side.
                let box = one.bounds(for: .cropBox), scale = 1500 / max(box.width, box.height, 1), size = CGSize(width: box.width * scale, height: box.height * scale)
                return Remote.fit(one.thumbnail(of: one.rotation % 180 == 0 ? size : CGSize(width: size.height, height: size.width), for: .cropBox)).data
            }
            if let picture { try await show(id, page, Self.fixed, picture, nil, large: wants.count > Self.many) }
        }
    }

    /// A file that lies here never changes: what is new gets an id of its own.
    private static let fixed = "1"
}

/// Asks whether there may be a copy, once Claude is connected.
struct Copying: ViewModifier {
    /// Something else is open here: later.
    var away = false
    @AppStorage("news") private var known = -1
    @Environment(\.scenePhase) private var phase
    @State private var asking = false

    /// After the news, not over them.
    private var due: Bool { Mirror.shared.asks && !away && phase == .active && known >= News.updates.count }

    func body(content: Content) -> some View {
        content
            .task(id: due) {
                guard due, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
                asking = true
            }
            .alert("May Claude read your notebooks while the app is closed?", isPresented: $asking) {
                Button("Allow") { Mirror.shared.turn(true) }
                Button("Not now", role: .cancel) { Mirror.shared.turn(false) }
            } message: {
                Text("For this, a copy of all your pages, as pictures and text, is kept on our server. It is locked there and opened only when Claude asks for something. You can switch it off in Settings, under “Connect to Claude”: then the copy is deleted at once.")
            }
    }
}

struct CopySection: View {
    private var mirror: Mirror { .shared }

    var body: some View {
        Section {
            Toggle("Also while the app is closed", isOn: Binding(get: { mirror.on == true }, set: { mirror.turn($0) }))
            if mirror.on == true, Remote.shared.linked {
                LabeledContent("Copy for Claude") {
                    if mirror.full { Text("There is no more room") } else if mirror.left > 0 { Text("Still to send: \(mirror.left)") } else if mirror.whole { Text("Complete") } else { ProgressView() }
                }
            }
        } footer: {
            Text("Claude then finds and reads all your notebooks even when Open Write is closed. For this, a copy of all your pages, as pictures and text, is kept on our server. It is locked there and opened only when Claude asks for something. The notebooks themselves stay on this iPad and in your iCloud.\n\nWhat has changed is sent when you close a notebook or leave the app. Many pages at once are sent only over Wi-Fi, while the app is open. When you switch this off, the copy is deleted at once, and also when Open Write wasn’t opened for 90 days.")
        }
    }
}
