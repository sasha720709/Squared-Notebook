import AuthenticationServices
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// What is to be done for the university, on the main page. It is only there while there is something. A tap shows more
/// about it and what can be done with it. Nothing is brought before the user wants it.
struct HomeworkList: View {
    let open: (UUID) -> Void
    @Environment(Store.self) private var store
    @Environment(\.webAuthenticationSession) private var web
    @State private var all = Campus.whole
    @State private var pick: Pick?
    @State private var trouble: String?
    /// The one that Moodle is asked about, which may take seconds.
    @State private var asking: Int?
    /// What opens after the words about what is missing.
    @State private var next: UUID?
    private var moodle: Moodle { .shared }
    @State private var choice: Moodle.Choice?
    /// The one whose window is open, and what didn't work there.
    @State private var shown: Int?
    @State private var problem: String?
    @State private var there = false

    private static let few = 4

    struct Pick: Identifiable {
        let homework: Moodle.Homework
        let files: [Moodle.File]
        var chosen: Set<Moodle.File>
        var id: Int { homework.id }
    }

    var body: some View {
        let todo = moodle.row, older = moodle.older, news = moodle.back.new
        if moodle.signed, !todo.isEmpty || !older.isEmpty || moodle.ended {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Homework").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader).modifier(Along())
                    Spacer()
                    if todo.count > Self.few || !older.isEmpty {
                        // A new grade that isn't on the screen.
                        if !all, news.contains(where: { one in !todo.prefix(Self.few).contains { $0.id == one.id } }) { Circle().fill(Color.sign).frame(width: 7, height: 7).accessibilityLabel("New") }
                        Button(all ? "Show less" : "Show all") { withAnimation(.glide) { all.toggle() } }.font(.subheadline.weight(.medium)).foregroundStyle(Color.sign).buttonStyle(Springy())
                    }
                }
                if moodle.ended {
                    Button { Task { choice = await moodle.signIn(web) } } label: {
                        Text("Sign in to Moodle again").font(.subheadline.weight(.semibold)).foregroundStyle(Color.sign)
                            .padding(.horizontal, 20).frame(minHeight: 44).background(Color.card, in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(Springy()).disabled(moodle.busy).modifier(Along()).modifier(WaysIn(choice: $choice))
                }
                if flagged("nosub") {
                    VStack(alignment: .leading, spacing: 18) { ForEach(all ? todo + older : Array(todo.prefix(Self.few))) { row($0).frame(width: 236) } }
                } else {
                    Leaves(move: { one, place in withAnimation(.glide) { moodle.move(one, at: min(place, moodle.open.count - 1)) } }) {
                        ForEach(all ? todo + older : Array(todo.prefix(Self.few))) { row($0) }
                    }
                }
            }
            .modifier(Outside(on: flagged("outside"), shown: $shown, places: places) { id in moodle.homework(id).map { card($0) } })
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
            .onChange(of: shown) { old, now in
                mutter("shown went from \(old ?? -1) to \(now ?? -1)")
                if !flagged("noproblem") { problem = nil }
                // Not while it is open: it would go to another place.
                if !flagged("quiet"), let old, let one = moodle.homework(old) { withAnimation(flagged("still") ? nil : .glide) { moodle.opened(one) } }
            }
        }
    }

    /// Like a notebook that isn't there yet: a leaf of the calendar with the day it is due, and its name beside it.
    private func row(_ homework: Moodle.Homework) -> some View {
        Button {
            if !Upward.busy { shown = homework.id }
            mutter("pressed \(homework.id), shown is \(shown ?? -1)")
        } label: {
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
        .buttonStyle(Springy())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("homeworks")) } action: { if flagged("outside") { places.all[homework.id] = $0 } }
        .modifier(Mine(on: !flagged("outside"), open: Binding(get: { shown == homework.id }, set: { new in
            mutter("the window says \(new) of \(homework.id), shown was \(shown ?? -1)")
            if !new, shown == homework.id { shown = nil }
        })) { card(homework) })
        .accessibilityActions { Button("Hide") { hide(homework) } }
        .containerValue(\.homework, homework.id)
    }
    @State private var places = Places()

    private func card(_ homework: Moodle.Homework) -> some View {
        HomeworkCard(homework: homework, working: moodle.bringing != nil || asking != nil, finding: asking == homework.id && moodle.checked(homework) != nil, problem: $problem) { look(homework) } bring: { take(homework) } hide: { hide(homework) }
                // A window from in here doesn't get it by itself, and the app would close.
                .environment(store)
                .presentationCompactAdaptation(.popover)
                .onAppear { mutter("the window appears") }.onDisappear { mutter("the window disappears") }
    }

    /// The window goes first, and then what it points at.
    private func hide(_ homework: Moodle.Homework) {
        Task {
            await Bubble.leaves { shown = nil }
            withAnimation(.glide) { moodle.hide(homework) }
        }
    }

    private func leaf(_ homework: Moodle.Homework) -> some View {
        VStack(spacing: 0) {
            if [moodle.bringing, asking].contains(homework.id) { ProgressView() } else if let checked = moodle.checked(homework), !moodle.due(homework), checked.word, !checked.fine {
                // A word such as "not submitted" says how it stands, and gets no tick.
                Text(verbatim: checked.grade).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(3).padding(.horizontal, 3)
            } else if let checked = moodle.checked(homework), !moodle.due(homework) {
                Image(systemName: "checkmark").font(.system(size: checked.grade.isEmpty ? 22 : 11, weight: .bold)).foregroundStyle(checked.grade.isEmpty ? Color.sign : .secondary)
                if !checked.grade.isEmpty { Text(verbatim: checked.grade).font(.system(size: 23, weight: .semibold)).monospacedDigit().foregroundStyle(Color.sign).lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, 3) }
            } else if let due = homework.due {
                Text(due, format: .dateTime.weekday(.abbreviated)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(due, format: .dateTime.day()).font(.system(size: 23, weight: .semibold)).monospacedDigit().foregroundStyle(Color.sign)
            } else { Image(systemName: "pencil.line").font(.system(size: 20)).foregroundStyle(Color.sign.opacity(0.65)) }
        }
        .minimumScaleFactor(0.7)
        .frame(width: 48, height: Leaves<EmptyView>.high)
        // The same paper as a notebook.
        .background { RoundedRectangle(cornerRadius: 8).fill(Color.card.shadow(.drop(color: .black.opacity(0.16), radius: 5, y: 2))) }
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(moodle.checked(homework).map { Text(verbatim: $0.whole) } ?? homework.due.map { Text($0, format: .dateTime.weekday(.wide).day().month(.wide)) } ?? Text(verbatim: ""))
    }

    /// Opens its notebook, or makes one.
    private func take(_ homework: Moodle.Homework) {
        if let said = moodle.checked(homework), !said.handed.isEmpty || !said.back.isEmpty && !said.missed { return look(homework, comments: false) }
        if let there = moodle.notebook(homework, store) { return go(there) }
        guard homework.files.isEmpty else { return bring(homework, homework.files) }
        (asking, problem) = (homework.id, nil)
        Task {
            defer { asking = nil }
            do {
                let near = try await moodle.beside(homework)
                guard !near.all.isEmpty else { return bring(homework, []) }
                // The window has to be gone before the next one comes.
                await Bubble.leaves { shown = nil }
                pick = Pick(homework: homework, files: near.all, chosen: near.likely)
            } catch { tell(error, homework) }
        }
    }

    /// What the teacher said about it, where it belongs.
    private func look(_ homework: Moodle.Homework, comments: Bool = true) {
        guard asking == nil else { return }
        (asking, problem) = (homework.id, nil)
        Task {
            defer { asking = nil }
            do {
                let book = try await moodle.review(homework, store, comments: comments)
                if let book { go(book) } else { shown = nil }
            } catch { tell(error, homework) }
        }
    }

    private func go(_ book: UUID) {
        shown = nil
        open(book)
    }

    private func tell(_ error: Error, _ homework: Moodle.Homework) {
        if error is CancellationError { return }
        if shown == homework.id { problem = error.localizedDescription } else { trouble = error.localizedDescription }
    }

    private func bring(_ homework: Moodle.Homework, _ files: [Moodle.File]) {
        Task {
            do {
                let (book, made) = try await moodle.bring(homework, files, store)
                guard !made.lost.isEmpty else { return go(book) }
                // The window has to be gone before the next one comes.
                await Bubble.leaves { shown = nil }
                next = book
                trouble = String(localized: "“\(made.lost.joined(separator: ", "))” couldn't be brought from Moodle. The rest is here.")
            } catch { tell(error, homework) }
        }
    }
}

/// The window of a homework: when it is due or what the teacher said, and what can be done with it.
struct HomeworkCard: View {
    let homework: Moodle.Homework
    /// Something is on its way, and whether it is the places of the comments.
    let working: Bool
    let finding: Bool
    @Binding var problem: String?
    let look: () -> Void
    let bring: () -> Void
    let hide: () -> Void
    @Environment(Store.self) private var store
    @State private var inspecting = false
    /// Moodle couldn't be asked.
    @State private var unsure = false
    @Environment(\.openURL) private var visit
    private var moodle: Moodle { .shared }

    var body: some View {
        let said = moodle.due(homework) ? nil : moodle.checked(homework), here = moodle.notebook(homework, store) != nil
        let sees = said.map { $0.says && !$0.laid && !inspecting && (here || !$0.handed.isEmpty || !$0.back.isEmpty) } ?? false
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                if let course = moodle.course(homework.course) { Text(verbatim: Short.course(course.name)[0]).font(.subheadline).foregroundStyle(.secondary) }
                Text(verbatim: homework.name).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            }
            if let said { checked(said) } else { todo }
            if let problem { Text(verbatim: problem).font(.subheadline).foregroundStyle(.red) }
            VStack(spacing: 10) {
                if sees, let said {
                    button(Text(finding ? "Finding it on your pages…" : said.fine ? "See the comments" : "See what went wrong"), look)
                    button(Text(here ? "Open notebook" : "Open as notebook"), first: false, bring)
                } else { button(Text(here ? "Open notebook" : "Open as notebook"), bring) }
                if said != nil, let page = moodle.page(homework) {
                    HStack(spacing: 10) {
                        quiet(Text("Open in Moodle")) { visit(page) }
                        quiet(Text("Hide"), hide)
                    }
                } else { button(Text("Hide"), first: false, hide) }
            }
            .disabled(working).opacity(working && !finding ? 0.4 : 1)
            .overlay { if working, !finding { ProgressView() } }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 300, alignment: .leading)
        .asRead()
        .task {
            guard let said else { return }
            // What is there already needn't wait.
            inspecting = said.words.isEmpty && !said.laid && said.clean == nil
            // What can't be found out now is asked again with the button.
            do { try await moodle.inspect(homework) } catch {
                // The window was closed.
                guard !Task.isCancelled else { return }
                if inspecting { problem = error.localizedDescription }
                unsure = true
            }
            inspecting = false
        }
    }

    private func quiet(_ text: Text, _ does: @escaping () -> Void) -> some View {
        Button(action: does) { text.font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 32).contentShape(Rectangle()) }.buttonStyle(Springy())
    }

    private func button(_ text: Text, first: Bool = true, _ does: @escaping () -> Void) -> some View {
        Button(action: does) {
            text.font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(first ? Color.card : .primary)
                .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 44)
                .background(first ? Color.filled : Color.primary.opacity(0.07), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(Springy())
    }

    @ViewBuilder private var todo: some View {
        if let due = homework.due {
            VStack(alignment: .leading, spacing: 2) {
                Text(due, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute())
                Text(due, format: .relative(presentation: .named)).foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
        if !homework.files.isEmpty {
            VStack(alignment: .leading, spacing: 4) { ForEach(homework.files.prefix(6)) { Text(verbatim: $0.name) } }.font(.subheadline).foregroundStyle(.secondary)
        } else if !homework.words.isEmpty { long(homework.words).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func checked(_ said: Moodle.Checked) -> some View {
        if said.word { Text(verbatim: said.whole).font(.title3.weight(.semibold)).foregroundStyle(said.fine ? Color.sign : .secondary) } else if !said.grade.isEmpty {
            let parts = said.grade.split(separator: "/"), most = parts.count > 1 ? String(parts[1]) : said.whole.contains("/") ? "100" : nil
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: String(parts.first ?? "")).font(.system(size: 34, weight: .semibold)).foregroundStyle(Color.sign)
                if let most { Text(verbatim: "/ " + most).font(.headline).foregroundStyle(.secondary) }
            }
            .monospacedDigit().environment(\.layoutDirection, .leftToRight).accessibilityElement(children: .combine)
        } else { Image(systemName: "checkmark").font(.title2.weight(.semibold)).foregroundStyle(Color.sign) }
        if !said.words.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "graduationcap").accessibilityLabel("Your teacher")
                long(said.words)
            }
            .font(.subheadline)
        } else if inspecting { Text("Looking for comments…").font(.subheadline).foregroundStyle(.secondary) } else if !said.says, !said.missed, !unsure { Text(said.fine ? "No comments" : "No comments came from Moodle").font(.subheadline).foregroundStyle(.secondary) }
    }

    /// A lot of text can be scrolled.
    private func long(_ text: String) -> some View {
        ViewThatFits(in: .vertical) {
            Text(verbatim: text).frame(maxWidth: .infinity, alignment: .leading)
            ScrollView { Text(verbatim: text).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .font(.subheadline).frame(maxHeight: 180)
    }
}

/// The homework side by side. As with the files below, each has its place and goes there as one thing, and none is wider
/// or narrower while the menu moves. If it were laid out beside the menu, every word in it would be put on a pixel by itself.
struct Leaves<Content: View>: View {
    static var high: Double { 62 }
    /// One is carried to another place, counted from 0.
    let move: (Int, Int) -> Void
    /// One was held, and let go where it was.
    var still: (Int) -> Void = { _ in }
    @ViewBuilder let content: Content
    /// The one under the finger: where it was when that took it, how far it has come since, and the place it has now.
    @State private var held: (id: Int, from: CGSize, way: CGSize, goal: Int)?
    /// It lies over the others until it is in its place.
    @State private var top: Int?
    @Environment(\.layoutDirection) private var reads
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
                    let rows = (all.count + count - 1) / count, ids = all.map(\.containerValues.homework)
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(all.enumerated()), id: \.element.id) { index, one in
                            let place = CGSize(width: lead + Double(index % count) * step, height: Double(index / count) * (Self.high + line))
                            let id = ids[index], mine = held?.id == id, spot = mine ? held.map { CGSize(width: $0.from.width + $0.way.width, height: $0.from.height + $0.way.height) } ?? place : place
                            one.frame(width: wide, height: Self.high, alignment: .leading).grouped(!flagged("nogroup"))
                                .background { if !flagged("nolift") { Lift { state, way in
                                    switch state {
                                    case .began:
                                        Upward.busy = true
                                        top = id
                                        withAnimation(.spring(duration: 0.25)) { held = (id, place, .zero, index) }
                                    case .changed:
                                        guard let from = held?.from, held?.id == id else { return }
                                        let way = CGSize(width: reads == .rightToLeft ? -way.width : way.width, height: way.height)
                                        held?.way = way
                                        // The place that it is nearest to.
                                        let column = min(max(Int(((from.width + way.width - lead) / step).rounded()), 0), count - 1), row = min(max(Int(((from.height + way.height) / (Self.high + line)).rounded()), 0), rows - 1)
                                        let goal = min(row * count + column, ids.count - 1)
                                        // The finger may be faster than what is drawn: only a new place counts, and only once.
                                        guard held?.goal != goal else { return }
                                        held?.goal = goal
                                        move(id, goal)
                                    case .ended, .cancelled, .failed:
                                        guard held?.id == id else { return }
                                        let far = hypot(held?.way.width ?? 0, held?.way.height ?? 0)
                                        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { held = nil }
                                        if state == .ended, far < 8 { still(id) }
                                        Task {
                                            // Its button hears of the same finger.
                                            try? await Task.sleep(for: .seconds(0.1))
                                            Upward.busy = false
                                        }
                                    default: break
                                    }
                                } } }
                                // Words that it passes over are not read through its own.
                                .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.desk).shadow(color: .black.opacity(0.18), radius: 10, y: 4).padding(-8).opacity(mine ? 1 : 0) }
                                .scaleEffect(mine ? 1.07 : 1)
                                .offset(spot).gliding(mine ? nil : glide, !flagged("noanim"), place)
                                .zIndex(top == id ? 1 : 0)
                                .onDisappear { if held?.id == id { (held, Upward.busy) = (nil, false) } }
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
struct Fitting: View {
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
@MainActor enum Short {
    /// A list asks for all of its names whenever it is made anew, also when the menu begins to move.
    private static var known: [String: [String]] = [:]

    static func course(_ name: String) -> [String] { once("course " + name) { parted(name) } }
    static func homework(_ name: String) -> [String] { once("homework " + name) { steps(tidy(name)) } }

    private static func once(_ key: String, _ make: () -> [String]) -> [String] {
        if let there = known[key] { return there }
        let new = make()
        known[key] = new
        return new
    }

    private static let noise = [
        #"[(\[][^)\]]*[)\]]"#,
        #"\b\d+(?:[.\-/]\d+)+\b|\b\d{3,}\b"#,
        #"(?i)(?<!\p{L})(?:סמסטר|סמ|קבוצה|קב|מועד|semester|sem|group|семестр|группа)(?!\p{L})[.'׳’]?\s*(?:(?:\d{1,2}|[אבגק]|[A-D])(?![\p{L}\d])['׳’]?)?"#,
        #"(?<!\p{L})תש[א-ת]?["״”'׳]?[א-ת](?!\p{L})"#,
        #"(?i)\b(?:fall|spring|summer|winter)\b"#,
    ]

    private static func parted(_ name: String) -> [String] {
        // Numbers of the course, years, semesters and groups. A small number of its own belongs to the name: Calculus 2.
        let text = noise.reduce(name) { $0.replacingOccurrences(of: $1, with: " ", options: .regularExpression) }
        // The same in two languages: the one of the app, if it is there.
        let parts = text.split(separator: /\s*[\/|–—]\s*|\s+-\s+|\s*[:;]\s+/).map { tidy(String($0)) }.filter { $0.contains(where: \.isLetter) }
        let right = Tongue.now == "he"
        guard let first = parts.first(where: { hebrew($0) == right }) ?? parts.first else { return [tidy(name)] }
        return steps(first)
    }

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

extension ContainerValues {
    @Entry var homework = 0
}

/// A finger or the Pencil that rests on something for a moment takes it along. The system's own dragging would only
/// show a picture of it, and leave the thing itself where it is.
private struct Lift: UIViewRepresentable {
    /// How far it is from where it was taken.
    let does: (UIGestureRecognizer.State, CGSize) -> Void

    func makeUIView(context: Context) -> Spot { Spot() }
    func updateUIView(_ spot: Spot, context: Context) { spot.does = does }
    static func dismantleUIView(_ spot: Spot, coordinator: ()) { spot.hold.view?.removeGestureRecognizer(spot.hold) }

    /// Where the thing is. The gesture itself is on the window, as with the round button: see `Fingertip`.
    final class Spot: UIView {
        let hold = Hold()
        var does: ((UIGestureRecognizer.State, CGSize) -> Void)?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            hold.spot = self
            hold.addTarget(self, action: #selector(heard))
        }
        required init?(coder: NSCoder) { nil }

        @objc private func heard() { does?(hold.state, hold.way) }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, hold.view !== window else { return }
            window.addGestureRecognizer(hold)
        }

        /// Whether a finger there is on it, and not on something that lies over it.
        func has(_ touch: UITouch) -> Bool {
            guard window != nil, bounds.contains(touch.location(in: self)), let under = touch.view, isDescendant(of: under) else { return false }
            // The header lies over what was scrolled up.
            var view = superview
            while let one = view, !(one is UIScrollView) { view = one.superview }
            guard let list = view as? UIScrollView else { return true }
            return touch.location(in: list).y - list.bounds.minY > list.adjustedContentInset.top
        }
    }

    /// One finger that stays where it came down, and from then on goes where it likes.
    final class Hold: UIGestureRecognizer {
        weak var spot: Spot?
        private var touch: UITouch?, from = CGPoint.zero, wait: Task<Void, Never>?
        private(set) var way = CGSize.zero

        init() { super.init(target: nil, action: nil) }

        private var taken: Bool { state == .began || state == .changed }
        /// Before, it may turn out to be a swipe. Afterwards nothing takes the finger away, and nothing scrolls with it or is tapped.
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { !taken && other is UIPanGestureRecognizer }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { true }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for new in touches {
                guard touch == nil, state == .possible, let spot, spot.has(new) else {
                    ignore(new, for: event)
                    continue
                }
                (touch, from, way) = (new, new.location(in: nil), .zero)
                wait = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(0.28))
                    guard !Task.isCancelled, let self, self.touch != nil, state == .possible else { return }
                    state = .began
                }
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            let now = touch.location(in: nil)
            if taken {
                way = CGSize(width: now.x - from.x, height: now.y - from.y)
                state = .changed
            } else if hypot(now.x - from.x, now.y - from.y) > 10 { state = .failed }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { leave(touches, .ended) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { leave(touches, .cancelled) }
        private func leave(_ touches: Set<UITouch>, _ how: UIGestureRecognizer.State) {
            guard let touch, touches.contains(touch) else { return }
            state = taken ? how : .failed
        }

        override func reset() {
            super.reset()
            wait?.cancel()
            (touch, wait) = (nil, nil)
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
    @State private var choice: Moodle.Choice?
    @State private var words = ""
    private var moodle: Moodle { .shared }

    var body: some View {
        Sheeted {
            if moodle.signed {
                Section {
                    LabeledContent("University") { Text(verbatim: moodle.school.name) }
                    if moodle.ended { row(moodle.school, Text("Sign in to Moodle again").foregroundStyle(Color.sign)) } else {
                        LabeledContent("Account") { Text(verbatim: moodle.person ?? "") }
                        if moodle.hides { Button("Show hidden homework") { moodle.showAll() }.foregroundStyle(Color.sign) }
                    }
                    trouble
                } footer: { about }
                Section { Button("Sign out", role: .destructive) { moodle.signOut() } }
            } else {
                Section {
                    TextField("University or Moodle address", text: $words)
                        .autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.go)
                        .onSubmit { if found.count == 1, let one = found.first { enter(one) } }
                    trouble
                } footer: { about }
                Section {
                    ForEach(found) { one in row(one, Text(verbatim: one.name.isEmpty ? one.host : one.name).foregroundStyle(Color.primary)) }
                    if found.isEmpty { Text("Not here? Type the address of its Moodle.").foregroundStyle(.secondary) }
                }
            }
        }
        .modifier(WaysIn(choice: $choice))
        .navigationTitle(Text(verbatim: "Moodle")).navigationBarTitleDisplayMode(.inline)
    }

    private var found: [School] { School.found(words) }
    private var about: some View { Text("New homework appears on the main page. The app only reads, and your sign-in stays on this iPad.") }
    @ViewBuilder private var trouble: some View { if let trouble = moodle.trouble { Text(verbatim: trouble).foregroundStyle(.red) } }

    private func enter(_ school: School) { Task { choice = await moodle.signIn(web, school) } }

    private func row(_ school: School, _ name: some View) -> some View {
        Button { enter(school) } label: {
            HStack {
                name
                Spacer()
                if moodle.asking?.id == school.id { ProgressView() } else { Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
            }
            // Otherwise the arrow would be a pale blue in Classic.
            .foregroundStyle(Color.primary)
        }
        .disabled(moodle.busy)
    }
}

/// Where a university has several ways in: which one, and the name and password where Moodle has no page for them.
private struct WaysIn: ViewModifier {
    @Binding var choice: Moodle.Choice?
    @Environment(\.webAuthenticationSession) private var web
    @State private var typing: Moodle.Choice?
    @State private var name = ""
    @State private var password = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: choice?.school.id) {
                // Nothing to choose from.
                if let only = choice, only.doors.count == 1 { (choice, typing) = (nil, only) }
            }
            .alert(Text(verbatim: choice?.school.name ?? ""), isPresented: Binding(get: { (choice?.doors.count ?? 0) > 1 }, set: { if !$0 { choice = nil } }), presenting: choice) { one in
                ForEach(one.doors) { door in
                    Button { take(one, door) } label: { if let name = door.name, !name.isEmpty { Text(verbatim: name) } else if door.ways == nil { Text("Username and password") } else { Text("Sign in") } }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert(Text(verbatim: typing?.school.name ?? ""), isPresented: Binding(get: { typing != nil }, set: { if !$0 { typing = nil } }), presenting: typing) { one in
                TextField("Username", text: $name).textContentType(.username).autocorrectionDisabled().textInputAutocapitalization(.never)
                SecureField("Password", text: $password).textContentType(.password)
                Button("Sign in") {
                    let word = password
                    password = ""
                    Task { await Moodle.shared.enter(one, name, word) }
                }
                Button("Cancel", role: .cancel) { password = "" }
            }
    }

    private func take(_ one: Moodle.Choice, _ door: Moodle.Door) {
        Task {
            if door.ways != nil { return await Moodle.shared.enter(one, door, web) }
            // The first question has to be gone before the next can come.
            try? await Task.sleep(for: .seconds(0.6))
            typing = one
        }
    }
}

@MainActor final class Places { var all: [Int: CGRect] = [:] }

/// The window of a row, on the row itself.
private struct Mine<Inside: View>: ViewModifier {
    let on: Bool
    let open: Binding<Bool>
    @ViewBuilder let inside: () -> Inside
    func body(content: Content) -> some View { if on { content.bubble(open, inside: inside) } else { content } }
}

/// The window of any row, on all of them together.
private struct Outside<Inside: View>: ViewModifier {
    let on: Bool
    @Binding var shown: Int?
    let places: Places
    let inside: (Int) -> Inside?
    @State private var last = 0
    func body(content: Content) -> some View {
        if on {
            content.coordinateSpace(.named("homeworks"))
                .overlay(alignment: .topLeading) {
                    let place = places.all[shown ?? last] ?? .zero
                    Color.clear.frame(width: place.width, height: place.height)
                        .bubble(Binding { shown != nil } set: { if !$0 { shown = nil } }) { inside(shown ?? last) }
                        .offset(x: place.minX, y: place.minY).allowsHitTesting(false)
                }
                .onChange(of: shown) { if let shown { last = shown } }
        } else { content }
    }
}
