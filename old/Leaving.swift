import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import SwiftUI

/// Everything in the folder “Squared” on Drive.
private struct Tree {
    private(set) var files: [DriveFile] = []
    private var known: Set<String> = []

    init(_ root: String) async throws {
        var level = [root]
        while !level.isEmpty {
            var next: [String] = []
            for start in stride(from: 0, to: level.count, by: 40) {
                let some = level[start..<min(start + 40, level.count)].map { "'\($0)' in parents" }
                for file in try await Drive.list("(" + some.joined(separator: " or ") + ")") where known.insert(file.id).inserted {
                    files.append(file)
                    if file.isFolder { next.append(file.id) }
                }
            }
            level = next
        }
    }

    subscript(id: String?) -> DriveFile? { files.first { $0.id == id } }
    func paper(_ name: String, _ book: UUID) -> DriveFile? { files.first { $0.kind == "paper" && $0.book == book && $0.appProperties?["paper"] == name } }
    func first(_ kind: String, _ book: UUID) -> DriveFile? { files.first { $0.kind == kind && $0.book == book } }
}

/// The app no longer uses Google Drive. Before the last of it goes, this brings over what is still only there:
/// notebooks, the PDFs behind their pages, instructions and other files. Then it forgets the sign-in.
/// Nothing on Drive is changed or deleted. What was brought over goes to iCloud like everything else, and two devices
/// that both bring the same file give it the same id, so that it stays one.
/// Once everybody has had this build, this file goes, with Drive.swift, Google.swift and the client ID.
@MainActor @Observable
final class Leaving {
    private static let key = "drive.moved"

    /// Nothing is left to be brought.
    private(set) var over = !Google.ready || UserDefaults.standard.bool(forKey: Leaving.key)
    private(set) var signedIn = Google.signedIn
    private(set) var busy = false
    private(set) var trouble: String?

    /// Called when something has come.
    @ObservationIgnored var fetched: () -> Void = {}
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var problem: Error?
    /// Something has to wait for the next time.
    @ObservationIgnored private var unfinished = false
    @ObservationIgnored private var brought = 0
    @ObservationIgnored private var stays = 0
    @ObservationIgnored private var tree: Tree!

    /// What was kept on Drive can't be seen with this sign-in: it is most likely in another Google account. That must
    /// never count as brought, or as deleted.
    private struct Elsewhere: LocalizedError {
        var all: Bool
        var errorDescription: String? {
            all ? String(localized: "There is no folder “Squared” in this Google account. Sign in with the one you used before.")
                : String(localized: "Some of your files aren't in this Google account. Sign in with the one you used before.")
        }
    }

    init(_ store: Store) { self.store = store }

    func signedInNow() {
        signedIn = Google.signedIn
        start()
    }

    func start() {
        guard !over, signedIn, run == nil else { return }
        (busy, trouble) = (true, nil)
        run = Task {
            do {
                (problem, unfinished, brought, stays) = (nil, false, 0, 0)
                try await bring()
                if let problem { throw problem }
                if !unfinished { end() }
            } catch is CancellationError {
            } catch {
                trouble = error is URLError ? String(localized: "No connection to Google Drive. It will try again.") : error.localizedDescription
                if error is Google.SignedOut { signedIn = false }
                if error is Elsewhere {
                    // Another account can be chosen. The list stays as it is.
                    signedIn = false
                    await Google.shared.forget()
                }
            }
            (busy, run) = (false, nil)
            if brought > 0 {
                store.changed()
                fetched()
            }
        }
    }

    private func end() {
        finish()
        if stays > 0 {
            Home.shared.say("Your files from Google Drive are here now. \(stays) that open only in Google stayed there.")
        } else if brought > 0 { Home.shared.say("Your files from Google Drive are here now.") }
    }

    /// The user wants nothing more from there.
    func leave() {
        run?.cancel()
        finish()
    }

    private func finish() {
        (over, signedIn, trouble) = (true, false, nil)
        UserDefaults.standard.set(true, forKey: Self.key)
        // What is still in the list is no file of its own: instructions that are kept with their folder, or what opens
        // only in Google.
        store.setDocuments(store.documents.filter(\.waiting))
        for old in ["drive.root", "drive.last"] { UserDefaults.standard.removeObject(forKey: old) }
        Task { await Google.shared.forget() }
    }

    /// One thing that fails doesn't hold up the others.
    private func each<Thing>(_ things: [Thing], _ work: (Thing) async throws -> Void) async throws {
        for thing in things {
            try Task.checkCancellation()
            do { try await work(thing) } catch let error where error is URLError || error is Google.SignedOut || error is CancellationError { throw error } catch {
                if problem == nil { problem = error }
            }
        }
    }

    // MARK: Bringing it

    private func bring() async throws {
        let before = UserDefaults.standard.string(forKey: "drive.root"), there = try await Drive.look(before)?.id
        var root = there
        if root == nil { root = try await Drive.list("appProperties has { key='squared' and value='root' }").first?.id }
        guard let top = root else { throw Elsewhere(all: true) }
        tree = try await Tree(top)
        try await each(tree.files.filter { $0.kind == "ink" }) { try await self.notebook($0) }
        // Notebooks that are here, but without all of the PDFs behind their pages.
        try await each(store.notebooks) { try await self.papers(of: $0.papers, $0.id) }
        try await each(tree.files.filter { $0.kind == "brief" }) { try await self.brief($0) }
        try await documents()
        // It has a folder “Squared”, but not the one that this device knew.
        if before != nil, there == nil, problem == nil { problem = Elsewhere(all: false) }
    }

    /// Our folder for one on Drive. It is made when something comes into it.
    private func home(_ file: String?) -> UUID? {
        guard let there = tree[file], there.isFolder, there.kind != "originals" else { return nil }
        if let folder = store.folders.first(where: { $0.drive?.file == there.id }) { return folder.id }
        let id = there.appProperties?["folder"].flatMap(UUID.init)
        if let id, store.folder(id) != nil { return id }
        let new = Folder(id: id ?? UUID(), name: there.name, parent: home(there.parent), drive: Place(file: there.id, name: there.name))
        store.adopt(new)
        return new.id
    }

    private func papers(of names: Set<String>, _ book: UUID) async throws {
        for name in names where !FileManager.default.fileExists(atPath: Papers.file(book, name).path) {
            guard let paper = tree.paper(name, book) else { continue }
            let data = try await Drive.download(paper.id)
            try Disk.queue.sync { try Disk.write(data, to: Papers.file(book, name)) }
            brought += 1
        }
    }

    private func notebook(_ ink: DriveFile) async throws {
        guard let id = ink.book, !store.bin.contains(where: { $0.id == id }), !store.goneBooks.contains(id) else { return }
        let mine = store[id], stamp = ink.stamp ?? 0
        func newer(than date: Date?) -> Bool { stamp > (date?.timeIntervalSince1970 ?? 0) + 0.001 }
        // What is here is as new as what is there.
        if let mine, !newer(than: mine.saved) || !newer(than: mine.stamp) { return }
        if store.inUse.contains(id) { return unfinished = true }
        let data = try await Drive.download(ink.id)
        let packed = try await Task.detached { try Export.notebook(in: data) }.value
        guard packed.id == id else { return }
        try await papers(of: packed.papers, id)
        guard store[id] == mine, !store.inUse.contains(id) else { return unfinished = true }
        if let mine, mine.saved == nil || mine.saved != mine.stamp {
            // Written in here and there: both stay. The id goes by what is in it, so another time it is the same one.
            let bytes = Array(Insecure.MD5.hash(data: data))
            let other = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
            guard store[other] == nil, !store.bin.contains(where: { $0.id == other }) else { return }
            var book = try await Task.detached { try Export.double(data, as: other) }.value
            book.folder = mine.folder
            store.adopt(book)
        } else {
            var book = try await Task.detached { try Export.unpack(data) }.value
            if let mine {
                (book.name, book.folder, book.drive) = (mine.name, mine.folder, mine.drive)
            } else if let pdf = tree.first("pdf", id) { (book.name, book.folder) = (pdf.title, home(pdf.parent)) } else if store.folder(book.folder) == nil { book.folder = nil }
            (book.original, book.saved) = (ink.id, book.stamp)
            store.adopt(book)
        }
        brought += 1
    }

    /// The instructions for a course. Those that were changed here stay.
    private func brief(_ there: DriveFile) async throws {
        guard let id = home(there.parent), let folder = store.folder(id), folder.briefVersion != there.version else { return }
        if let text = folder.course {
            let version = Insecure.MD5.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
            guard version == folder.briefVersion else { return }
        }
        let new = String(decoding: try await Drive.download(there.id), as: UTF8.self)
        store.update(folder: id, quietly: true) {
            guard $0.course == folder.course else { return }
            ($0.course, $0.brief, $0.briefVersion) = (new, there.id, there.version)
        }
        brought += 1
    }

    /// All other files. They are kept like those that were imported here.
    private func documents() async throws {
        // One that was made into a notebook is no document any more.
        let books = Set(store.notebooks.compactMap { $0.drive?.file } + store.bin.compactMap { $0.notebook.drive?.file })
        let originals = tree.files.first { $0.kind == "originals" }?.id
        var files = tree.files.filter { file in
            guard !file.isFolder, !books.contains(file.id), !store.goneFiles.contains(file.id), originals == nil || file.parent != originals else { return false }
            guard let kind = file.kind else { return true }
            // The PDF of a notebook that is nowhere any more.
            guard kind == "pdf", let id = file.book else { return false }
            return store[id] == nil && !store.bin.contains { $0.id == id } && !store.goneBooks.contains(id) && tree.first("ink", id) == nil
        }
        // Some that were in the list may have been taken out of the folder. One in Drive's bin was deleted there. One
        // that can't be seen at all stays in the list.
        try await each(store.documents.filter { !$0.waiting && !$0.brief && self.tree[$0.id] == nil }) { old in
            switch try await Drive.find(old.id) {
            case nil: throw Elsewhere(all: false)
            case let file? where file.trashed == true: self.store.setDocuments(self.store.documents.filter { $0.id != old.id })
            case let file?: files.append(file)
            }
        }
        try await each(files) { try await self.document($0) }
    }

    private func document(_ there: DriveFile) async throws {
        let id = "new-" + there.id, old = store.document(there.id)
        guard store.document(id) == nil else { return }
        var name = old?.name ?? there.name, type = there.mimeType
        let data: Data
        if type.hasPrefix("application/vnd.google-apps.") {
            // Google's own kinds aren't files. Instructions have to stay text, for the AI. The others become PDFs.
            let kind = type.split(separator: ".").last.map(String.init) ?? ""
            guard ["document", "spreadsheet", "presentation", "drawing"].contains(kind) else {
                stays += 1
                return store.setDocuments(store.documents.filter { $0.id != there.id })
            }
            let text = kind == "document" && name.localizedCaseInsensitiveContains("instructions")
            type = text ? "text/markdown" : "application/pdf"
            data = try await Drive.export(there.id, as: type)
            name += text ? ".md" : ".pdf"
        } else { data = try await Drive.download(there.id) }
        let folder = old.map(\.folder) ?? home(there.parent), spot = Disk.outbox.appending(path: id)
        let file = spot.appending(path: name.replacingOccurrences(of: "/", with: "-"))
        try await Task.detached {
            // Only one file may lie there.
            try? FileManager.default.removeItem(at: spot)
            try Disk.write(data, to: file)
        }.value
        // It was deleted here in the meantime.
        if old != nil, store.document(there.id) == nil { return try FileManager.default.removeItem(at: spot) }
        store.adopt(Document(id: id, name: name, type: type, folder: folder, size: data.count))
        brought += 1
    }
}

/// In the settings, for as long as there may be something on Drive.
struct LeavingSection: View {
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @State private var asking = false

    var body: some View {
        let leaving = cloud.leaving
        // An iPhone gets everything from iCloud, so it only asks when something in its list is missing.
        if !leaving.over, leaving.signedIn || !Phone.here || store.documents.contains(where: { !$0.waiting }) {
            Section {
                if leaving.busy {
                    LabeledContent("Bringing your files here") { ProgressView() }
                } else {
                    if leaving.signedIn { Button("Bring my files here") { leaving.start() } } else { GoogleButton() }
                    Button("I need nothing from there") { asking = true }
                }
                if let trouble = leaving.trouble { Text(trouble).foregroundStyle(.red) }
            } header: { Text("Google Drive") } footer: {
                Text("The app no longer uses Google Drive. If you have files there that aren't here, bring them over now. Nothing on your Drive is changed or deleted.")
            }
            .alert("Leave the rest on Google Drive?", isPresented: $asking) {
                Button("Leave it there") { leaving.leave() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Everything stays on your Drive, in the folder “Squared”. The app won't ask again.") }
        }
    }
}

private struct GoogleButton: View {
    @Environment(Cloud.self) private var cloud
    @Environment(\.webAuthenticationSession) private var web
    @State private var busy = false
    @State private var trouble: String?

    var body: some View {
        Button("Sign in to Google and bring them") {
            busy = true
            Task {
                do {
                    let start = Google.start()
                    let back = try await web.authenticate(using: start.url, callbackURLScheme: Google.scheme, preferredBrowserSession: .shared)
                    try await Google.shared.finish(back, start)
                    cloud.leaving.signedInNow()
                } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                } catch { trouble = error.localizedDescription }
                busy = false
            }
        }
        .disabled(busy)
        .alert("You aren't signed in", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
    }
}
