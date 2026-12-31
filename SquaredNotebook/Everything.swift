import SwiftUI

/// All notebooks and documents as one zip, in the same folders as in the app.
@MainActor @Observable
final class Everything {
    private(set) var busy = false
    private(set) var done = 0
    private(set) var all = 0
    /// What couldn't be put in.
    private(set) var missing: [String] = []
    private(set) var zip: URL?
    /// The zip is there, and iOS asks where to keep it.
    var saving = false
    var trouble: String?
    private var work: Task<Void, Never>?

    func start(_ store: Store, _ cloud: Cloud) {
        guard !busy else { return }
        Tally.did("export")
        work = Task {
            do {
                zip = try await pack(store, cloud)
                saving = true
            } catch {
                if !Task.isCancelled { trouble = error.localizedDescription }
            }
        }
    }

    func stop() { work?.cancel() }

    /// Notebooks become PDFs, documents stay what they are; those of Google become PDFs too.
    private func pack(_ store: Store, _ cloud: Cloud) async throws -> URL {
        busy = true
        defer { busy = false }
        let notebooks = store.notebooks, documents = store.documents.filter { !$0.brief }
        (done, all, missing) = (0, notebooks.count + documents.count, [])

        let place = URL.temporaryDirectory.appending(path: "Export")
        try? FileManager.default.removeItem(at: place)
        let name = "Open Write " + Date.now.formatted(.iso8601.year().month().day())
        let top = place.appending(path: name)
        try FileManager.default.createDirectory(at: top, withIntermediateDirectories: true)

        // Two folders may have the same name, so each gets its place once.
        var places: [UUID: URL] = [:], taken: Set<String> = []
        func free(_ name: String, _ ending: String, in folder: URL) -> URL {
            var number = 1
            while true {
                let whole = Self.clean(name) + (number == 1 ? "" : " \(number)") + (ending.isEmpty ? "" : "." + ending)
                let url = folder.appending(path: whole)
                if taken.insert(url.path.lowercased()).inserted { return url }
                number += 1
            }
        }
        for folder in store.foldersTopDown {
            let new = free(folder.name, "", in: folder.parent.flatMap { places[$0] } ?? top)
            try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
            places[folder.id] = new
        }

        for notebook in notebooks {
            try Task.checkCancellation()
            // Without its print, the PDF would look complete and not be.
            let whole = notebook.papers.allSatisfy { FileManager.default.fileExists(atPath: Papers.file(notebook.id, $0).path) }
            if whole {
                let data = await Studio.make { Export.pdf(notebook) }
                try Disk.write(data, to: free(notebook.name, "pdf", in: notebook.folder.flatMap { places[$0] } ?? top))
            } else { missing.append(notebook.name) }
            done += 1
        }
        for document in documents {
            try Task.checkCancellation()
            do {
                let file = try cloud.file(document)
                let new = free(file.deletingPathExtension().lastPathComponent, file.pathExtension, in: document.folder.flatMap { places[$0] } ?? top)
                try FileManager.default.copyItem(at: file, to: new)
            } catch { missing.append(document.name) }
            done += 1
        }
        try Task.checkCancellation()
        let zip = place.appending(path: name + ".zip")
        try await Task.detached(priority: .userInitiated) { try Self.bundle(top, to: zip) }.value
        try? FileManager.default.removeItem(at: top)
        return zip
    }

    /// A name that every computer takes.
    private static func clean(_ name: String) -> String {
        let good = name.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)).joined(separator: "-")
        let short = String(good.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return short.isEmpty ? String(localized: "Untitled") : short
    }

    /// iOS makes a zip of a folder that is about to be sent somewhere.
    nonisolated private static func bundle(_ folder: URL, to zip: URL) throws {
        var trouble: NSError?, failed: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &trouble) { made in
            do { try FileManager.default.copyItem(at: made, to: zip) } catch { failed = error }
        }
        if let error = trouble ?? failed { throw error }
    }
}

/// The line in the settings that makes the zip.
struct ExportSection: View {
    let everything: Everything
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud

    var body: some View {
        Section {
            if everything.busy {
                LabeledContent("Exporting \(everything.done) of \(everything.all)") { ProgressView() }
                Button("Cancel") { everything.stop() }
            } else {
                Button { everything.start(store, cloud) } label: { Label("Export everything", systemImage: "square.and.arrow.up") }
                    .foregroundStyle(.primary)
                    .disabled(store.notebooks.isEmpty && store.documents.isEmpty)
            }
            if !everything.busy, !everything.missing.isEmpty {
                Text("Not in the zip: \(everything.missing.joined(separator: ", "))").font(.footnote).foregroundStyle(.red)
            }
        } footer: { Text("A zip with every notebook as a PDF and your documents, in the same folders as here.") }
    }
}

/// Asks where to keep the zip once it is made. Closing the settings stops the export.
struct Exporting: ViewModifier {
    @Bindable var everything: Everything

    func body(content: Content) -> some View {
        content
            .fileMover(isPresented: $everything.saving, file: everything.zip) { result in
                if case .failure(let error) = result { everything.trouble = error.localizedDescription }
            }
            .alert("The export didn't work", isPresented: Binding(get: { everything.trouble != nil }, set: { if !$0 { everything.trouble = nil } })) {
                Button("OK") {}
            } message: { Text(everything.trouble ?? "") }
            .onDisappear { everything.stop() }
    }
}
