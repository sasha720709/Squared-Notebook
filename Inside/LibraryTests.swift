import PencilKit
import XCTest
@testable import SquaredNotebook

/// Folders, notebooks, the trash, and what is left of them after a restart.
@MainActor
final class LibraryTests: NightCase {
    func testMakeRenameMoveDelete() {
        empty()
        let store = Store(), folder = store.addFolder("Algorithms", in: nil), inner = store.addFolder("Graphs", in: folder.id)
        let book = store.add("Lecture 1", in: inner.id)
        XCTAssertEqual(store.pathName(inner.id), "Algorithms › Graphs")
        store.rename(.notebook(book.id), to: "Lecture 2")
        store.move(.notebook(book.id), to: folder.id)
        XCTAssertEqual(store[book.id]?.name, "Lecture 2")
        XCTAssertEqual(store.notebooks(in: folder.id).map(\.id), [book.id])
        store.pin(.notebook(book.id), true)
        XCTAssertTrue(store.pinned(.notebook(book.id)))
        store.delete(.notebook(book.id))
        XCTAssertNil(store[book.id])
        XCTAssertEqual(store.bin.count, 1)
        store.putBack(book.id)
        XCTAssertEqual(store[book.id]?.folder, folder.id)
    }

    func testEverythingIsThereAfterARestart() {
        empty()
        let store = Store(), folder = store.addFolder("Physics", in: nil), book = store.add("Waves", in: folder.id), gone = store.add("Old", in: nil)
        store.update(book.id) { $0.marks = $0.pages; $0.course = "Use SI units"; $0.changed = .now }
        store.delete(.notebook(gone.id))
        settle()
        let again = Store()
        XCTAssertEqual(again.folders.map(\.name), ["Physics"])
        XCTAssertEqual(again[book.id]?.course, "Use SI units")
        XCTAssertEqual(again[book.id]?.folder, folder.id)
        XCTAssertEqual(again.bin.map(\.id), [gone.id])
    }

    /// The AI renames a folder and tells the way to it with either name.
    func testAFolderThatGetsANewNameStaysOne() {
        for told in ["Maths", "Mathematics"] {
            for first in [true, false] {
                empty()
                let store = Store(), folder = store.addFolder("Maths", in: nil), book = store.add("Limits", in: nil)
                let name = Organizer.Change(item: .folder(folder.id), old: "Maths", name: "Mathematics"), move = Organizer.Change(item: .notebook(book.id), old: "Limits", folder: [told])
                let back = Organizer.apply(first ? [name, move] : [move, name], store)
                XCTAssertEqual(store.folders.map(\.name), ["Mathematics"], told)
                XCTAssertEqual(store[book.id]?.folder, folder.id, told)
                back()
                XCTAssertEqual(store.folders.map(\.name), ["Maths"], told)
                XCTAssertNil(store[book.id]?.folder, told)
            }
        }
    }

    func testAFolderNeverLiesInItself() {
        empty()
        let store = Store(), a = store.addFolder("A", in: nil), b = store.addFolder("B", in: a.id), c = store.addFolder("C", in: b.id)
        store.move(.folder(a.id), to: c.id)
        store.move(.folder(a.id), to: a.id)
        store.update(folder: a.id) { $0.parent = c.id }
        XCTAssertNil(store.folder(a.id)?.parent)
        XCTAssertEqual(store.path(c.id).map(\.name), ["A", "B", "C"])
    }

    func testDeletingAFolderCanBeTakenBack() throws {
        empty()
        let store = Store(), a = store.addFolder("A", in: nil), b = store.addFolder("B", in: a.id), one = store.add("One", in: a.id), two = store.add("Two", in: b.id)
        try Disk.queue.sync { try Disk.write(PKDrawing(strokes: [stroke()]).dataRepresentation(), to: Disk.ink(two.id, two.pages[0])) }
        let gone = try XCTUnwrap(store.delete(.folder(a.id)))
        XCTAssertTrue(store.folders.isEmpty && store.notebooks.isEmpty)
        settle()
        XCTAssertEqual(Disk.drawing(two.id, two.pages[0]).strokes.count, 1, "the ink can still be seen in the trash")
        store.takeBack(gone)
        settle()
        XCTAssertEqual(store[one.id]?.folder, a.id)
        XCTAssertEqual(store.pathName(store[two.id]?.folder), "A › B")
        XCTAssertEqual(Disk.drawing(two.id, two.pages[0]).strokes.count, 1)
    }

    func testTheTrashForgetsAfterThirtyDays() throws {
        empty()
        let store = Store(), old = store.add("Old", in: nil), new = store.add("New", in: nil)
        store.delete(.notebook(old.id))
        store.delete(.notebook(new.id))
        settle()
        var library = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Disk.library)) as? [String: Any])
        var bin = try XCTUnwrap(library["bin"] as? [[String: Any]])
        for at in bin.indices where ((bin[at]["notebook"] as? [String: Any])?["name"] as? String) == "Old" { bin[at]["date"] = Date.now.addingTimeInterval(-31 * 86_400).timeIntervalSinceReferenceDate }
        library["bin"] = bin
        try JSONSerialization.data(withJSONObject: library).write(to: Disk.library)
        let again = Store()
        settle()
        XCTAssertEqual(again.bin.map(\.id), [new.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: Disk.bin.appending(path: old.id.uuidString).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: Disk.bin.appending(path: new.id.uuidString).path))
    }

    func testOddNames() async throws {
        empty()
        let names = ["", " ", "/", "../../etc", "a/b:c\\d", "שלום עולם", "Привет", "👩‍👩‍👧‍👦🎉", String(repeating: "long ", count: 200), "\u{202E}gnp.exe", "null", "%@%n%s", "a\0b", "CON", ".", "name\nwith lines", "e\u{301}"]
        let store = Store()
        for name in names {
            let folder = store.addFolder(name, in: nil), book = store.add(name, in: folder.id)
            XCTAssertGreaterThan(Export.pdf(book).count, 500, "a PDF of the notebook “\(name)”")
        }
        settle()
        let again = Store()
        XCTAssertEqual(again.notebooks.count, names.count)
        XCTAssertEqual(Set(again.notebooks.map(\.name)), Set(names))
    }

    /// One damaged file must not take the others with it.
    func testDamagedFilesOnTheDisk() throws {
        empty()
        let store = Store(), folder = store.addFolder("Keep me", in: nil), good = store.add("Good", in: folder.id), bad = store.add("Bad", in: nil)
        settle()
        try Data("{\"id\":".utf8).write(to: Disk.folder(bad.id).appending(path: "notebook.json"))
        try Disk.write(Data("x".utf8), to: Disk.root.appending(path: "stray.txt"))
        let again = Store()
        XCTAssertNotNil(again[good.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: Disk.folder(bad.id).appending(path: "notebook.json").path), "the damaged notebook is still on the disk")
        // The list of folders itself.
        try Data("not json".utf8).write(to: Disk.library)
        let third = Store()
        XCTAssertNotNil(third[good.id])
        third.addFolder("New", in: nil)
        settle()
        let kept = everyFile().filter { $0.lastPathComponent.hasPrefix("library") }
        XCTAssertGreaterThan(kept.count, 1, "a damaged library.json is written over, and nothing of it is kept")
    }

    func testAnUnfinishedFieldFromAnotherVersion() throws {
        empty()
        let store = Store(), book = store.add("Future", in: nil)
        settle()
        let file = Disk.folder(book.id).appending(path: "notebook.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["somethingNew"] = ["a": 1]
        json["sheets"] = [book.pages[0].uuidString: "hexagons"]
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        let again = Store()
        XCTAssertEqual(again[book.id]?.sheet(book.pages[0]), .squares)
    }

    /// Thousands of random steps. After them nothing may be lost, doubled or out of reach.
    func testRandomSteps() {
        empty()
        var dice = Dice(Night.seed), store = Store(), living: Set<UUID> = [], thrown: Set<UUID> = [], log: [String] = []
        for step in 0..<3000 {
            let folders = store.folders.map(\.id), books = store.notebooks.map(\.id), place = Bool.random(using: &dice) ? folders.randomElement(using: &dice) : nil
            let kind = Int.random(in: 0..<12, using: &dice)
            log.append("\(step): \(kind)")
            switch kind {
            case 0, 1: living.insert(store.add("Notebook \(step)", in: place, board: kind == 1 && step % 3 == 0).id)
            case 2: store.addFolder("Folder \(step)", in: place)
            case 3: if let one = books.randomElement(using: &dice) { store.move(.notebook(one), to: place) }
            case 4, 5: if let one = folders.randomElement(using: &dice) { store.move(.folder(one), to: folders.randomElement(using: &dice)) }
            case 6: if let one = books.randomElement(using: &dice) { store.delete(.notebook(one)); living.remove(one); thrown.insert(one) }
            case 7:
                guard let one = folders.randomElement(using: &dice) else { break }
                let inside = store.inside(one), hit = Set(store.notebooks.filter { $0.folder.map(inside.contains) ?? false }.map(\.id))
                let gone = store.delete(.folder(one))
                if let gone, Bool.random(using: &dice) { store.takeBack(gone) } else { living.subtract(hit); thrown.formUnion(hit) }
            case 8: if let one = store.bin.randomElement(using: &dice)?.id { store.putBack(one); living.insert(one); thrown.remove(one) }
            case 9: if let one = books.randomElement(using: &dice) { store.rename(.notebook(one), to: "Renamed \(step)") }
            case 10: if let one = folders.randomElement(using: &dice) { store.pin(.folder(one), Bool.random(using: &dice)) }
            default:
                if step % 5 == 0 { settle(); store = Store() }
            }
            if step % 50 == 0 || step == 2999 {
                XCTAssertEqual(Set(store.notebooks.map(\.id)), living, "seed \(Night.seed), \(log.suffix(4))")
                XCTAssertEqual(Set(store.bin.map(\.id)), thrown, "seed \(Night.seed), \(log.suffix(4))")
                XCTAssertEqual(store.notebooks.count, living.count, "one is there twice")
                var seen: Set<UUID> = []
                func walk(_ id: UUID?) { for folder in store.folders(in: id) where seen.insert(folder.id).inserted { walk(folder.id) } }
                walk(nil)
                XCTAssertEqual(seen.count, store.folders.count, "a folder can't be reached, seed \(Night.seed)")
                let shown = store.notebooks(in: nil).count + store.folders.reduce(0) { $0 + store.notebooks(in: $1.id).count }
                XCTAssertEqual(shown, store.notebooks.count, "a notebook isn't shown anywhere, seed \(Night.seed)")
            }
        }
        settle()
        for id in living { XCTAssertTrue(FileManager.default.fileExists(atPath: Disk.root.appending(path: id.uuidString).path), "the files of a notebook are gone") }
    }

    func testALargeLibraryIsFast() {
        empty()
        let store = Store()
        var folders: [UUID?] = [nil]
        for at in 0..<60 { folders.append(store.addFolder("Folder \(at)", in: folders[at / 3]).id) }
        var start = Date.now
        for at in 0..<1000 { _ = store.add("Notebook \(at)", in: folders[at % folders.count]) }
        let made = Date.now.timeIntervalSince(start)
        settle()
        start = .now
        let again = Store(), read = Date.now.timeIntervalSince(start)
        XCTAssertEqual(again.notebooks.count, 1000)
        start = .now
        for folder in folders { _ = again.notebooks(in: folder); _ = again.folders(in: folder) }
        let looked = Date.now.timeIntervalSince(start)
        Night.note("1000 notebooks: made in \(made) s, read at the start in \(read) s, all folders shown in \(looked) s")
        XCTAssertLessThan(read, 3, "starting with 1000 notebooks")
        XCTAssertLessThan(looked, 1.5, "listing all folders once")
        empty()
    }

    func testTagsOfDraggedThings() {
        let id = UUID()
        for item in [Item.folder(id), .notebook(id), .document("abc:def")] { XCTAssertEqual(Item(item.id), item) }
        for bad in ["", ":", "folder:", "folder:xyz", "notebook", "other:\(id)", "folder:\(id):x"] { XCTAssertNil(Item(bad), bad) }
    }

    func testOrganizingCanBeTakenBack() {
        empty()
        let store = Store(), folder = store.addFolder("Math", in: nil), book = store.add("notebb", in: nil)
        let back = Organizer.apply([.init(item: .notebook(book.id), old: "notebb", name: "Limits", folder: ["math", "Calculus"], pin: true)], store)
        XCTAssertEqual(store.pathName(store[book.id]?.folder), "Math › Calculus")
        XCTAssertEqual(store.folders.count, 2, "the folder that was there is used, whatever its capitals")
        back()
        XCTAssertEqual(store[book.id]?.name, "notebb")
        XCTAssertNil(store[book.id]?.folder)
        XCTAssertEqual(store.folders.map(\.id), [folder.id])
    }
}
