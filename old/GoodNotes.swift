import SwiftUI
import UniformTypeIdentifiers

/// Brings in what another app has exported: a zip with PDFs in folders, as GoodNotes makes it, or many PDFs from Notability.
/// Each PDF becomes a notebook, in the same folders. It goes on while the user does something else.
@MainActor @Observable
final class Mover {
    static let shared = Mover()
    var trouble: String?
    @ObservationIgnored private var work: Task<Void, Never>?

    /// What GoodNotes and Notability keep for themselves.
    private static let native: Set<String> = ["goodnotes", "note", "ntb"]

    /// Whether there is anything in a zip that can become a notebook.
    static func fits(_ url: URL) async -> Bool {
        guard url.pathExtension.lowercased() == "zip" else { return false }
        return await Studio.make {
            let held = url.startAccessingSecurityScopedResource()
            defer { if held { url.stopAccessingSecurityScopedResource() } }
            return (try? Zip(url))?.entries.contains { Papers.fits(URL(filePath: $0.name)) || native.contains($0.ending) } ?? false
        }
    }

    /// Takes in zips and single PDFs. `then` is called when the files aren't needed any more.
    func start(_ files: [URL], in folder: UUID?, _ store: Store, then: @escaping () -> Void = {}) {
        guard work == nil else {
            trouble = String(localized: "Notebooks are still coming in. Try again when they are here.")
            return then()
        }
        work = Task {
            // The screen stays on, and there is a little time to finish when the user goes to another app.
            UIApplication.shared.isIdleTimerDisabled = true
            var rest = UIBackgroundTaskIdentifier.invalid
            rest = UIApplication.shared.beginBackgroundTask {
                UIApplication.shared.endBackgroundTask(rest)
                rest = .invalid
            }
            await run(files, folder, store)
            UIApplication.shared.isIdleTimerDisabled = false
            if rest != .invalid { UIApplication.shared.endBackgroundTask(rest) }
            work = nil
            then()
        }
    }

    private func run(_ files: [URL], _ folder: UUID?, _ store: Store) async {
        let held = files.filter { $0.startAccessingSecurityScopedResource() }
        defer { for file in held { file.stopAccessingSecurityScopedResource() } }
        let place = URL.temporaryDirectory.appending(path: "Move-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: place) }

        // First what there is, so that it can say how much is left.
        var loads: [(zip: Zip?, entry: Zip.Entry?, file: URL)] = [], left: [String] = [], native = false, other = 0
        for file in files {
            guard file.pathExtension.lowercased() == "zip" else {
                loads.append((nil, nil, file))
                continue
            }
            guard let zip = await Studio.make({ try? Zip(file) }) else {
                left.append(file.lastPathComponent)
                continue
            }
            for entry in zip.entries {
                if Papers.fits(URL(filePath: entry.name)) { loads.append((zip, entry, file)) } else if Self.native.contains(entry.ending) { native = true } else { other += 1 }
            }
        }

        // What came in before isn't taken in again: so one that was stopped can be started again.
        let known = store.notebooks.reduce(into: Set<String>()) { $0.formUnion($1.papers) }
        var books: [UUID] = [], made: [UUID] = [], twins = 0
        for (index, load) in loads.enumerated() {
            guard !Task.isCancelled else { break }
            Home.shared.working("Bringing in \(index + 1) of \(loads.count)…") { self.work?.cancel() }
            let name = load.entry?.title ?? load.file.deletingPathExtension().lastPathComponent
            do {
                var file = load.file
                if let zip = load.zip, let entry = load.entry {
                    // Its name here is ours, whatever the zip says.
                    file = place.appending(path: "paper." + entry.ending)
                    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
                    let out = file
                    try await Studio.make { Result { try zip.take(entry, to: out) } }.get()
                }
                let source = file
                if let paper = await Studio.make({ try? Papers.look(source).name }), known.contains(paper) {
                    twins += 1
                    continue
                }
                let home = shelf(load.entry?.folders ?? [], in: store.folder(folder)?.id, store, &made)
                let new = try await store.importPages(file, in: home, named: name)
                store.update(new.id, quietly: true) { $0.moved = true }
                books.append(new.id)
            } catch { left.append(name) }
        }

        let count = books.count == 1 ? String(localized: "1 notebook is here.") : String(localized: "\(books.count) notebooks are here.")
        if books.isEmpty { Home.shared.word = nil } else {
            Home.shared.say(plain: Task.isCancelled ? String(localized: "Stopped.") + " " + count : count) {
                for book in books { store.delete(.notebook(book)) }
                // The deepest first. A folder that something else was put into stays.
                for one in made.reversed() where !store.hasNotebooks(in: one) && store.documents(in: one).isEmpty && store.folders(in: one).isEmpty { store.delete(.folder(one)) }
            }
        }
        var lines: [String] = []
        if native { lines.append(loads.isEmpty ? String(localized: "These files open only in the app they come from. Export them again and choose PDF.") : String(localized: "Some files open only in the app they come from. Export those again and choose PDF.")) }
        if loads.isEmpty, !native, left.isEmpty { lines.append(String(localized: "There is no PDF in it.")) }
        if !left.isEmpty { lines.append(String(localized: "Couldn't be opened: \((left.prefix(12) + (left.count > 12 ? ["…"] : [])).joined(separator: ", "))")) }
        if twins > 0 { lines.append(twins == 1 ? String(localized: "One was here already.") : String(localized: "\(twins) were here already.")) }
        if other > 0, !loads.isEmpty { lines.append(other == 1 ? String(localized: "One file that isn't a PDF, slides or a picture was left out.") : String(localized: "\(other) files that aren't PDFs, slides or pictures were left out.")) }
        if !lines.isEmpty { trouble = lines.joined(separator: "\n\n") }
    }

    /// The folder with this way to it. One that is there already is used, the others are made.
    private func shelf(_ names: [String], in top: UUID?, _ store: Store, _ made: inout [UUID]) -> UUID? {
        var here = top
        for (depth, name) in names.enumerated() {
            // What this app exports lies in a folder of its own.
            if depth == 0, name.wholeMatch(of: /Open Write \d{4}-\d{2}-\d{2}/) != nil { continue }
            if let old = store.folders(in: here).first(where: { $0.name.precomposedStringWithCanonicalMapping == name }) { here = old.id } else {
                let new = store.addFolder(name, in: here)
                made.append(new.id)
                here = new.id
            }
        }
        return here
    }
}

/// Says what couldn't be brought in, wherever it was started.
struct Moved: ViewModifier {
    @Bindable private var mover = Mover.shared

    func body(content: Content) -> some View {
        content.alert("Bringing in notebooks", isPresented: Binding(get: { mover.trouble != nil }, set: { if !$0 { mover.trouble = nil } })) {
            Button("OK") {}
        } message: { Text(mover.trouble ?? "") }
    }
}

/// How to get everything out of another app, and the button that brings it in here.
struct MovePage: View {
    /// Closes the settings, so that the notebooks can be seen coming in.
    let leave: () -> Void
    private enum From: String, CaseIterable { case goodnotes = "GoodNotes", notability = "Notability" }
    @Environment(Store.self) private var store
    @State private var from = CommandLine.arguments.contains("notability") ? From.notability : From.goodnotes
    @State private var choosing = false
    @State private var trouble: String?

    var body: some View {
        Sheeted {
            Section {
                Picker(selection: $from) { ForEach(From.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) } } label: { EmptyView() }.pickerStyle(.segmented).labelsHidden()
            }
            switch from {
            case .goodnotes:
                Section {
                    step(1, "In GoodNotes, tap the checkmark at the top and select your folders and notebooks.")
                    step(2, "Tap Export, and choose PDF and Flattened.")
                    step(3, "Save the file to Files, then choose it here.")
                } footer: { Text("Every notebook comes in with its folder, and you can write on its pages. Your old handwriting is part of the page: it looks the same, but can't be erased or moved.") }
            case .notability:
                Section {
                    step(1, "In Notability, open the menu in the library, tap Select Notes and select your notes.")
                    step(2, "Tap Export and choose PDF.")
                    step(3, "Save them to Files, then choose them here. You can choose several at once.")
                } footer: { Text("You can write on the pages. Your old handwriting is part of the page: it looks the same, but can't be erased or moved. Recordings stay in Notability.") }
                Section("If you have a lot of notes") {
                    step(1, "In Notability's settings, open Connectors and turn on the backup to Google Drive or Dropbox. Choose PDF, and turn on Paper to keep the lines.")
                    step(2, "When everything is uploaded, download the folder Notability from there as a zip, and choose it here.")
                }
            }
            Section { Button("Choose the file", systemImage: "folder") { choosing = true } }
        }
        .navigationTitle("Move your notes here").navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.zip, .pdf], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let files):
                guard !files.isEmpty else { return }
                leave()
                Mover.shared.start(files, in: nil, store)
            case .failure(let error): trouble = error.localizedDescription
            }
        }
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: "\(number).circle") }
    }
}
