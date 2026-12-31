import AuthenticationServices
import SwiftUI
import UniformTypeIdentifiers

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
    /// The one that is being dragged.
    @State private var held: Int?
    private var moodle: Moodle { .shared }

    private static let few = 4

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
                        Button(all ? "Show less" : "Show all") { withAnimation(.glide) { all.toggle() } }.font(.subheadline.weight(.medium)).foregroundStyle(Color.sign).buttonStyle(Springy())
                    }
                }
                if moodle.ended {
                    Button { Task { await moodle.signIn(web) } } label: {
                        Text("Sign in to Moodle again").font(.subheadline.weight(.semibold)).foregroundStyle(Color.sign)
                            .padding(.horizontal, 20).frame(minHeight: 44).background(Color.card, in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(Springy()).disabled(moodle.busy)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 24, alignment: .leading)], alignment: .leading, spacing: 18) {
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

    /// Like a notebook that isn't there yet: a leaf of the calendar with the day it is due, and its name beside it.
    private func row(_ homework: Moodle.Homework) -> some View {
        Button { tap(homework) } label: {
            HStack(spacing: 14) {
                leaf(homework)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: homework.name).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        if moodle.isNew(homework) { Circle().fill(Color.sign).frame(width: 7, height: 7).accessibilityLabel("New") }
                    }
                    HStack(spacing: 6) {
                        if let due = homework.due { Text(due, format: .dateTime.hour().minute()).monospacedDigit().fixedSize() }
                        if let course = moodle.course(homework.course) { Text(verbatim: course.name).lineLimit(1) }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Springy()).disabled(moodle.bringing != nil)
        .contextMenu {
            if moodle.sorted { Button("Sort by deadline", systemImage: "calendar") { withAnimation(.glide) { moodle.sort() } } }
            Button("Hide", systemImage: "eye.slash") { withAnimation(.glide) { moodle.hide(homework) } }
        }
        .onDrag {
            held = homework.id
            // A kind of its own: neither does a folder take it, nor does a notebook move the homework.
            let thing = NSItemProvider()
            thing.registerDataRepresentation(forTypeIdentifier: UTType.calendarEvent.identifier, visibility: .ownProcess) { done in
                done(Data(), nil)
                return nil
            }
            return thing
        }
        .onDrop(of: [.calendarEvent], delegate: Placing(id: homework.id, held: $held))
    }

    private func leaf(_ homework: Moodle.Homework) -> some View {
        VStack(spacing: 0) {
            if moodle.bringing == homework.id { ProgressView() } else if let due = homework.due {
                Text(due, format: .dateTime.weekday(.abbreviated)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(due, format: .dateTime.day()).font(.system(size: 23, weight: .semibold)).monospacedDigit().foregroundStyle(Color.sign)
            } else { Image(systemName: "pencil.line").font(.system(size: 20)).foregroundStyle(Color.sign.opacity(0.65)) }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(width: 48, height: 62)
        // The same paper as a notebook.
        .background { RoundedRectangle(cornerRadius: 8).fill(Color.card.shadow(.drop(color: .black.opacity(0.16), radius: 5, y: 2))) }
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(homework.due.map { Text($0, format: .dateTime.weekday(.wide).day().month(.wide)) } ?? Text(verbatim: ""))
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

/// While one is dragged over the others, they make room.
private struct Placing: DropDelegate {
    let id: Int
    @Binding var held: Int?

    func dropEntered(info: DropInfo) {
        guard let held, held != id else { return }
        withAnimation(.glide) { Moodle.shared.move(held, to: id) }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        held = nil
        return true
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
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.sign : .secondary)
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
                    if moodle.hides { Button("Show hidden homework") { moodle.showAll() }.foregroundStyle(Color.sign) }
                } else {
                    Button { Task { await moodle.signIn(web) } } label: {
                        HStack {
                            Text("Sign in to \(Moodle.School.name)")
                            Spacer()
                            if moodle.busy { ProgressView() } else { Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
                        }
                        .foregroundStyle(Color.sign)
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
