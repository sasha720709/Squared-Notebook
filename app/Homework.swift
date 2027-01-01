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
    /// The one that Moodle is asked about, which may take seconds.
    @State private var asking: Int?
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
                    Text("Homework").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader).modifier(Along())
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
                    .buttonStyle(Springy()).disabled(moodle.busy).modifier(Along())
                }
                Leaves {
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
                        Fitting(names: Short.homework(homework.name), lines: true).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        if moodle.isNew(homework) { Circle().fill(Color.sign).frame(width: 7, height: 7).accessibilityLabel("New") }
                    }
                    if let course = moodle.course(homework.course) {
                        Fitting(names: Short.course(course.name)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(height: Leaves<EmptyView>.high)
            .contentShape(Rectangle())
        }
        .buttonStyle(Springy()).disabled(moodle.bringing != nil || asking != nil)
        .contextMenu {
            // The whole of what is shown shortly.
            Section {
                Button("Hide", systemImage: "eye.slash") { withAnimation(.glide) { moodle.hide(homework) } }
            } header: {
                let course = moodle.course(homework.course)?.name ?? homework.name
                if let due = homework.due { Text(verbatim: course + "\n") + Text(due, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) } else { Text(verbatim: course) }
            }
            if moodle.sorted { Button("Sort by deadline", systemImage: "calendar") { withAnimation(.glide) { moodle.sort() } } }
        }
        .lifted {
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
            if [moodle.bringing, asking].contains(homework.id) { ProgressView() } else if let due = homework.due {
                Text(due, format: .dateTime.weekday(.abbreviated)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(due, format: .dateTime.day()).font(.system(size: 23, weight: .semibold)).monospacedDigit().foregroundStyle(Color.sign)
            } else { Image(systemName: "pencil.line").font(.system(size: 20)).foregroundStyle(Color.sign.opacity(0.65)) }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(width: 48, height: Leaves<EmptyView>.high)
        // The same paper as a notebook.
        .background { RoundedRectangle(cornerRadius: 8).fill(Color.card.shadow(.drop(color: .black.opacity(0.16), radius: 5, y: 2))) }
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(homework.due.map { Text($0, format: .dateTime.weekday(.wide).day().month(.wide)) } ?? Text(verbatim: ""))
    }

    private func tap(_ homework: Moodle.Homework) {
        if let there = moodle.notebook(homework, store) { return open(there) }
        guard homework.files.isEmpty else { return bring(homework, homework.files) }
        asking = homework.id
        Task {
            defer { asking = nil }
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

/// The homework side by side. As with the files below, each has its place and goes there as one thing, and none is wider
/// or narrower while the menu moves. If it were laid out beside the menu, every word in it would be put on a pixel by itself.
struct Leaves<Content: View>: View {
    static var high: Double { 62 }
    @ViewBuilder let content: Content
    @Environment(\.room) private var room
    @Environment(\.lead) private var lead
    @Environment(\.home) private var home
    @State private var measured = 0.0

    var body: some View {
        let width = room.map { $0 - 52 } ?? measured, gap = 16.0, line = 18.0
        let wide = min(236, max(60, width)), count = max(1, Int((width + gap + 0.5) / (wide + gap))), step = (width + gap) / Double(count)
        let glide = home?.glide ?? .glide
        ZStack(alignment: .topLeading) {
            if width > 0 {
                Group(subviews: content) { all in
                    let rows = (all.count + count - 1) / count
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(all.enumerated()), id: \.element.id) { index, one in
                            let place = CGSize(width: lead + Double(index % count) * step, height: Double(index / count) * (Self.high + line))
                            one.frame(width: wide, height: Self.high, alignment: .leading).geometryGroup().offset(place).animation(glide, value: place)
                        }
                    }
                    .fixedSize()
                    .frame(height: max(0, Double(rows) * (Self.high + line) - line), alignment: .topLeading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { if room == nil { measured = $0 } }
    }
}

/// The longest of several names that fits as a whole.
private struct Fitting: View {
    let names: [String]
    /// It may take as many lines as there is height for.
    var lines = false

    var body: some View {
        ViewThatFits(in: lines ? .vertical : .horizontal) {
            ForEach(names, id: \.self) { Text(verbatim: $0).lineLimit(lines ? nil : 1) }
            // A single word that is too long gets smaller.
            Text(verbatim: names.last ?? "").lineLimit(1).minimumScaleFactor(0.4)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(names.first ?? "")
    }
}

/// Names from Moodle without what nobody needs to know which course it is, from the longest to the shortest.
enum Short {
    private static let noise = [
        #"[(\[][^)\]]*[)\]]"#,
        #"\b\d+(?:[.\-/]\d+)+\b|\b\d{3,}\b"#,
        #"(?i)(?<!\p{L})(?:סמסטר|סמ|קבוצה|קב|מועד|semester|sem|group|семестр|группа)(?!\p{L})[.'׳’]?\s*(?:(?:\d{1,2}|[אבגק]|[A-D])(?![\p{L}\d])['׳’]?)?"#,
        #"(?<!\p{L})תש[א-ת]?["״”'׳]?[א-ת](?!\p{L})"#,
        #"(?i)\b(?:fall|spring|summer|winter)\b"#,
    ]

    static func course(_ name: String) -> [String] {
        // Numbers of the course, years, semesters and groups. A small number of its own belongs to the name: Calculus 2.
        let text = noise.reduce(name) { $0.replacingOccurrences(of: $1, with: " ", options: .regularExpression) }
        // The same in two languages: the one of the app, if it is there.
        let parts = text.split(separator: /\s*[\/|–—]\s*|\s+-\s+|\s*[:;]\s+/).map { tidy(String($0)) }.filter { $0.contains(where: \.isLetter) }
        let right = Tongue.now == "he"
        guard let first = parts.first(where: { hebrew($0) == right }) ?? parts.first else { return [tidy(name)] }
        return steps(first)
    }

    static func homework(_ name: String) -> [String] { steps(tidy(name)) }

    private static func hebrew(_ text: String) -> Bool { text.contains { ("א"..."ת").contains($0) } }

    private static func tidy(_ text: String) -> String {
        text.replacing(/\s+/, with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.-–—:;|/'׳"))
    }

    /// Shorter and shorter: first it ends where a new thought begins, then after any word. A number at the end stays.
    private static func steps(_ name: String) -> [String] {
        var words = name.split(separator: " ").map(String.init), all = [name]
        guard words.count > 1 else { return all }
        let number = words.last.flatMap { $0.count < 4 && $0.contains(where: \.isNumber) ? $0 : nil }
        if number != nil { words.removeLast() }
        func add(_ some: ArraySlice<String>) {
            var some = some
            while let last = some.last, some.count > 1, small.contains(last.lowercased()) { some.removeLast() }
            let text = tidy((some + (number.map { [$0] } ?? [])).joined(separator: " "))
            if !text.isEmpty, !all.contains(text) { all.append(text) }
        }
        // "Introduction to" says least.
        if let bare = name.firstMatch(of: /^(?i:introduction to|intro to|введение в)\s+(.+)$/)?.1 ?? name.firstMatch(of: /^מבוא ל(.+)$/)?.1 {
            words = bare.split(separator: " ").map(String.init)
            if number != nil, words.count > 1 { words.removeLast() }
            add(words[...])
        }
        for end in stride(from: words.count - 1, to: 0, by: -1) where opens(words[end]) { add(words[..<end]) }
        if all.count < 3 { for end in stride(from: words.count - 1, to: 0, by: -1) { add(words[..<end]) } }
        return all.sorted { $0.count > $1.count }
    }

    private static let small: Set<String> = ["and", "of", "for", "in", "to", "the", "a", "with", "&", "+", "и", "в", "для", "по", "של", "עם", "את", "על", "-"]
    private static func opens(_ word: String) -> Bool {
        small.contains(word.lowercased()) || word.count > 3 && ["ו", "ל", "ב"].contains(word.prefix(1))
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
