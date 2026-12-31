import AuthenticationServices
import SwiftUI

/// What is to be done for the university, on the main page. It is only there while there is something. A tap makes a
/// notebook of it, or opens the one that it has become.
struct HomeworkList: View {
    let open: (UUID) -> Void
    @Environment(Store.self) private var store
    @Environment(\.webAuthenticationSession) private var web
    @State private var all = false
    @State private var pick: Pick?
    @State private var trouble: String?
    /// What opens after the words about what is missing.
    @State private var next: UUID?
    private var moodle: Moodle { .shared }

    private static let few = 3

    struct Pick: Identifiable {
        let homework: Moodle.Homework
        let files: [Moodle.File]
        var chosen: Set<Moodle.File>
        var id: Int { homework.id }
    }

    var body: some View {
        let todo = moodle.open
        if moodle.signed, !todo.isEmpty || moodle.ended {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Homework").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if todo.count > Self.few {
                        Button(all ? "Show less" : "Show all") { withAnimation(.glide) { all.toggle() } }.font(.subheadline).foregroundStyle(Color.vivid).buttonStyle(.plain)
                    }
                }
                VStack(spacing: 8) {
                    if moodle.ended {
                        Button { Task { await moodle.signIn(web) } } label: {
                            Text("Sign in to Moodle again").fontWeight(.medium).foregroundStyle(Color.vivid).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                                .padding(.horizontal, 18).background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain).disabled(moodle.busy)
                    }
                    ForEach(all ? todo : Array(todo.prefix(Self.few))) { row($0) }
                }
            }
            .sheet(item: $pick) { one in
                Picking(pick: one) { files in
                    pick = nil
                    bring(one.homework, files)
                }
            }
            .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
                Button("OK") {
                    if let next { open(next) }
                    next = nil
                }
            } message: { Text(trouble ?? "") }
        }
    }

    private func row(_ homework: Moodle.Homework) -> some View {
        let new = moodle.isNew(homework)
        return Button { tap(homework) } label: {
            HStack(spacing: 14) {
                Circle().fill(Color.vivid).frame(width: 9, height: 9).opacity(new ? 1 : 0).accessibilityLabel("New").accessibilityHidden(!new)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: homework.name).font(.body.weight(.medium)).lineLimit(1)
                    if let course = moodle.course(homework.course) { Text(verbatim: course.name).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 12)
                if moodle.bringing == homework.id { ProgressView() } else if let due = homework.due {
                    Self.said(due).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().fixedSize()
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 11)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(moodle.bringing != nil)
        .contextMenu { Button("Hide", systemImage: "eye.slash") { withAnimation(.glide) { moodle.hide(homework) } } }
    }

    /// Within a week the day and the hour, later the date.
    private static func said(_ due: Date) -> Text {
        due.timeIntervalSinceNow < 6 * 86_400 ? Text(due, format: .dateTime.weekday(.abbreviated).hour().minute()) : Text(due, format: .dateTime.day().month(.abbreviated))
    }

    private func tap(_ homework: Moodle.Homework) {
        if let there = moodle.notebook(homework, store) { return open(there) }
        guard homework.files.isEmpty else { return bring(homework, homework.files) }
        Task {
            do {
                let near = try await moodle.beside(homework)
                if near.all.isEmpty { bring(homework, []) } else { pick = Pick(homework: homework, files: near.all, chosen: near.likely) }
            } catch { trouble = error.localizedDescription }
        }
    }

    private func bring(_ homework: Moodle.Homework, _ files: [Moodle.File]) {
        Task {
            do {
                let (book, made) = try await moodle.bring(homework, files, store)
                guard !made.lost.isEmpty else { return open(book) }
                next = book
                trouble = String(localized: "“\(made.lost.joined(separator: ", "))” couldn't be brought from Moodle. The rest is here.")
            } catch is CancellationError {} catch { trouble = error.localizedDescription }
        }
    }
}

/// The homework has no files of its own: which of those beside it belong to it?
private struct Picking: View {
    @State var pick: HomeworkList.Pick
    let done: ([Moodle.File]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Sheeted {
                Section("Which files belong to it?") {
                    ForEach(pick.files) { file in
                        let on = pick.chosen.contains(file)
                        Button { if on { pick.chosen.remove(file) } else { pick.chosen.insert(file) } } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.vivid : .secondary)
                                Text(verbatim: file.title ?? file.name).foregroundStyle(Color.primary)
                            }
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .navigationTitle(Text(verbatim: pick.homework.name)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Open") { done(pick.files.filter(pick.chosen.contains)) } }
            }
        }
    }
}

struct MoodleRow: View {
    var body: some View {
        Section {
            NavigationLink { MoodlePage() } label: {
                LabeledContent { if Moodle.shared.signed { Text(verbatim: Moodle.shared.person ?? "") } } label: { Label { Text(verbatim: "Moodle") } icon: { Image(systemName: "graduationcap") } }
            }
        }
    }
}

struct MoodlePage: View {
    @Environment(\.webAuthenticationSession) private var web
    private var moodle: Moodle { .shared }

    var body: some View {
        Sheeted {
            Section {
                if moodle.signed, !moodle.ended {
                    LabeledContent("Account") { Text(verbatim: moodle.person ?? "") }
                    if moodle.hides { Button("Show hidden homework") { moodle.showAll() } }
                } else {
                    Button { Task { await moodle.signIn(web) } } label: {
                        HStack {
                            Text("Sign in to \(Moodle.School.name)")
                            Spacer()
                            if moodle.busy { ProgressView() }
                        }
                    }
                    .disabled(moodle.busy)
                }
                if let trouble = moodle.trouble { Text(verbatim: trouble).foregroundStyle(.red) }
            } footer: { Text("New homework appears on the main page. The app only reads, and your sign-in stays on this iPad.") }
            if moodle.signed { Section { Button("Sign out", role: .destructive) { moodle.signOut() } } }
        }
        .navigationTitle(Text(verbatim: "Moodle")).navigationBarTitleDisplayMode(.inline)
    }
}
