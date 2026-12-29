import SwiftUI

/// What Claude should always keep to in a course: how the user wants to be helped, the
/// lecturer's notation, the rules for homework. The user writes it, or their Claude project
/// for the course does: apps can't look into projects, so it is asked for it.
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
    private var name: String { store.folder(folder)?.name ?? notebook.flatMap { store[$0]?.name } ?? "" }
    private var saved: String { store.folder(folder)?.course ?? (folder == nil ? notebook.flatMap { store[$0]?.course } : nil) ?? "" }
    private var link: URL? { cloud.signedIn ? store.folder(folder)?.drive.flatMap { URL(string: "https://drive.google.com/drive/folders/" + $0.file) } : nil }

    private var request: String {
        let start = """
        I solve problems for this course in my own handwriting app and ask Claude about them there. That Claude can't see this project, so write instructions for it.
        Read this project's instructions and files, and anything else you know here about the course. Then write, at most 15,000 characters:
        - how I want to be helped, and the rules for assignments;
        - the notation and definitions the lecturer uses;
        - the theorems, algorithms and methods we are expected to use, each stated;
        - where the course is now.
        Put formulas in $...$. Leave out what you aren't sure of.

        """
        guard let link else { return start + "Answer with the instructions alone, in one code block, so that I can copy them." }
        return start + """
        Save them as a Google Doc named “Instructions for Claude” in this folder on my Google Drive: \(link.absoluteString)
        My app reads them from there. If there is already one that you wrote, update it. My handwritten notebooks for the course are in the same folder as PDFs, so you can look at them too.
        If you can't reach my Google Drive, answer with the instructions alone, in one code block, so that I can copy them.
        """
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if notebook != nil, chain.count > 1 {
                        Picker("For", selection: $folder) { ForEach(chain) { Text($0.name).tag(Optional($0.id)) } }
                    }
                    TextEditor(text: $text).frame(minHeight: 200).font(.callout)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("For example: Explain in English, but use the Hebrew terms from the lectures. Never use a theorem we haven't proved. We write δ(s,v) for the distance.")
                                    .font(.callout).foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false)
                            }
                        }
                        .accessibilityIdentifier("instructions")
                } footer: {
                    Text("\(Provider.current.name) gets this with every question you ask in “\(name)”, so you never have to repeat it.")
                }
                Section {
                    Button(copied ? "Copied" : "Copy the request", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = request
                        copied = true
                    }
                    Button("Open Claude", systemImage: "arrow.up.forward") { Self.openClaude() }
                    if link == nil { Button("Paste the answer", systemImage: "clipboard") { if let new = UIPasteboard.general.string { text = Self.clean(new) } } }
                } header: { Text("Or let your Claude project write it") } footer: {
                    Text(link == nil
                        ? "Your project for the course knows most of this already. Send it the request in a new chat, copy its answer and paste it here."
                        : "Your project for the course knows most of this already. Send it the request in a new chat. It saves the instructions in this folder on your Drive, and the app finds them there.")
                }
                if let folder {
                    let along = store.documents(in: folder).filter { $0.isText && !$0.brief }
                    if !along.isEmpty {
                        Section("\(Provider.current.name) also gets these documents") { ForEach(along) { Label($0.name, systemImage: "doc.text") } }
                    }
                }
            }
            .navigationTitle("Instructions for \(Provider.current.name)")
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

    /// The Claude app, or the website if it isn't installed.
    private static func openClaude() {
        UIApplication.shared.open(URL(string: "claude://claude.ai/projects")!) { there in
            if !there { UIApplication.shared.open(URL(string: "https://claude.ai/projects")!) }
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
