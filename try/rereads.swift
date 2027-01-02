import PencilKit
import UIKit

extension Try {
    /// "rereads key": a page that seemed empty to an AI, with something written on it, is read once more: until build 242 its
    /// picture could come without the ink. Only once, only that page, and nothing of the others is asked again.
    func rereads() async {
        let stage = Stage(), reading = Reading(store)
        Stage.now = stage
        stage.slow = 0.01
        UserDefaults.standard.set(true, forKey: "reading")
        let book = make(3, down: false), pages = store[book]!.pages, file = Disk.folder(book).appending(path: "pages.json")
        try! Disk.write(PKDrawing().dataRepresentation(), to: Disk.ink(book, pages[1]))
        Key.allow(.claude, true)
        check(Job.reading.ready, "there is no AI: put \"key\" on the line")
        func kept() -> [String: [String: Any]] {
            Disk.queue.sync {}
            return (try? JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? [String: [String: Any]] ?? [:]
        }
        func read(_ says: String) async -> Int {
            (stage.plain, stage.plains) = (says, 0)
            await reading.read(book)
            return stage.plains
        }
        func text(_ page: Int) -> String { reading.texts[book]?[pages[page].uuidString]?.text ?? "none" }
        /// As an app before build 243 has left it.
        func older(_ page: Int) async {
            var all = kept()
            all[pages[page].uuidString]?["bare"] = nil
            try! Disk.write(JSONSerialization.data(withJSONObject: all), to: file)
            reading.load()
            await reading.loaded()
        }
        let first = await read("Blank page | blank, empty")
        check(first == 2 && text(0) == "" && text(2) == "", "read at first: \(first) pages instead of 2")
        guard kept()[pages[0].uuidString]?["bare"] != nil else {
            say("rereads: this app doesn't do that, \(wrong) things wrong")
            Stage.now = nil
            return
        }
        check(await read("Waves | wave\nA wave.") == 0, "pages that are empty for certain are read again")
        await older(0)
        let once = await read("Waves | wave\nA wave.")
        check(once == 1 && text(0) == "A wave." && text(2) == "", "one that seemed empty: \(once) asked, “\(text(0))”, “\(text(2))”")
        check(await read("Something else | x\nSomething else.") == 0 && text(0) == "A wave.", "it is read a third time")
        // Empty for the AI also with its ink: then it is believed.
        await older(2)
        check(await read("Blank page | blank") == 1, "the other one isn't read again")
        check(await read("Blank page | blank") == 0, "it is read again and again")
        // Without an AI what was read before stays.
        await older(2)
        Key.allow(.claude, false)
        let about = reading.texts[book]?[pages[2].uuidString]?.about
        check(await read("-") == 0 && reading.texts[book]?[pages[2].uuidString]?.about == about && about == "Blank page | blank", "without an AI: \(about ?? "nothing")")
        Key.allow(.claude, true)
        Stage.now = nil
        say("rereads: \(wrong) things wrong")
    }
}
