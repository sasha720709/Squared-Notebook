#!/usr/bin/env python3
"""python3 player.py <folder with app/ and apple/> <new|old>: the program does line by line what it is told, as one device."""
import os, sys
W, kind = sys.argv[1] + '/', sys.argv[2]
p = W + 'app/Check.swift'; s = open(p).read()
rest = {'new': ('drive = OnDrive(store)\n        keeps()\n        Guide.begin(store, icloud)', 'drive.stop()'), 'old': ('Guide.begin(store, icloud)', '')}[kind]
# A version with typed notes.
notes = '''            case "type": store.update(id) { book in
                book.type(wish["words"] as? String ?? "") { Disk.bare(id, $0) }
                book.changed = .now
            }
''' if os.path.exists(W + 'app/Note.swift') else ''
typed = '"typed": book.isNote ? book.typed : "", ' if notes else ''
s += '''

extension Gadget {
    /// The app is opened in the home of this process, and stays there.
    func open() {
        Gadget.now = self
        Themes.shared.read()
        store = Store()
        icloud = ICloud(store)
        %s
    }
    func shut() {
        icloud.stop()
        %s
        Disk.queue.sync {}
    }
}

/// The way between a device's own copy and iCloud. Other than `Wire`, it also hands on that a file is gone: what was changed
/// on one side wins over what was taken away on the other, as in iCloud.
enum Strand {
    static func place(_ part: String, _ name: String = "") -> URL { URL(fileURLWithPath: "/tmp/sky-" + part).appending(path: name) }
    static func meet(_ name: String) {
        let files = FileManager.default, server = place("server"), mine = place("own", name), before = place("was", name)
        for one in [server, mine, before] { try! files.createDirectory(at: one, withIntermediateDirectories: true) }
        func data(_ place: URL, _ file: String) -> Data? { try? Data(contentsOf: place.appending(path: file)) }
        func date(_ place: URL, _ file: String) -> Date { (try? files.attributesOfItem(atPath: place.appending(path: file).path))?[.modificationDate] as? Date ?? .distantPast }
        func copy(_ file: String, _ from: URL, _ to: URL) {
            try? files.removeItem(at: to.appending(path: file))
            if files.fileExists(atPath: from.appending(path: file).path) { try! files.copyItem(at: from.appending(path: file), to: to.appending(path: file)) }
        }
        for file in Set([server, mine, before].flatMap { (try? files.contentsOfDirectory(atPath: $0.path)) ?? [] }).sorted() where !file.hasPrefix(".") {
            let here = data(mine, file), there = data(server, file), old = data(before, file)
            if here != there {
                if here == old { copy(file, server, mine) } else if there == old { copy(file, mine, server) } else if here == nil { copy(file, server, mine) } else if there == nil { copy(file, mine, server) } else {
                    let won = date(mine, file) > date(server, file)
                    Sky.beside(won ? there! : here!, file)
                    Wire.clashes += 1
                    if won { copy(file, mine, server) } else { copy(file, server, mine) }
                }
            }
            copy(file, server, before)
        }
    }
}

@MainActor enum Player {
    static var settings: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["H"] ?? "/tmp/h").appending(path: "settings.plist") }
    static func answer(_ said: [String: Any]) { print("R " + String(decoding: try! JSONSerialization.data(withJSONObject: said, options: [.sortedKeys]), as: UTF8.self)); fflush(stdout) }
    static func keep() { try! PropertyListSerialization.data(fromPropertyList: Pocket.all(), format: .xml, options: 0).write(to: settings) }

    static func run() async {
        let words = CommandLine.arguments, name = words[words.firstIndex(of: "player")! + 1]
        if let data = try? Data(contentsOf: settings), let all = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] { Pocket.fill(all) } else { Pocket.fill([:]) }
        let gadget = Gadget(name)
        Wire.enter(name)
        gadget.open()
        answer(["ok": true])
        let lines = AsyncStream<String> { more in Thread.detachNewThread { while let line = readLine() { more.yield(line) }; more.finish() } }
        for await line in lines {
            guard let wish = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let what = wish["do"] as? String else { answer(["error": line]); continue }
            let store = gadget.store!, id = (wish["id"] as? String).flatMap { UUID(uuidString: $0) } ?? UUID(), folder = (wish["folder"] as? String).flatMap { UUID(uuidString: $0) }
            var said: [String: Any] = ["ok": true]
            switch what {
            case "clear": Wire.clear(); Wire.enter(name)
            case "clock": Sky.clock = wish["x"] as? Double ?? 0
            case "forget": Wire.forget(name)
            case "new": said["id"] = store.add(wish["name"] as? String ?? "", in: folder).id.uuidString
            case "folder": said["id"] = store.addFolder(wish["name"] as? String ?? "", in: folder).id.uuidString
            case "rename": store.update(id) { $0.name = wish["name"] as? String ?? "" }
            case "move": store.move(.notebook(id), to: folder)
            case "write": gadget.write(id, wish["x"] as? Double ?? 0)
            case "ask": gadget.ask(id)
            case "delete": store.delete(.notebook(id))
            case "drop": store.delete(.folder(id))
            case "back": store.putBack(id)
            case "thing":
                // What lies on the first page, as it stands in the file.
                let things = try! JSONDecoder().decode([Thing].self, from: Data((wish["json"] as! String).utf8))
                store.update(id) { book in book.things = [book.pages[0].uuidString: things] }
%s            case "set": if let new = wish["value"] { UserDefaults.standard.set(new, forKey: wish["key"] as! String) } else { UserDefaults.standard.removeObject(forKey: wish["key"] as! String) }
            case "get": said["value"] = UserDefaults.standard.object(forKey: wish["key"] as! String).map { "\\($0)" } ?? "nothing"
            case "sync":
                let online = wish["online"] as? Bool ?? true
                Sky.online = online
                if online { Strand.meet(name) }
                await gadget.sync()
                if online { Strand.meet(name) }
                said["trouble"] = gadget.icloud.trouble ?? ""
            case "files": said["files"] = Sky.files
            case "tell":
                said["books"] = store.notebooks.map { book -> [String: Any] in
                    [%s"id": book.id.uuidString, "name": book.name, "folder": book.folder?.uuidString ?? "", "marks": gadget.marks(book.id).sorted(), "pages": book.pages.count,
                     "things": (try? JSONEncoder().encode(book.things ?? [:])).map { String(decoding: $0, as: UTF8.self) } ?? ""]
                }
                said["folders"] = store.folders.map { ["id": $0.id.uuidString, "name": $0.name, "parent": $0.parent?.uuidString ?? ""] }
                said["bin"] = store.bin.map { $0.id.uuidString }
            case "quit":
                gadget.shut()
                keep()
                answer(said)
                // The thread that waits for the next line holds the input, and exit() would wait for it for ever.
                _exit(0)
            default: said = ["error": what]
            }
            answer(said)
        }
        exit(0)
    }
}
''' % (*rest, notes, typed)
open(p, 'w').write(s)
p = W + 'app/Harness.swift'; s = open(p).read(); a = '        Lazy.begin()\n'
assert s.count(a) == 1; s = s.replace(a, a + '        if CommandLine.arguments.contains("player") { return await Player.run() }\n')
# A player never throws away what the others have.
a = '        for old in ["/tmp/sky", "/tmp/sky-versions", "/tmp/devices"] { try? FileManager.default.removeItem(atPath: old) }\n'
assert s.count(a) == 1, s.count(a); s = s.replace(a, '        if !CommandLine.arguments.contains("player") { for old in ["/tmp/sky", "/tmp/sky-versions", "/tmp/devices"] { try? FileManager.default.removeItem(atPath: old) } }\n')
open(p, 'w').write(s)
# Each device has a home of its own.
p = W + 'apple/base.swift'; s = open(p).read()
for name in ('documentsDirectory', 'applicationSupportDirectory', 'cachesDirectory', 'homeDirectory'):
    a = f'URL(fileURLWithPath: "/tmp/h/{name}", isDirectory: true)'
    assert s.count(a) == 1, (name, s.count(a)); s = s.replace(a, f'URL(fileURLWithPath: (ProcessInfo.processInfo.environment["H"] ?? "/tmp/h") + "/{name}", isDirectory: true)')
open(p, 'w').write(s)
