import PencilKit
import UIKit

/// Types pages in LaTeX. It takes its time: each page is looked at from close by, always by
/// Claude's most careful model, and what was typed in Hebrew or Russian is compared with the
/// pages once more.
@MainActor
struct Typist {
    let notebook: Notebook
    let pages: [UUID]
    /// What the user asked for.
    let wishes: String
    /// What the pages are about: names and terms help to read them.
    let hints: String
    let progress: (String) -> Void

    /// What helps to read the pages: the course, its instructions, and the terms on the pages.
    static func hints(_ notebook: Notebook, _ store: Store, _ reading: Reading) -> String {
        var hints = store.path(notebook.folder).map(\.name) + [notebook.name]
        hints += (reading.texts[notebook.id] ?? [:]).values.map(\.about).filter { !$0.isEmpty }.sorted()
        hints += store.path(notebook.folder).compactMap(\.course).map { String($0.prefix(4000)) }
        return hints.joined(separator: "\n")
    }

    private static let rules = #"""
    You type a student's pages in LaTeX, from pictures. Each page comes as two pictures, its upper and its lower half. The halves overlap by a few lines: type those once.
    - Copy what is written by hand, also when the page was imported from another app and the handwriting is part of the picture: same content, order and language. Do not solve, correct, complete, translate or comment.
    - Typeset text beside handwriting, as on an exercise sheet, is context: leave it out. On a page without any handwriting, copy it.
    - Leave out what is crossed out. Follow arrows and insertions to where they belong.
    - On pages written by hand, write only words, maths, tables and code. Leave out every drawing, graph, diagram, doodle and stray mark in silence: no description, no placeholder, no mention of it. Only where the student's instructions want the drawings too, or on a printed page without any handwriting, draw them as it says below, with the shapes, colours and places of the original.
    - A printed page without any handwriting keeps its look: headings, numbering, lines at the top and the foot, tables with their coloured cells.
    - When a word is hard to read, work it out from its letters and the context and write your best reading. Never write a note, bracket or question mark about how sure you are, and never say that something is unclear.
    - Text as text, maths as maths: $...$ inside a sentence, \[...\] on its own line, align* for a chain of steps lined up at the relation sign.
    - Keep the structure: \section*{} for a heading, enumerate or itemize for lists and numbered parts, and theorem, lemma, definition, claim, proposition, corollary, example, remark, exercise, solution or proof where the notes mark one. \newpage starts a new page. If a page begins in the middle of a sentence, just go on with it.
    - Code goes in lstlisting.
    - Hebrew handwriting uses cursive letters, whose shapes differ from printed ones, and runs from right to left; Russian handwriting is cursive too. Read such a word letter by letter first. Then check that your reading has as many letters as are written, that each one fits its shape, and that the word makes sense in the sentence. Never replace a word with a different one that only sounds plausible.
    Reply with only the LaTeX body: no preamble, no title page, no \begin{document}, no code fence, no remarks. In a tabular the columns come in the order in which they stand from left to right. If there is nothing to type, reply with a single %.
    """#

    private static let check = """
    Now check your LaTeX against the pictures. Go through it line by line, word by word and symbol by symbol, and compare it with what is written there. Look above all at the Hebrew and Russian words: go through the letters that you see in each, and correct every word whose letters don't match, even if it made sense. Look for lines, words, signs and indices that are missing, wrong or typed twice. Don't improve what the student wrote, and keep to the student's own instructions.
    Then reply with the whole corrected LaTeX body and nothing else.
    """

    private var system: String {
        var all = Self.rules + "\n\nHow to write it:\n" + Typeset.skills
        if !hints.isEmpty { all += "\n\nWhat the pages are about, which helps to read them:\n" + hints }
        let wishes = wishes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !wishes.isEmpty { all += "\n\nThe student's own instructions, which override the ones above:\n" + wishes }
        return all
    }

    /// How far it is, in words, for each of the pieces that are typed at once.
    private final class Words {
        var typed: [Int: Int] = [:]
        var checked: [Int: Int] = [:]
    }

    func type() async throws -> String {
        // Two pages at a time, three times at once.
        let parts = stride(from: 0, to: pages.count, by: 2).map { Array(pages[$0..<min($0 + 2, pages.count)]) }
        let words = Words()
        progress(pages.count == 1 ? String(localized: "\(Job.typing.name) is reading your page") : String(localized: "\(Job.typing.name) is reading your \(pages.count) pages"))
        let pieces = try await withThrowingTaskGroup(of: (Int, String).self) { group in
            var all = [String](repeating: "", count: parts.count), next = 0
            func start() {
                guard next < parts.count else { return }
                let index = next
                next += 1
                group.addTask { (index, try await piece(parts[index], index, words)) }
            }
            for _ in 0..<3 { start() }
            for try await (index, text) in group {
                all[index] = text
                start()
            }
            return all
        }
        return pieces.filter { !$0.isEmpty && $0 != "%" }.joined(separator: "\n\n")
    }

    private func tell(_ words: Words) {
        let typed = words.typed.values.reduce(0, +), checked = words.checked.values.reduce(0, +)
        guard typed + checked > 1 else { return }
        progress(checked == 0 ? String(localized: "\(Job.typing.name) is typing: \(typed) words") : String(localized: "\(Job.typing.name) is comparing it with your pages: \(checked) of \(max(typed, checked)) words"))
    }

    /// Changes what was typed, the way the user says.
    func change(_ body: String, _ wish: String, _ looks: [Data] = []) async throws -> String {
        progress(String(localized: "\(Job.typing.name) is changing it"))
        var content = pages.count <= 6 ? try await pictures(pages) : []
        let written = content.isEmpty
        content += looks.map(AI.picture)
        content.append(["type": "text", "text": (looks.isEmpty ? "" : "The pictures show how it looks now, as a finished document. ") + "This is what you typed\(written ? " from the student's pages" : " from these pages"):\n\n\(body)\n\nThe student wants a change: \(wish)\n\nMake this change and keep everything else exactly as it is. Reply with the whole LaTeX body."])
        // All of it is written once more, however long it is.
        return try await AI.patiently { Self.clean(try await AI.talk(Job.typing.model, system, [["role": "user", "content": content]], effort: "high", room: 64_000)) }
    }

    private func piece(_ part: [UUID], _ index: Int, _ words: Words) async throws -> String {
        var content = try await pictures(part)
        guard !content.isEmpty else { return "" }
        // Claude keeps the pictures at hand for the second look.
        content[content.count - 1]["cache_control"] = ["type": "ephemeral"]
        content.append(["type": "text", "text": "Type these pages."])
        let first: [String: Any] = ["role": "user", "content": content]
        func count(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }
        let draft = try await AI.patiently {
            try await AI.talk(Job.typing.model, system, [first], effort: "high", room: 32_000) { text in
                let so = count(text)
                Task { @MainActor in
                    words.typed[index] = max(words.typed[index] ?? 0, so)
                    tell(words)
                }
            }
        }
        // Formulas and English are read well at once.
        guard draft.unicodeScalars.contains(where: { (0x0590...0x05FF).contains($0.value) || (0x0400...0x04FF).contains($0.value) }) else { return Self.clean(draft) }
        let again: [[String: Any]] = [first, ["role": "assistant", "content": draft.trimmingCharacters(in: .whitespacesAndNewlines)], ["role": "user", "content": Self.check]]
        return try await AI.patiently {
            Self.clean(try await AI.talk(Job.typing.model, system, again, effort: "high", room: 32_000) { text in
                let so = count(text)
                Task { @MainActor in
                    words.checked[index] = max(words.checked[index] ?? 0, so)
                    tell(words)
                }
            })
        }
    }

    /// Two pictures of each page that has something on it.
    private func pictures(_ pages: [UUID]) async throws -> [[String: Any]] {
        var content: [[String: Any]] = []
        for page in pages {
            try Task.checkCancellation()
            let halves = await Studio.make { [notebook] in Self.halves(notebook, page) }
            guard !halves.isEmpty, let number = notebook.pages.firstIndex(of: page) else { continue }
            for (half, name) in zip(halves, ["upper", "lower"]) {
                content.append(["type": "text", "text": "Page \(number + 1), \(name) half:"])
                content.append(AI.picture(half))
            }
        }
        return content
    }

    nonisolated private static func halves(_ notebook: Notebook, _ page: UUID) -> [Data] {
        let print = notebook.print(page), drawing = Disk.queue.sync { Disk.drawing(notebook.id, page) }
        let pictures = notebook.pictures(page)
        guard print != nil || !pictures.isEmpty || !drawing.strokes.isEmpty else { return [] }
        let whole = notebook.size(page), high = whole.height * 0.54
        // As large as Claude looks at a picture.
        let scale = min(2500 / max(whole.width, high), (3_700_000 / (whole.width * high)).squareRoot())
        return [0, whole.height - high].map { top in
            Desk.render(CGSize(width: whole.width * scale, height: high * scale)) { context in
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: 0, y: -top)
                if let printed = Papers.page(notebook.id, print) { Papers.draw(printed, filling: whole, in: context) }
                Picture.draw(pictures, notebook.id, in: context)
                Thing.draw(notebook.things(page), in: context)
                let part = CGRect(x: 0, y: top, width: whole.width, height: high)
                if !drawing.strokes.isEmpty { Export.lay(drawing, part, scale, on: Papers.tone(notebook.id, print, pictures, whole)) }
            }
        }
    }

    /// Without the code fence that sometimes comes along.
    private static func clean(_ text: String) -> String {
        var lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        if lines.first?.hasPrefix("```") == true { lines.removeFirst() }
        if lines.last?.hasPrefix("```") == true { lines.removeLast() }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
