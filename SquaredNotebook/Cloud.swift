import Foundation
import Observation

/// The files beside the notebooks, and what a question takes along from them. The notebooks and files themselves are
/// kept on this device and in the user's iCloud: see ICloud.swift.
@MainActor @Observable
final class Cloud {
    /// Brings over what is still only on Google Drive, once.
    let leaving: Leaving
    /// Called when everything is to be compared with iCloud.
    @ObservationIgnored var also: () -> Task<Void, Never>? = { nil }
    @ObservationIgnored private let store: Store
    /// The words of the text documents.
    @ObservationIgnored private var words: [String: String] = [:]

    init(_ store: Store) {
        self.store = store
        leaving = Leaving(store)
    }

    @discardableResult func sync() -> Task<Void, Never>? {
        leaving.start()
        return also()
    }

    /// The file of a document on this device.
    func file(_ document: Document) throws -> URL {
        guard document.waiting else { throw Trouble(text: "“\(document.name)” is still on Google Drive. Choose Google Drive in Settings to bring it here.") }
        guard let file = try FileManager.default.contentsOfDirectory(at: Disk.outbox.appending(path: document.id), includingPropertiesForKeys: nil).first else { throw CocoaError(.fileNoSuchFile) }
        return file
    }

    private func words(_ document: Document) -> String? {
        if let known = words[document.id] { return known }
        guard document.waiting, (document.size ?? 0) < 300_000, let file = try? file(document), let data = try? Data(contentsOf: file), data.count < 300_000 else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        words[document.id] = text
        return text
    }

    /// What a question in this notebook takes along: the briefs of its course and the text
    /// documents beside them, the nearest folder first.
    func knowledge(_ id: UUID) -> (names: [String], text: String) {
        guard let notebook = store[id] else { return ([], "") }
        var names: [String] = [], parts: [String] = [], room = 60_000
        func add(_ name: String, _ title: String, _ text: String?) {
            guard let text, !text.isEmpty, room > 500 else { return }
            names.append(name)
            parts.append("# " + title + "\n" + text.prefix(room))
            room -= text.count
        }
        add(String(localized: "your instructions for this notebook"), "The user's instructions for this notebook", notebook.course)
        for folder in store.path(notebook.folder).reversed() {
            add(String(localized: "your instructions for \(folder.name)"), "The user's instructions for the course “\(folder.name)”", folder.course)
            for document in store.documents(in: folder.id) where document.isText && !document.brief {
                add(document.name, "Document “\(document.name)” in the folder “\(folder.name)”", words(document))
            }
        }
        return (names, parts.joined(separator: "\n\n"))
    }
}
