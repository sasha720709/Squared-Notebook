import Foundation
import Observation
import PencilKit

struct Notebook: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var changed = Date()
    var pages = [UUID()]
    /// The page that was open last.
    var open = 0
    /// What its Claude project knows about the course.
    var course: String?
}

/// Everything lives in Documents/Notebooks/<notebook>/: notebook.json, chat.json
/// and one PencilKit file for each page.
enum Disk {
    static let root = URL.documentsDirectory.appending(path: "Notebooks")
    static let queue = DispatchQueue(label: "disk")

    static func folder(_ notebook: UUID) -> URL { root.appending(path: notebook.uuidString) }
    static func ink(_ notebook: UUID, _ page: UUID) -> URL {
        folder(notebook).appending(path: page.uuidString + ".ink")
    }

    static func drawing(_ notebook: UUID, _ page: UUID) -> PKDrawing {
        let url = ink(notebook, page)
        guard let data = try? Data(contentsOf: url) else { return PKDrawing() }
        if let drawing = try? PKDrawing(data: data) { return drawing }
        // Never write over ink that this version can't read.
        try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("unreadable"))
        return PKDrawing()
    }

    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}

@MainActor @Observable
final class Store {
    private(set) var notebooks: [Notebook] = []

    init() {
        let folders = (try? FileManager.default.contentsOfDirectory(at: Disk.root, includingPropertiesForKeys: nil)) ?? []
        notebooks = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "notebook.json")) else { return nil }
            return try? JSONDecoder().decode(Notebook.self, from: data)
        }
        .sorted { $0.changed > $1.changed }
    }

    subscript(id: UUID) -> Notebook? { notebooks.first { $0.id == id } }

    func add(_ name: String) -> Notebook {
        let notebook = Notebook(name: name)
        put(notebook)
        return notebook
    }

    func put(_ notebook: Notebook) {
        notebooks.removeAll { $0.id == notebook.id }
        notebooks.append(notebook)
        notebooks.sort { $0.changed > $1.changed }
        guard let data = try? JSONEncoder().encode(notebook) else { return }
        Disk.queue.async {
            try? Disk.write(data, to: Disk.folder(notebook.id).appending(path: "notebook.json"))
        }
    }

    func rename(_ id: UUID, to name: String) {
        guard var notebook = self[id] else { return }
        notebook.name = name
        put(notebook)
    }

    func setCourse(_ id: UUID, _ text: String?) {
        guard var notebook = self[id] else { return }
        notebook.course = text
        put(notebook)
    }

    func delete(_ id: UUID) {
        notebooks.removeAll { $0.id == id }
        Disk.queue.async { try? FileManager.default.removeItem(at: Disk.folder(id)) }
    }
}
