import SwiftUI

/// Gives a notebook what a Claude project knows about the course. Apps can't read
/// projects, so the project writes a brief, and it is pasted here.
struct CourseView: View {
    let id: UUID
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var copied = false

    private static let request = """
    I solve problems for this course in a handwriting app and ask Claude about them there. That Claude can't see this project, so write a brief for it.
    Read this project's instructions and files, and anything else you know here about the course. Then write, in Markdown and at most 15,000 characters:
    - the notation and definitions the lecturer uses;
    - the theorems, algorithms and methods we are expected to use, each stated;
    - the rules for assignments, and how I want to be helped;
    - where the course is now.
    Put formulas in $...$. Leave out what you aren't sure of. Answer with the brief alone, in one code block, so that I can copy it.
    """

    var body: some View {
        NavigationStack {
            Form {
                Section("1. Ask your project") {
                    Button(copied ? "Copied" : "Copy the request", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = Self.request
                        copied = true
                    }
                    Link(destination: URL(string: "https://claude.ai/projects")!) {
                        Label("Open your Claude projects", systemImage: "arrow.up.forward")
                    }
                    Text("Paste it into a new chat inside the course's project, and copy the brief that comes back.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Paste the brief", systemImage: "clipboard") { if let new = UIPasteboard.general.string { text = Self.clean(new) } }
                    TextEditor(text: $text).frame(minHeight: 260).font(.callout).accessibilityIdentifier("brief")
                } header: {
                    Text("2. Paste what it wrote")
                } footer: {
                    Text("Claude gets this with every question in this notebook. Do it again when the project has changed.")
                }
            }
            .navigationTitle("Course")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let new = Self.clean(text)
                        store.setCourse(id, new.isEmpty ? nil : String(new.prefix(40_000)))
                        dismiss()
                    }
                }
            }
            .onAppear { text = store[id]?.course ?? "" }
        }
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
