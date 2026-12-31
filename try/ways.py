import os
# The check looks at what is private in the app.
p='app/PageView.swift'; s=open(p).read()
for a,b in (('    private func wade(','    func wade('),('    private var trail =','    var trail ='),('    private var soaked =','    private(set) var soaked ='),('    private var sunk =','    private(set) var sunk =')):
    if a in s: s=s.replace(a,b)
open(p,'w').write(s)

# With "refused" at the start, the system's own gestures never move a page where fingers write: then the app has to.
p='app/StripView.swift'; s=open(p).read()
a='        case .given, nil: return spotter.twins && !turns\n'
print(s.count(a), 'refused')
s=s.replace(a,'        case .given, nil: return spotter.twins && !turns && !CommandLine.arguments.contains("refused")\n')
open(p,'w').write(s)

# Notes what happens to the ink of a canvas.
p='app/PageView.swift'; s=open(p).read()
for a,b in (('(_ canvasView: PKCanvasView) { vanish(after: 0.15) }','(_ canvasView: PKCanvasView) { Leaf.note(self, "drawn"); vanish(after: 0.15) }'),
            ('        canvas.drawing = drawing\n        (ink, known)','        Leaf.note(self, "set \\(drawing.strokes.count)")\n        canvas.drawing = drawing\n        (ink, known)'),
            ('        stained = stained || known > 0 || many > 0\n','        stained = Leaf.mode > 0 && (stained || known > 0 || many > 0)\n'),
            ('as left: StripView.Look? = nil) {\n        letGo()','as left: StripView.Look? = nil) {\n        Leaf.note(self, "load")\n        letGo()'),
            ('    func scrollViewDidZoom(_ scrollView: UIScrollView) {\n','    func scrollViewDidZoom(_ scrollView: UIScrollView) {\n        if Leaf.mode == 2, stained, known == 0 {\n            let begun = CACurrentMediaTime()\n            quiet = true\n            canvas.drawing = Self.dot\n            canvas.drawing = PKDrawing()\n            DispatchQueue.main.async { self.quiet = false }\n            (Leaf.times, Leaf.spent) = (Leaf.times + 1, Leaf.spent + CACurrentMediaTime() - begun)\n        }\n'),
            ('    func finish() {\n','    func finish() {\n        Leaf.note(self, "away")\n')):
    print(s.count(a), a[:40].strip()); s=s.replace(a,b)
open(p,'w').write(s)

# With mode 0 any canvas is taken again, as before. And how long a new one takes.
p='app/StripView.swift'; s=open(p).read()
for a,b in (('        let empty = ink.strokes.isEmpty\n        if let index','        if Leaf.mode == 0 { return spare.popLast() ?? made() }\n        let empty = ink.strokes.isEmpty\n        if let index'),
            ('        return empty ? PageView() : spare.popLast() ?? PageView()\n    }\n','        return empty ? made() : spare.popLast() ?? made()\n    }\n\n    private func made() -> PageView {\n        let begun = CACurrentMediaTime()\n        defer { (Leaf.made, Leaf.making) = (Leaf.made + 1, Leaf.making + CACurrentMediaTime() - begun) }\n        return PageView()\n    }\n'),
            ('    private func wake(_ id: UUID, _ index: Int) {\n','    private func wake(_ id: UUID, _ index: Int) {\n        let begun = CACurrentMediaTime()\n        defer { (Leaf.times, Leaf.spent) = (Leaf.times + 1, Leaf.spent + CACurrentMediaTime() - begun) }\n')):
    print(s.count(a), a[:50].strip()); s=s.replace(a,b)
open(p,'w').write(s)

# These Macs have "Reduce motion" switched on. Here it should jump as on an iPad.
p='app/Welcome.swift'
if os.path.exists(p):
    s=open(p).read(); a='@Environment(\\.accessibilityReduceMotion) private var still'
    assert s.count(a)==2; open(p,'w').write(s.replace(a,'private var still: Bool { false }'))

# With "iphone" at the start, the app thinks that it is on one.
for p,a,b in (('app/Kit.swift','static let here = UIDevice.current.userInterfaceIdiom == .phone','static let here = CommandLine.arguments.contains("iphone")'),
              ('app/LibraryView.swift','static let pad = UIDevice.current.userInterfaceIdiom == .pad','static let pad = !CommandLine.arguments.contains("iphone")')):
    s=open(p).read(); assert s.count(a)==1; open(p,'w').write(s.replace(a,b))

# "move notability": the page opens with the steps for Notability.
p='app/GoodNotes.swift'; s=open(p).read(); a='@State private var from = From.goodnotes'
if s.count(a)==1: open(p,'w').write(s.replace(a,'@State private var from = CommandLine.arguments.contains("notability") ? From.notability : From.goodnotes'))

# "key": as if somebody had saved a key for Claude. "earlier": on an iPhone the earlier answers are out.
p='app/Chat.swift'; s=open(p).read(); a='    static func kept(_ provider: Provider) -> String? {\n'
assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'        if CommandLine.arguments.contains("key") { return provider == .claude ? "sk-ant-none" : nil }\n'))
p='app/AskPanel.swift'; s=open(p).read()
for a,b in (('@State private var open = false\n    @State private var tall = false\n','@State private var open = CommandLine.arguments.contains("earlier")\n    @State private var tall = CommandLine.arguments.contains("earlier")\n'),
            ('chat.answers.only(from: form == .low ? chat.turns.count - (coming ? 1 : 0) : 0)','chat.answers.only(from: form == .low && !CommandLine.arguments.contains("earlier") ? chat.turns.count - (coming ? 1 : 0) : 0)')):
    assert s.count(a)==1,a; s=s.replace(a,b)
open(p,'w').write(s)
# "tabs": which window a strip is in can be made up (try/tabs.swift).
p='app/Desk.swift'; s=open(p).read()
for a,b in (('let here = strip.window?.windowScene','let here = strip.pane'),('let there = other.strip.window?.windowScene','let there = other.strip.pane')):
    assert s.count(a)==1,a; s=s.replace(a,b)
open(p,'w').write(s)

# Where the signs and the places are while the buttons are arranged.
p='app/TopBar.swift'; s=open(p).read(); a='        map.boxes = boxes\n'
assert s.count(a)==1; s=s.replace(a,a+'''        Spots.signs = Spots.signs.filter { boxes[.sign($0.key)] != nil }
        for (spot, box) in boxes {
            switch spot {
            case .sign(let item): Spots.note(item, box)
            case .zone(let zone): Spots.zones[zone.rawValue] = box
            case .bar: Spots.zones["bar"] = box
            case .tray: Spots.zones["tray"] = box
            }
        }
''')
open(p,'w').write(s)

# "models": this Mac may hold them all, and the check says how far a download is.
p='app/Qwen.swift'; s=open(p).read()
if 'struct LocalModel' in s:
    for a,b in (('nonisolated static let fits = ProcessInfo','nonisolated static let fits = CommandLine.arguments.contains("models") || ProcessInfo'),('private(set) var coming: LocalModel?','var coming: LocalModel?'),('private(set) var state: State','var state: State'),
                ('LocalAI.fits && ProcessInfo.processInfo.physicalMemory > $0.memory','LocalAI.fits && (CommandLine.arguments.contains("small") ? 4_000_000_000 : 8_000_000_000) > $0.memory')):
        assert s.count(a)==1,a; s=s.replace(a,b)
    open(p,'w').write(s)

# "icloud": a folder that several pretend devices share stands in for the user's iCloud (try/icloud.swift).
p='app/ICloud.swift'; s=open(p).read()
for a,b in (('    override func ready() async throws -> Bool {\n','''    override func ready() async throws -> Bool {
        if Sky.used, Sky.on {
            if query == nil {
                try FileManager.default.createDirectory(at: Sky.place, withIntermediateDirectories: true)
                (place, reachable, query) = (Sky.place, true, NSMetadataQuery())
            }
            since = Sky.since
            return true
        }
'''),
            ('    override func look() async throws {\n','''    override func look() async throws {
        if Sky.used, Sky.on {
            (list, done) = ([:], [:])
            for name in Sky.files { list[name.replacingOccurrences(of: "~", with: "/")] = Spot(url: Sky.place.appending(path: name), date: Sky.date(name), here: true, up: true, clash: !Sky.versions(Sky.place.appending(path: name)).isEmpty) }
            try await heed()
            return
        }
'''),
            ('(NSFileVersion.unresolvedConflictVersionsOfItem(at: spot.url) ?? [])','Sky.versions(spot.url)'),
            ('try NSFileVersion.removeOtherVersionsOfItem(at: url)','Sky.forget(url)')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
# "drive": a pretend Google Drive (try/drive.swift).
p='app/Drive.swift'; s=open(p).read(); a='try await URLSession.own.data(for: request)'
assert s.count(a)==1; open(p,'w').write(s.replace(a,'try await (CommandLine.arguments.contains("drive") ? Heaven.answer(request) : URLSession.own.data(for: request))'))
p='app/Google.swift'; s=open(p).read()
for a,b in (('static var signedIn: Bool { ','static var signedIn: Bool { CommandLine.arguments.contains("drive") || '),('        if fresh { access = nil }\n','        if CommandLine.arguments.contains("drive") { return "pass" }\n        if fresh { access = nil }\n')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
# Which version came out of which is told in a file of its own since there are several clouds.
p='app/Versions.swift'; s=open(p).read()
for a,b in (('    private static let me = String(Data((UIDevice.current.identifierForVendor ?? UUID()).uuidString.utf8).sum.prefix(8))','    private static var me: String { Gadget.now?.name ?? "" }'),
            ('guard let news = new.writers, let olds = old.writers else','guard !Sky.blind, let news = new.writers, let olds = old.writers else'),
            ('        guard state.writers[key] != nil ||','        guard !Sky.blind, state.writers[key] != nil ||')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
# Clocks that are wrong, and the dates of notebooks as they were while a clock could set them back.
p='app/Store.swift'; s=open(p).read()
for a,b in (('        if new.changed < last { new.changed = Self.later(new.changed, than: last) }\n','        if !Sky.naive, new.changed < last { new.changed = Self.later(new.changed, than: last) }\n'),
            ('book.changed = Self.later(.now, than: max(book.changed, touched[id] ?? .distantPast))','book.changed = Sky.naive ? .now + Sky.clock : Self.later(.now + Sky.clock, than: max(book.changed, touched[id] ?? .distantPast))')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)

# "arrange over": the sheet "Appearance" opens the editor by itself, and behind every sign is a view that knows where it is.
p='app/Customize.swift'; s=open(p).read(); a='            .onAppear { First.shared.found(.customize) }\n'
assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'            .task { if CommandLine.arguments.contains("over") { try? await Task.sleep(for: .seconds(1.5)); arranging = true } }\n'))
p='app/TopBar.swift'; s=open(p).read(); a='        BarSign(item: item, size: size)\n            .background { if picked == item'
assert s.count(a)==1; open(p,'w').write(s.replace(a,'        BarSign(item: item, size: size)\n            .background { Truth(item: item) }\n            .background { if picked == item'))

# "lever": behind both buttons of the left menu is a view that says whether they are still there.
for p,a,b in (('app/Home.swift','Lever(home: home, narrow: narrow, beside: true).modifier(Glass(shape: Circle(), lively: true))','Lever(home: home, narrow: narrow, beside: true).background { Behind(name: "header") }.modifier(Glass(shape: Circle(), lively: true))'),
              ('app/LibraryView.swift','Lever(home: home, narrow: narrow).padding(.horizontal, 12)','Lever(home: home, narrow: narrow).background { Behind(name: "menu") }.padding(.horizontal, 12)')):
    s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,b))

# "squeeze": the header of a notebook tells whenever it is drawn, and the buttons of a window are played.
if 'squeeze' in open('what.txt').read():
    p='app/NotebookView.swift'; s=open(p).read()
    for a,b in (('action: { start = $0 }','action: { if !Beat.stuck { start = $0 } }'),('action: { take(start: $0) }','action: { if !Beat.stuck { take(start: $0) } }'),('action: { take(room: $0) }','action: { if !Beat.stuck { take(room: $0) } }'),('$0.size.width } action: { room = $0 }','$0.size.width } action: { if !Beat.stuck { room = $0 } }')):
        print(s.count(a), a); s=s.replace(a,b)
    a='    var body: some View {\n        whole\n'; assert s.count(a)==1; s=s.replace(a,'    var body: some View {\n        let _ = Beat.note(start, room, stacked, fit)\n        whole\n')
    open(p,'w').write(s)
    p='app/TopBar.swift'; s=open(p).read(); a='{ containerCornerOffset(Tongue.backwards ? .all : .leading, sizeToFit: true) }'
    assert s.count(a)==1; open(p,'w').write(s.replace(a,'{ if CommandLine.arguments.contains("corner") '+a+' else { modifier(Played(tall: Beat.tall, wide: Beat.wide)) } }'))

# "deeds": a made-up AI answers (more/deeds.swift), several things are selected from the start, and sheets for other apps are only counted.
if os.path.exists('app/Hands.swift'):
    for p,a,b in (('app/AI.swift','        if model.here { return try await Qwen.run(system, messages, room: room, piece) }\n','        if let stage = await Stage.now { return try await stage.play(system, messages, tools, piece) }\n        if model.here { return try await Qwen.run(system, messages, room: room, piece) }\n'),
                  ('app/LibraryView.swift','@State private var chosen: Set<Item>?','@State private var chosen: Set<Item>? = Stage.chosen'),
                  ('app/Share.swift','        guard let window, var top = window.rootViewController else { return }\n','        if let stage = Stage.now { stage.sheets += 1; return }\n        guard let window, var top = window.rootViewController else { return }\n')):
        s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,b))

# "marks": the check sees the marks of a page, and nothing ever reaches the real cloud (more/marks.swift).
if os.path.exists('app/Remarks.swift'):
    for p,pairs in (('app/PageView.swift',[('    private var signs: [RemarkSign] = []','    private(set) var signs: [RemarkSign] = []')]),
                    ('app/Remote.swift',[('URL(string: "https://mcp.open-write.workers.dev")','URL(string: Calls.on ? "https://nowhere.invalid" : "http://localhost:8787")'),
                                         ('.replacingOccurrences(of: "https:", with: "wss:")','.replacingOccurrences(of: "https:", with: "wss:").replacingOccurrences(of: "http:", with: "ws:")'),
                                         ('UIApplication.shared.applicationState == .background','(Calls.away || UIApplication.shared.applicationState == .background)'),
                                         ('    private(set) var linked = ','    var linked = '), ('    private(set) var on = ','    var on = '), ('    private func hangUp() {','    func hangUp() {'),
                                         ('secret: String? = nil) async throws -> [String: Any] {\n','secret: String? = nil) async throws -> [String: Any] {\n        if Calls.on { return try await Calls.answer(path, method) }\n')])):
        s=open(p).read()
        for a,b in pairs: assert s.count(a)==1, a; s=s.replace(a,b)
        open(p,'w').write(s)
    # "vault": requests get lost on the way (try/vault.swift).
    s=open(p).read()
    for a,b in (('        let (data, answer) = try await URLSession.own.data(for: request), status = ','        try Net.before(request)\n        let (data, answer) = try await URLSession.own.data(for: request), status = '),
                ('        guard (200..<300).contains(status) else { throw Refused(status: status, said: data) }\n','        try Net.after(request, data)\n        guard (200..<300).contains(status) else { throw Refused(status: status, said: data) }\n')):
        assert s.count(a)==1, a; s=s.replace(a,b)
    open(p,'w').write(s)
    p='app/Account.swift'; s=open(p).read(); a='    private(set) var pass = '
    assert s.count(a)==1; open(p,'w').write(s.replace(a,'    var pass = '))
    p='app/Store.swift'; s=open(p).read(); a='var inUse: Set<UUID> { Set('
    assert s.count(a)==1; open(p,'w').write(s.replace(a,'var inUse: Set<UUID> { Gadget.held ?? Set('))
    # The secret of this device is kept without a Keychain.
    p='app/Chat.swift'; s=open(p).read()
    for a,b in (('    var saved: String? {\n        var ask = query','    var saved: String? {\n        if name == "remote" || name == "account" { return Calls.secrets[name] }\n        var ask = query'),
                ('func save(_ secret: String?) -> Bool {\n','func save(_ secret: String?) -> Bool {\n        if name == "remote" || name == "account" { Calls.secrets[name] = secret; return true }\n')):
        assert s.count(a)==1, a; s=s.replace(a,b)
    open(p,'w').write(s)

# "ring": what is circled can be seen, and every menu that is offered is noted (more/ring.swift).
if 'func sweep' in open('app/PageView.swift').read():
    p='app/PageView.swift'; s=open(p).read()
    for a,b in (('    private struct Picked {','    struct Picked {'),('    private var picked: Picked?','    private(set) var picked: Picked?'),
                ('    private func present(_ name: String, at point: CGPoint) {\n','    private func present(_ name: String, at point: CGPoint) {\n        Offers.all.append((name, CACurrentMediaTime()))\n        say("  offered \\(name)")\n        if CommandLine.arguments.contains("unseen") { return }\n'),
                ('!UIAccessibility.isReduceMotionEnabled, let start','let start'), ('        if !Pen.plain, new.contains','        if Offers.numb, !Pen.plain, new.contains')):
        assert s.count(a)==1, a; s=s.replace(a,b)
    open(p,'w').write(s)
    s=open(p).read(); a='        canvas.undo.registerUndo(withTarget: self) { page in'
    assert s.count(a)==5; open(p,'w').write(s.replace(a,'        let apart = CommandLine.arguments.contains("ring")\n        if apart { canvas.undo.groupsByEvent = false; canvas.undo.beginUndoGrouping() }\n        defer { if apart { canvas.undo.endUndoGrouping() } }\n'+a))

# "saves": files from other apps (try/saves.swift).
if os.path.exists('app/Choosing.swift'):
    import json
    p='app/Handed.swift'; s=open(p).read()
    for a,n in (('FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?',1),('FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Handed.group)?',1)):
        assert s.count(a)==n,a; s=s.replace(a,'Optional(Saves.group)?')
    open(p,'w').write(s)
    p='app/ShareController.swift'; s=open(p).read(); a='private struct HandingView'; assert s.count(a)==1; open(p,'w').write(s.replace(a,'struct HandingView'))
    p='app/LibraryView.swift'; s=open(p).read()
    for a,b in (('            .onOpenURL { if $0.isFileURL {','            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("opened"))) { note in if let file = note.object as? URL { if Asking.can { asked.append(file) } else { arrived.append(file) } } }\n            .onOpenURL { if $0.isFileURL {'),
                ('            Self.shown = true\n','            Self.shown = true\n            Saves.save = { if let choice { save(choice) } }\n')):
        assert s.count(a)==1,a; s=s.replace(a,b)
    open(p,'w').write(s)
    p='app/Try-deeds.swift'; s=open(p).read(); a='        guard !tools.isEmpty else {\n'; assert s.count(a)==1
    open(p,'w').write(s.replace(a,'        if let said = Saves.answer(system) {\n            try await Task.sleep(for: .seconds(0.3))\n            await piece(said)\n            return AI.Reply(parts: [["type": "text", "text": said]])\n        }\n'+a))

# "drawer": which notebook is open from the start, and what the files over it know (try/drawer.swift).
if os.path.exists('app/Drawer.swift'):
    for p,a,b in (('app/LibraryView.swift','@State private var open: [Route] = []','@State private var open: [Route] = Spy.open'),
                  ('app/Drawer.swift','        let judge = context.coordinator\n','        let judge = context.coordinator\n        Spy.drawer = drawer\n'),
                  ('app/Drawer.swift','            let wide = Drawer.wide(box.size.width)\n','            let wide = Drawer.wide(box.size.width)\n            let _ = Spy.path = path\n'),
                  ('app/Drawer.swift','            guard on, !First.shared.open, let all = pan.view else { return false }\n','            say("    lands: writing \\(desk?.writing == true), desk \\(desk != nil), at \\(touch.location(in: pan.view).x) on \\(touch.view.map { "\\(type(of: $0))" } ?? "nothing"), fingers \\(desk?.strip.fingers == true), pair \\(desk?.strip.pair == true)")\n            guard on, !First.shared.open, let all = pan.view else { return false }\n'),
                  ('app/Drawer.swift','            super.didMoveToWindow()\n','            super.didMoveToWindow()\n            say("    the pull moves to a window: \\(window != nil)")\n'),
                  ('app/Drawer.swift','            let speed = pan.velocity(in: nil), way = speed.x * sign\n','            let speed = pan.velocity(in: nil), way = speed.x * sign\n            say("    begins? speed \\(Int(speed.x)) \\(Int(speed.y)), edge \\(edge), goal \\(drawer.goal), after \\((touch?.timestamp ?? landed) - landed)")\n'),
                  ('app/Drawer.swift','        @objc private func pulled() {\n','        @objc private func pulled() {\n            if pan.state != .changed { say("    pull \\(pan.state.rawValue) at \\(Int(pan.translation(in: nil).x)), speed \\(Int(pan.velocity(in: nil).x)), there \\(drawer.there)") }\n'),
                  ('app/Drawer.swift','        private func follows(_ touch: UITouch) -> Bool {\n','        private func follows(_ touch: UITouch) -> Bool {\n            say("    follows? in the strip \\(desk.map { touch.view?.isDescendant(of: $0.strip) == true } ?? false), edge \\(atEdge(touch)), writing \\(desk?.writing == true)")\n'),
                  ('app/Drawer.swift','            guard hypot(x, y) > 10 else { return }\n','            guard hypot(x, y) > 10 else { return }\n            say("    goes \\(Int(x)) \\(Int(y)), pair \\(desk?.strip.pair == true)")\n'),
                  ('app/Drawer.swift','            DispatchQueue.main.async { [self] in drawer.expect(at: folder(), in: Double(pan.view?.bounds.width ?? 800)) }\n','            func told(_ when: String) { say("    \\(when): pull \\(pan.state.rawValue), \\(pan.numberOfTouches) fingers, page \\((desk?.strip.page?.canvas).map { "\\($0.panGestureRecognizer.state.rawValue) \\($0.isDecelerating) \\($0.isTracking)" } ?? "none")") }\n            told("lands")\n            DispatchQueue.main.async { [self] in\n                told("before the files")\n                drawer.expect(at: folder(), in: Double(pan.view?.bounds.width ?? 800))\n                DispatchQueue.main.async { told("after them") }\n            }\n'),
                  ('app/Drawer.swift','        private func ends(_ whole: Bool) {\n','        private func ends(_ whole: Bool) {\n            say("    ends \\(whole), pulls \\(pulls == true), \\(last.count) points")\n')):
        s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,b))

# "vault": the page of the places begins with the sign-in open, for its picture (try/vault.swift).
if os.path.exists('app/Keeping.swift'):
    p='app/Keeping.swift'; s=open(p).read(); a='@State private var entering = false'; assert s.count(a)==1; open(p,'w').write(s.replace(a,'@State private var entering = doors'))
