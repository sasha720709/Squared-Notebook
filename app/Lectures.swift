import PDFKit
import SwiftUI

/// New slides in the user's courses. They appear on the main page by themselves, are brought before anybody asks, and
/// leave the page once they are opened: then they are a notebook in the folder of their course.
extension Moodle {
    struct Lecture: Codable, Hashable, Identifiable {
        /// Its place in the course.
        let module: Int
        let course: Int
        let name: String
        var file: File
        let came: Date
        /// It stays the same when the lecturer puts the file there once more.
        var key: String { "\(module)/\(file.name)" }
        var id: Int { Int(Hash.short(key), radix: 16) ?? module }
    }

    private enum Hash {
        static func short(_ text: String) -> String { String(File(name: "", link: text).tag.dropFirst()) }
    }

    /// The newest first, unless the user has put them in another order. After two weeks nobody is waiting for them any more.
    var lectures: [Lecture] { (kept.lectures ?? []).filter { $0.came > .now.addingTimeInterval(-14 * 86_400) } }

    func hide(_ lecture: Lecture) { kept.lectures?.removeAll { $0.key == lecture.key } }

    func move(lecture id: Int, at to: Int) {
        var now = lectures
        guard let from = now.firstIndex(where: { $0.id == id }), now.indices.contains(to), from != to else { return }
        now.insert(now.remove(at: from), at: to)
        kept.lectures = now
    }

    /// Whoever brought them, the user or the AI.
    func opened(_ files: [File]) {
        guard let all = kept.lectures, all.contains(where: { files.contains($0.file) }) else { return }
        kept.lectures = all.filter { !files.contains($0.file) }
    }

    /// Makes a notebook of it.
    func bring(_ lecture: Lecture, _ store: Store) async throws -> UUID {
        guard let book = try await make(lecture.name, [lecture.file], course: lecture.course, store).notebook else { throw CancellationError() }
        return book
    }

    /// What is in the courses of now that wasn't there the last time.
    func lookForLectures() async {
        var there: [Int: [(lecture: Lecture, changed: Date)]] = [:]
        // All at once: whoever pulled the page down waits for it, and so does the AI.
        await withTaskGroup(of: (Int, [(lecture: Lecture, changed: Date)]?).self) { [root = school.root] group in
            for course in current.prefix(15).map(\.id) {
                group.addTask { @MainActor in (course, try? await self.ask("core_course_get_contents", [("courseid", String(course))]) { try Self.slides($0, course, root) }) }
            }
            // One that doesn't answer is asked again the next time.
            for await (course, all) in group { there[course] = all }
        }
        guard signed else { return }
        var new = kept.lectures ?? [], met = kept.met ?? [:]
        for (course, all) in there {
            let now = Dictionary(all.map { ($0.lecture.key, $0.lecture) }) { one, _ in one }
            // What the lecturer took away goes, and what was put there once more is the newest.
            new = new.compactMap { one in
                guard one.course == course else { return one }
                guard let same = now[one.key] else { return nil }
                var one = one
                one.file = same.file
                return one
            }
            // In a course that the app sees for the first time, only what came in the last days is new.
            let since = Date.now.addingTimeInterval(-4 * 86_400)
            let fresh = all.filter { one in met[course].map { !$0.contains(one.lecture.key) } ?? (one.changed > since) }.map(\.lecture)
            new = fresh.reversed().filter { one in !new.contains { $0.key == one.key } } + new
            met[course] = (met[course] ?? []).union(now.keys)
        }
        new.removeAll { $0.came < .now.addingTimeInterval(-14 * 86_400) }
        if new != kept.lectures ?? [] || met != kept.met { (kept.lectures, kept.met) = (new, met) }
        // That may take a while, and nothing has to wait for it.
        Task { await Larder.shared.bring(self) }
    }

    @Sendable nonisolated private static func slides(_ data: Data, _ course: Int, _ root: String) throws -> [(lecture: Lecture, changed: Date)] {
        try JSONDecoder().decode([Section].self, from: data).flatMap { part in
            part.modules.filter { ["resource", "folder"].contains($0.modname) }.flatMap { one in
                let title = plain(one.name), part = plain(part.name)
                return (one.contents ?? []).filter { $0.type == "file" }.compactMap { thing -> (Lecture, Date)? in
                    guard let file = files([thing], title, root).first, taught(title, file.name, part) else { return nil }
                    // The name of a folder says nothing about what is in it.
                    let name = one.modname == "folder" ? (file.name as NSString).deletingPathExtension.replacingOccurrences(of: "_", with: " ") : title
                    return (Lecture(module: one.id, course: course, name: name, file: file, came: .now), date(thing.timemodified) ?? .distantPast)
                }
            }
        }
    }

    /// Whether it is something to write on in class. Homework has its own place, and nobody waits for solutions or the syllabus.
    nonisolated static func taught(_ title: String, _ file: String, _ part: String) -> Bool {
        let url = URL(filePath: "/" + file)
        if Papers.slides(url) { return true }
        guard url.pathExtension.lowercased() == "pdf" else { return false }
        let name = title + " " + file
        func has(_ what: String, _ text: String) -> Bool { text.range(of: what, options: [.regularExpression, .caseInsensitive]) != nil }
        let lecture = #"(?<!\p{L})(lectures?|lec|slides?|presentations?)(?!\p{L})|הרצא|מצגת|лекци|презентаци|محاضر"#
        let other = #"(?<!\p{L})(homeworks?|hw|assignments?|exercises?|ex|problem ?sets?|solutions?|sol|syllabus|exams?|midterm|quiz(zes)?|grades?)(?!\p{L})|עבוד(ה|ת|ות) *(בית|\d)|מטל(ה|ת|ות)|תרגיל|שיעורי בית|פתרו|סילבוס|מבחן|בחינה|בוחן|ציוני|מועד|домашн|задани|решени|экзамен|контрольн|силлабус|واجب|امتحان"#
        return has(lecture, name) || !has(other, name) && (has(lecture, part) || !has(other, part))
    }
}

/// A small picture of the first slide of each, and the files of the newest, so that they open at once. Large ones come only
/// on a network that costs nothing.
@MainActor @Observable
final class Larder {
    static let shared = Larder()
    private(set) var pictures: [String: UIImage] = [:]
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var again = false
    /// What didn't come is tried again after a while, and what has no picture isn't brought once more.
    @ObservationIgnored private var later: [String: Date] = [:]
    private static let folder = URL.cachesDirectory.appending(path: "Lectures")
    private static let most = 4, kept = 40_000_000, size = 150_000_000

    private func spot(_ file: Moodle.File) -> URL { Self.folder.appending(path: file.tag).appending(path: Moodle.safe(file.name)) }
    private func picture(_ file: Moodle.File) -> URL { Self.folder.appending(path: file.tag + ".png") }

    /// What is here already, for whoever wants to take it away.
    func copy(_ file: Moodle.File) -> URL? {
        let there = spot(file), folder = URL.temporaryDirectory.appending(path: "Moodle").appending(path: UUID().uuidString), goal = folder.appending(path: there.lastPathComponent)
        guard FileManager.default.fileExists(atPath: there.path), (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil, (try? FileManager.default.copyItem(at: there, to: goal)) != nil else { return nil }
        return goal
    }

    /// Pictures from the last time.
    func recall(_ lectures: [Moodle.Lecture]) async {
        for one in lectures where pictures[one.file.tag] == nil {
            let file = picture(one.file)
            if let image = await Task.detached(operation: { UIImage(contentsOfFile: file.path)?.preparingForDisplay() }).value { pictures[one.file.tag] = image }
        }
    }

    func bring(_ moodle: Moodle) async {
        guard !busy else { return again = true }
        busy = true
        defer { busy = false }
        repeat {
            again = false
            await bringAll(moodle)
        } while again
    }

    private func bringAll(_ moodle: Moodle) async {
        let all = moodle.lectures, tags = Set(all.map(\.file.tag)), files = FileManager.default
        // What was opened or hidden isn't needed here any more.
        for old in (try? files.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [] where !tags.contains(old.deletingPathExtension().lastPathComponent) { try? files.removeItem(at: old) }
        pictures = pictures.filter { tags.contains($0.key) }
        await recall(all)
        var wanted = all.enumerated().filter { _, one in pictures[one.file.tag] == nil && (one.file.size ?? 0) < Self.size && (later[one.file.tag] ?? .distantPast) < .now }.makeIterator()
        // Three at a time, so that a large one doesn't hold up the others.
        await withTaskGroup(of: Void.self) { group in
            func next() { if let (place, one) = wanted.next() { group.addTask { await self.bring(one, moodle, keeps: place < Self.most) } } }
            for _ in 0..<3 { next() }
            while await group.next() != nil { next() }
        }
    }

    private func bring(_ one: Moodle.Lecture, _ moodle: Moodle, keeps: Bool) async {
        let tag = one.file.tag, files = FileManager.default
        func wanted() -> Bool { moodle.signed && moodle.lectures.contains { $0.file.tag == tag } }
        guard wanted() else { return }
        guard let came = try? await moodle.load(one.file, ahead: true) else { return later[tag] = .now.addingTimeInterval(300) }
        defer { try? files.removeItem(at: came.deletingLastPathComponent()) }
        guard wanted() else { return }
        let goal = spot(one.file), shot = picture(one.file)
        try? files.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if keeps, (try? came.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 < Self.kept, !files.fileExists(atPath: goal.path) {
            try? files.createDirectory(at: goal.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? files.copyItem(at: came, to: goal)
        }
        guard let image = await Studio.make({ Self.first(came) }) else { return later[tag] = .distantFuture }
        guard wanted() else { return }
        try? image.pngData()?.write(to: shot)
        pictures[tag] = image
    }

    /// Only the first slide is drawn, however many there are.
    nonisolated private static func first(_ url: URL) -> UIImage? {
        var paper: PDFDocument?
        if Papers.slides(url) {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
            paper = (try? Slides.pdf(data, most: 1)).flatMap { PDFDocument(data: $0) }
        } else { paper = PDFDocument(url: url) }
        guard let paper, !paper.isLocked || paper.unlock(withPassword: ""), let page = paper.page(at: 0) else { return nil }
        return page.thumbnail(of: CGSize(width: 256, height: 256), for: .cropBox)
    }

    func forget() {
        (pictures, later) = ([:], [:])
        try? FileManager.default.removeItem(at: Self.folder)
    }
}

/// On the main page, and only there while there is something new.
struct LectureList: View, Equatable {
    let open: (UUID) -> Void
    /// As with the homework.
    nonisolated static func == (one: LectureList, other: LectureList) -> Bool { true }
    @Environment(Store.self) private var store
    @State private var all = false
    @State private var bringing: Int?
    @State private var told: Int?
    @State private var trouble: String?
    private var moodle: Moodle { .shared }
    private static let few = 4

    var body: some View {
        let new = moodle.lectures
        if moodle.signed, !new.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("New slides").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader).modifier(Along())
                    Spacer()
                    if new.count > Self.few {
                        Button(all ? "Show less" : "Show all") { withAnimation(.glide) { all.toggle() } }.font(.subheadline.weight(.medium)).foregroundStyle(Color.sign).buttonStyle(Springy())
                    }
                }
                Leaves(move: { one, place in withAnimation(.glide) { moodle.move(lecture: one, at: place) } }, still: { told = $0 }) {
                    ForEach(all ? new : Array(new.prefix(Self.few))) { row($0) }
                }
            }
            .task(id: new.map(\.file.tag)) {
                // It goes on when a notebook is opened meanwhile.
                Task { await Larder.shared.bring(moodle) }
            }
            .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} } message: { Text(trouble ?? "") }
        }
    }

    private func row(_ lecture: Moodle.Lecture) -> some View {
        Button { tap(lecture) } label: {
            HStack(spacing: 14) {
                sheet(lecture)
                VStack(alignment: .leading, spacing: 3) {
                    Fitting(names: Short.homework(lecture.name), lines: true).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    if let course = moodle.course(lecture.course) {
                        Fitting(names: Short.course(course.name)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(height: Leaves<EmptyView>.high)
            .contentShape(Rectangle())
        }
        .buttonStyle(Springy()).disabled(bringing != nil)
        .confirmationDialog(Text(verbatim: lecture.name), isPresented: Binding(get: { told == lecture.id }, set: { if !$0, told == lecture.id { told = nil } }), titleVisibility: .visible) {
            hide(lecture)
        } message: { Text(verbatim: moodle.course(lecture.course)?.name ?? "") }
        .accessibilityActions { hide(lecture) }
        .containerValue(\.homework, lecture.id)
    }

    private func hide(_ lecture: Moodle.Lecture) -> some View { Button("Hide") { withAnimation(.glide) { moodle.hide(lecture) } } }

    /// Its first slide.
    private func sheet(_ lecture: Moodle.Lecture) -> some View {
        let picture = Larder.shared.pictures[lecture.file.tag], shape = RoundedRectangle(cornerRadius: 6)
        return ZStack {
            if let picture { Image(uiImage: picture).resizable().scaledToFit() } else {
                // An empty slide, until the real one is here.
                shape.fill(Color.card).frame(width: 64, height: 48).overlay {
                    VStack(spacing: 5) {
                        Capsule().frame(width: 34, height: 4)
                        Capsule().frame(width: 22, height: 3)
                    }
                    .foregroundStyle(.primary.opacity(0.12))
                }
            }
            if bringing == lecture.id { ProgressView().padding(6).background(Color.card, in: Circle()) }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
        .background { shape.fill(Color.card.shadow(.drop(color: .black.opacity(0.16), radius: 5, y: 2))) }
        .frame(width: 64, height: Leaves<EmptyView>.high)
        .accessibilityHidden(true)
    }

    private func tap(_ lecture: Moodle.Lecture) {
        guard !Upward.busy, bringing == nil else { return }
        bringing = lecture.id
        Task {
            defer { bringing = nil }
            do { open(try await moodle.bring(lecture, store)) } catch is CancellationError {} catch { trouble = error.localizedDescription }
        }
    }
}
