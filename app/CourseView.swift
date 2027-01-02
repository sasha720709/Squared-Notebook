import SwiftUI

/// What Claude should always keep to in a course: how the user wants to be helped, the
/// lecturer's notation, the rules for homework. The user writes it, or their Claude project
/// for the course does: apps can't look into projects, so it is asked for it.
struct CourseView: View {
    @Environment(Store.self) private var store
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
    private var saved: String { kept(folder) }
    private func kept(_ folder: UUID?) -> String { store.folder(folder)?.course ?? (folder == nil ? notebook.flatMap { store[$0]?.course } : nil) ?? "" }

    private var request: String {
        """
        I solve problems for this course in my own handwriting app and ask Claude about them there. That Claude can't see this project, so write instructions for it.
        Read this project's instructions and files, and anything else you know here about the course. Then write, at most 15,000 characters:
        - how I want to be helped, and the rules for assignments;
        - the notation and definitions the lecturer uses;
        - the theorems, algorithms and methods we are expected to use, each stated;
        - where the course is now.
        Put formulas in $...$. Leave out what you aren't sure of.

        Answer with the instructions alone, in one code block, so that I can copy them.
        """
    }

    var body: some View {
        NavigationStack {
            Sheeted {
                Section {
                    if notebook != nil, chain.count > 1 {
                        Picker("For", selection: $folder) { ForEach(chain) { Text($0.name).tag(Optional($0.id)) } }
                    }
                    TextEditor(text: $text).frame(minHeight: 200).font(.callout)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("For example: Explain in English. Use only what we have proved.")
                                    .font(.callout).foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false)
                            }
                        }
                        .accessibilityIdentifier("instructions")
                } footer: {
                    Text("\(Job.answers.name) gets this with every question in “\(name)”.")
                }
                Section {
                    Button(copied ? "Copied" : "Copy the request", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = request
                        copied = true
                    }
                    Button("Open Claude", systemImage: "arrow.up.forward") { Self.openClaude() }
                    Button("Paste the answer", systemImage: "clipboard") {
                        Task { if let new = await Studio.system({ UIPasteboard.general.string }) { text = Self.clean(new) } }
                    }
                } header: { Text("Or let your Claude project write it") } footer: {
                    Text("Send the request to your project and paste its answer here.")
                }
                if let folder {
                    let along = store.documents(in: folder).filter { $0.isText && !$0.brief }
                    if !along.isEmpty {
                        Section("\(Job.answers.name) also gets these documents") { ForEach(along) { Label($0.name, systemImage: "doc.text") } }
                    }
                }
            }
            .navigationTitle("Instructions for \(Job.answers.name)")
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
            .onChange(of: folder) { old, _ in
                // What was just written stays, unless this folder has instructions of its own.
                if !saved.isEmpty || text == kept(old) { text = saved }
                copied = false
            }
        }
        .interactiveDismissDisabled(text != saved)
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
