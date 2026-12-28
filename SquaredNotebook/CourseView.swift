import SwiftUI

/// Gives a course what its Claude project knows. Apps can't look into projects, so the
/// project writes a brief: into the course's folder on Drive, or to be pasted here.
struct CourseView: View {
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    /// Set when it was opened from a notebook.
    private let notebook: UUID?
    @State private var folder: UUID?
    @State private var text = ""
    @State private var copied = false
    @State private var chosen = false

    init(folder: UUID) {
        notebook = nil
        _folder = State(initialValue: folder)
    }

    init(notebook: UUID) { self.notebook = notebook }

    private var chain: [Folder] { store.path(notebook.flatMap { store[$0]?.folder } ?? folder) }
    private var saved: String { store.folder(folder)?.course ?? (folder == nil ? notebook.flatMap { store[$0]?.course } : nil) ?? "" }
    private var link: URL? { cloud.signedIn ? store.folder(folder)?.drive.flatMap { URL(string: "https://drive.google.com/drive/folders/" + $0.file) } : nil }

    private var request: String {
        let start = """
        I solve problems for this course in my own handwriting app and ask Claude about them there. That Claude can't see this project, so write a brief for it.
        Read this project's instructions and files, and anything else you know here about the course. Then write, at most 15,000 characters:
        - the notation and definitions the lecturer uses;
        - the theorems, algorithms and methods we are expected to use, each stated;
        - the rules for assignments, and how I want to be helped;
        - where the course is now.
        Put formulas in $...$. Leave out what you aren't sure of.

        """
        guard let link else { return start + "Answer with the brief alone, in one code block, so that I can copy it." }
        return start + """
        Save it as a Google Doc named “Course brief” in this folder on my Google Drive: \(link.absoluteString)
        My app reads it from there. If there is already one that you wrote, update it. My handwritten notebooks for the course are in the same folder as PDFs, so you can look at them too.
        If you can't reach my Google Drive, answer with the brief alone, in one code block, so that I can copy it.
        """
    }

    var body: some View {
        NavigationStack {
            Form {
                if notebook != nil, chain.count > 1 {
                    Section { Picker("For the folder", selection: $folder) { ForEach(chain) { Text($0.name).tag(Optional($0.id)) } } } footer: {
                        Text("It goes along with every question in this folder and the folders in it.")
                    }
                }
                Section {
                    Button(copied ? "Copied" : "Copy the request", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = request
                        copied = true
                    }
                    Link(destination: URL(string: "https://claude.ai/projects")!) { Label("Open your Claude projects", systemImage: "arrow.up.forward") }
                } header: { Text("Ask the course's project") } footer: {
                    Text(link == nil
                        ? "Send it in a new chat inside the project, copy the brief that comes back, and paste it below."
                        : "Send it in a new chat inside the project. It saves the brief in this folder on your Drive, and the app takes it from there. Or paste the brief below.")
                }
                Section {
                    Button("Paste the brief", systemImage: "clipboard") { if let new = UIPasteboard.general.string { text = Self.clean(new) } }
                    TextEditor(text: $text).frame(minHeight: 200).font(.callout).accessibilityIdentifier("brief")
                } header: { Text("The brief") }
                if let folder {
                    let along = store.documents(in: folder).filter { $0.isText && !$0.brief }
                    Section {
                        ForEach(along) { Label($0.name, systemImage: "doc.text") }
                        if let link { Link(destination: link) { Label("Open this folder on Drive", systemImage: "arrow.up.forward") } }
                    } header: { Text("Documents that go along") } footer: {
                        Text(along.isEmpty
                            ? "Google Docs and text files in this folder go along with every question too."
                            : "The words of these go along with every question. PDFs don't: they would make each question expensive.")
                    }
                }
            }
            .navigationTitle(store.folder(folder)?.name ?? "Course")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear {
                guard !chosen else { return }
                chosen = true
                // A semester, then a course, then what is in it: the course is the second.
                if notebook != nil { folder = (chain.first { $0.course != nil } ?? chain.dropFirst().first ?? chain.first)?.id }
                text = saved
            }
            .onChange(of: folder) {
                text = saved
                copied = false
            }
        }
    }

    private func save() {
        let new = Self.clean(text), course = new.isEmpty ? nil : String(new.prefix(40_000))
        if let folder { store.update(folder: folder) { $0.course = course } } else if let notebook { store.update(notebook) { $0.course = course } }
        dismiss()
    }

    /// Without the code block around it.
    private static func clean(_ text: String) -> String {
        var lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        if let first = lines.first, first.hasPrefix("```"), lines.count > 1, lines.last == "```" {
            lines.removeFirst()
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }
}
