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
# The same where a view with an open step for undo isn't taken (since build 242).
for a,b in (('        let empty = ink.strokes.isEmpty\n        // One that was put','        if Leaf.mode == 0 { return spare.popLast() ?? made() }\n        let empty = ink.strokes.isEmpty\n        // One that was put'),
            (' else { return PageView() }\n        return spare.remove(at: index)\n    }\n',' else { return made() }\n        return spare.remove(at: index)\n    }\n\n    private func made() -> PageView {\n        let begun = CACurrentMediaTime()\n        defer { (Leaf.made, Leaf.making) = (Leaf.made + 1, Leaf.making + CACurrentMediaTime() - begun) }\n        return PageView()\n    }\n')):
    s=s.replace(a,b)
assert s.count('private func made() -> PageView')==1 and s.count('if Leaf.mode == 0 { return')==1, 'StripView.canvas(for:) has changed'
open(p,'w').write(s)

# These Macs have "Reduce motion" switched on. Here it should jump as on an iPad.
p='app/Welcome.swift'
if os.path.exists(p):
    s=open(p).read(); a='@Environment(\\.accessibilityReduceMotion) private var still'
    assert s.count(a)==2; open(p,'w').write(s.replace(a,'private var still: Bool { false }'))

p='app/Upward.swift'; s=open(p).read() if os.path.exists(p) else ''
if 'var calm' in s: open(p,'w').write(s.replace('@Environment(\\.accessibilityReduceMotion) private var calm','private var calm: Bool { false }'))
# On a Mac a tile is now and then lifted as soon as a finger comes down, and then the swipe is lost to that. An iPad waits
# for half a second. So nothing can be lifted here while swipes are tried; with "lifted" it can (try/moodle.swift).
l='app/LibraryView.swift'; t=open(l).read()
for a in ('        .draggable(on == true ? selected.map','                    .draggable(Item.folder(id).id)'):
    if t.count(a)==1: t=t.replace(a,a.replace('.draggable(','.lifted('))
open(l,'w').write(t)
l='app/Homework.swift'; t=open(l).read() if os.path.exists(l) else ''
if t.count('        .onDrag {\n')==1: open(l,'w').write(t.replace('        .onDrag {\n','        .lifted {\n'))
# All homework is shown from the beginning, as if "Show all" had been tapped (Campus.whole, try/moodle.swift).
t=open(l).read() if os.path.exists(l) else ''; a='    @State private var all = false\n    @State private var pick: Pick?\n'
if t.count(a)==1: open(l,'w').write(t.replace(a,a.replace('= false','= Campus.whole')))
# "often": what the app knows of a swipe when it has to decide.
s=open(p).read() if os.path.exists(p) else ''
for a,b in (('            let speed = pan.velocity(in: nil)\n','            let speed = pan.velocity(in: nil)\n            if CommandLine.arguments.contains("often") { say("    begin? after \\(time), speed \\(speed), way \\(pan.translation(in: nil)), on \\(on)") }\n'),
            ('        /// The scrolling waits until it is clear','''        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            if CommandLine.arguments.contains("often") { told("together with \\(type(of: other)) on \\(other.view.map { "\\(type(of: $0))" } ?? "no view"), \\(other.state.rawValue)?") }
            return CommandLine.arguments.contains("both")
        }
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            if CommandLine.arguments.contains("often") { told("only after \\(type(of: other)) on \\(other.view.map { "\\(type(of: $0))" } ?? "no view"), \\(other.state.rawValue)?") }
            return false
        }

        /// The scrolling waits until it is clear'''),
            ('        let pan = UIPanGestureRecognizer()\n','        let pan = CommandLine.arguments.contains("often") ? ToldPan() : UIPanGestureRecognizer()\n        if CommandLine.arguments.contains("often") { told("made, towards \\(sign), on \\(on)") }\n'),
            ('        (context.coordinator.sign, context.coordinator.on, context.coordinator.lands) = (sign, on, lands)\n','        if CommandLine.arguments.contains("often") { told("brought up to date, towards \\(sign), on \\(on), state \\(pan.state.rawValue), touches \\(pan.numberOfTouches)") }\n        (context.coordinator.sign, context.coordinator.on, context.coordinator.lands) = (sign, on, lands)\n'),
            ('            leaves(pan.state == .ended','            if CommandLine.arguments.contains("often") { say("    left: state \\(pan.state.rawValue), way \\(way), whole \\(whole), speed \\(speed), after \\(judge.time)") }\n            leaves(pan.state == .ended')):
    if s.count(a)==1: s=s.replace(a,b)
if s: open(p,'w').write(s)

# With "iphone" at the start, the app thinks that it is on one.
for p,a,b in (('app/Kit.swift','static let here = UIDevice.current.userInterfaceIdiom == .phone','nonisolated(unsafe) static var here = CommandLine.arguments.contains("iphone")'),
              ('app/LibraryView.swift','static let pad = UIDevice.current.userInterfaceIdiom == .pad','static let pad = !CommandLine.arguments.contains("iphone")')):
    s=open(p).read(); assert s.count(a)==1; open(p,'w').write(s.replace(a,b))

# "move notability": the page opens with the steps for Notability.
p='app/GoodNotes.swift'; s=open(p).read(); a='@State private var from = From.goodnotes'
if s.count(a)==1: open(p,'w').write(s.replace(a,'@State private var from = CommandLine.arguments.contains("notability") ? From.notability : From.goodnotes'))

# "key": as if somebody had saved a key for Claude. "earlier": on an iPhone the earlier answers are out.
p='app/Chat.swift'; s=open(p).read(); a='    static func kept(_ provider: Provider) -> String? {\n'
assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'        if CommandLine.arguments.contains("flow") { return "sk-none" }\n        if CommandLine.arguments.contains("key") { return provider == .claude ? "sk-ant-none" : nil }\n'))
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

# "icloud" and "drive": pretend clouds that several pretend devices share (try/icloud.swift, try/drive.swift).
exec(open('try/saving.py' if os.path.exists('app/Keeper.swift') else 'try/saving-icloud.py').read())
# Clocks that are wrong, and the dates of notebooks as they were while a clock could set them back.
p='app/Store.swift'; s=open(p).read()
for a,b in (('        if new.changed < last { new.changed = Self.later(new.changed, than: last) }\n','        if !Sky.naive, new.changed < last { new.changed = Self.later(new.changed, than: last) }\n'),
            ('book.changed = Self.later(.now, than: max(book.changed, touched[id] ?? .distantPast))','book.changed = Sky.naive ? .now + Sky.clock : Self.later(.now + Sky.clock, than: max(book.changed, touched[id] ?? .distantPast))')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)

# "arrange over": the sheet "Appearance" opens the editor by itself, and behind every sign is a view that knows where it is.
p='app/Customize.swift'; s=open(p).read(); a=next(x for x in s.splitlines(True) if x.startswith('            .onAppear { First.shared.found(.customize)'))
assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'            .task { if CommandLine.arguments.contains("over") { try? await Task.sleep(for: .seconds(1.5)); arranging = true } }\n'))
p='app/TopBar.swift'; s=open(p).read(); a='        BarSign(item: item, size: size)\n            .background { if picked == item'
f=', folded: folded && item.spreads' if 'folded && item.spreads' in s else ''
a=a.replace('size: size)','size: size'+f+')')
assert s.count(a)==1; open(p,'w').write(s.replace(a,'        BarSign(item: item, size: size'+f+')\n            .background { Truth(item: item) }\n            .background { if picked == item'))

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
                    ('app/Remote.swift',[('URL(string: "https://mcp.open-write.app")','URL(string: Calls.on ? "https://nowhere.invalid" : "http://localhost:8787")'),
                                         ('.replacingOccurrences(of: "https:", with: "wss:")','.replacingOccurrences(of: "https:", with: "wss:").replacingOccurrences(of: "http:", with: "ws:")'),
                                         ('UIApplication.shared.applicationState == .background','(Calls.away || UIApplication.shared.applicationState == .background)'),
                                         ('    private(set) var linked = ','    var linked = '), ('    private(set) var on = ','    var on = '), ('    private func hangUp() {','    func hangUp() {'),
                                         ('secret: String? = nil) async throws -> [String: Any] {\n','secret: String? = nil) async throws -> [String: Any] {\n        if Calls.on { return try await Calls.answer(path, method) }\n')])):
        s=open(p).read()
        for a,b in pairs: assert s.count(a)==1, a; s=s.replace(a,b)
        open(p,'w').write(s)
    # "vault": requests get lost on the way (try/vault.swift).
    if os.path.exists('app/Vault.swift'):
        for p,pairs in (('app/Remote.swift',[('        let (data, answer) = try await URLSession.own.data(for: request), status = ','        try Net.before(request)\n        let (data, answer) = try await URLSession.own.data(for: request), status = '),
                                             ('        guard (200..<300).contains(status) else { throw Refused(status: status, said: data) }\n','        try Net.after(request, data)\n        guard (200..<300).contains(status) else { throw Refused(status: status, said: data) }\n')]),
                        ('app/Account.swift',[('    private(set) var pass = ','    var pass = ')]),
                        ('app/Store.swift',[('var inUse: Set<UUID> { Set(','var inUse: Set<UUID> { Gadget.held ?? Set(')])):
            s=open(p).read()
            for a,b in pairs: assert s.count(a)==1, a; s=s.replace(a,b)
            open(p,'w').write(s)
        # An app before build 243 sends what is written only after Claude's pictures, and never makes them once more: 0.
        p='app/Vault.swift'; s=open(p).read(); a='    nonisolated private static let drawn = '
        if s.count(a)==1: s=s.replace(a,'    nonisolated(unsafe) static var drawn = ')
        else: s+='\nextension Vault { nonisolated static var drawn: Int { get { 0 } set {} } }\n'
        open(p,'w').write(s)
    # The secret of this device is kept without a Keychain.
    p='app/Chat.swift'; s=open(p).read()
    for a,b in (('    var saved: String? {\n        var ask = query','    var saved: String? {\n        if name == "remote" || name == "account" { return Calls.secrets[name] }\n        var ask = query'),
                ('func save(_ secret: String?) -> Bool {\n','func save(_ secret: String?) -> Bool {\n        if name == "remote" || name == "account" { Calls.secrets[name] = secret; return true }\n')):
        assert s.count(a)==1, a; s=s.replace(a,b)
    open(p,'w').write(s)

# "extras": the dashes around what is circled can be seen.
p='app/PageView.swift'; s=open(p).read(); a='    private let line = CAShapeLayer()\n'
assert s.count(a)==1; open(p,'w').write(s.replace(a,a.replace('private ','')))

# "ring": what is circled can be seen, and every menu that is offered is noted (more/ring.swift).
if 'func circles' in open('app/PageView.swift').read():
    p='app/PageView.swift'; s=open(p).read()
    for a,b in (('    private struct Picked {','    struct Picked {'),('    private var picked: Picked?','    private(set) var picked: Picked?'),
                ('    private func present(_ name: String, at point: CGPoint) {\n','    private func present(_ name: String, at point: CGPoint) {\n        Offers.all.append((name, CACurrentMediaTime()))\n        say("  offered \\(name)")\n        if CommandLine.arguments.contains("unseen") { return }\n'),
                ('!UIAccessibility.isReduceMotionEnabled, let start','let start'), ('        if !Pen.plain, new.contains','        if Offers.numb, !Pen.plain, new.contains')):
        # Versions before build 220 have no light around the circle.
        assert s.count(a)==1 or 'func sweep' not in s, a; s=s.replace(a,b)
    open(p,'w').write(s)
    s=open(p).read(); a='        canvas.undo.registerUndo(withTarget: self) { page in'
    assert s.count(a)>3; open(p,'w').write(s.replace(a,'        let apart = CommandLine.arguments.contains("ring") || CommandLine.arguments.contains("ownhand")\n        if apart { canvas.undo.groupsByEvent = false; canvas.undo.beginUndoGrouping() }\n        defer { if apart { canvas.undo.endUndoGrouping() } }\n'+a))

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
                  ('app/Drawer.swift','        private func ends(_ whole: Bool) {\n','        private func ends(_ whole: Bool) {\n            say("    ends \\(whole), pulls \\(pulls == true), \\(last.count) points")\n')):
        s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,b))

# "vault": the page of the places begins with the sign-in open, for its picture (try/vault.swift).
if os.path.exists('app/Vault.swift'):
    p='app/Keeping.swift'; s=open(p).read(); a='@State private var entering = false'; assert s.count(a)==1; open(p,'w').write(s.replace(a,'@State private var entering = doors'))
    p='app/Google.swift'; s=open(p).read(); a='static var ready: Bool { '; assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'CommandLine.arguments.contains("doors") || '))

# What is counted never reaches the real server from here, and "tally" lets days go by (try/tally.swift).
p='app/Tally.swift'
if os.path.exists(p):
    s=open(p).read()
    for a,b,n in (('for: .now)','for: clock)',3),('Date.now >= midnight','clock >= midnight',1),('URLSession.own.data(for: request)','Tally.answer(request)',1)): assert s.count(a)==n, a; s=s.replace(a,b)
    open(p,'w').write(s.replace('private struct','struct').replace('private static','static'))
else: open('app/Try-tally.swift','w').write('extension Try { func tally() async {} }\n')

# "edition": the app as it is in the App Store, without what only testers get.
p='app/Edition.swift'
if os.path.exists(p):
    s=open(p).read(); a='as? Bool ?? false'; assert s.count(a)==1; open(p,'w').write(s.replace(a,'as? Bool ?? CommandLine.arguments.contains("edition")'))

# "talk": there is no microphone here, so the check plays one (try/talk.swift).
if os.path.exists('app/Talk.swift'):
    p='app/Voice.swift'; s=open(p).read()
    for a,b in (('private(set) var state = State.off','var state = State.off'),('private(set) var levels','var levels')):
        assert s.count(a)==1, a; s=s.replace(a,b)
    # "talk touch": it listens a moment after it was asked, and then this was said.
    begin='''
        if CommandLine.arguments.contains("talk") {
            guard CommandLine.arguments.contains("touch") else { return }
            try? await Task.sleep(for: .milliseconds(120))
            (state, levels) = (.listening, [0.4, 0.6, 0.5])
            return
        }
'''
    for a,b in (('    func start(_ terms: [String] = []) async {\n',begin),('    func finish(_ terms: [String]) async -> String? {\n','''
        if CommandLine.arguments.contains("talk") { defer { state = .off }; return state == .listening ? "Where is Optics?" : nil }
''')):
        assert s.count(a)==1, a; s=s.replace(a,a+b)
    open(p,'w').write(s)
    p='app/Talk.swift'; s=open(p).read(); a='    init() { chat.away'; assert s.count(a)==1; open(p,'w').write(s.replace(a,'    static var last: Talk?\n'+a))
    # Who takes the finger from the button.
    s=open(p).read()
    for a,b in (('            super.reset()\n            guard touch != nil else { return }\n','            super.reset()\n            guard touch != nil else { return }\n            say("    the touch is gone without a word, state \\(state.rawValue), view \\(view?.window == nil ? "away" : "there"): " + Thread.callStackSymbols.dropFirst(1).prefix(14).map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).prefix(3).joined(separator: " ").prefix(90) }.joined(separator: " < "))\n'),
                ('            (self.touch, state) = (nil, .cancelled)\n','            say("    the touch is cancelled: " + Thread.callStackSymbols.dropFirst(1).prefix(14).map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).prefix(3).joined(separator: " ").prefix(90) }.joined(separator: " < "))\n            (self.touch, state) = (nil, .cancelled)\n')):
        if s.count(a)==1: s=s.replace(a,b)
        else: print('nothing to listen to in Talk.swift')
    open(p,'w').write(s)
    p='app/LibraryView.swift'; s=open(p).read(); a='            .environment(talk)\n'; assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'            .onAppear { Talk.last = talk }\n'))
else: open('app/Try-talk.swift','w').write('extension Try { func talking() async {} }\n')

# "vault pays": there is no App Store here, so the check says what somebody has bought.
p='app/Subscription.swift'
if os.path.exists(p):
    s=open(p).read()
    for a,b in (('private static let open = ','static var made: String?\n    private static let open = '),('private(set) var paid = false','var paid = false'),('private(set) var proof: String?','var proof: String?'),
                ('        for await one in Transaction.currentEntitlements {','        found = Self.made\n        if CommandLine.arguments.contains("vault") { (paid, looked) = (found != nil, true); let new = found != nil && found != proof; proof = found; if new { Vault.shared.sync() }; return }\n        for await one in Transaction.currentEntitlements {')):
        assert s.count(a)==1, a; s=s.replace(a,b)
    open(p,'w').write(s)
else:
    p='app/Try-vault.swift'
    if os.path.exists('app/Vault.swift'):
        s=open(p).read(); i=s.index('    /// "vault pays"'); j=s.index('    // MARK: Everything at once'); open(p,'w').write(s[:i]+'    private func pays() async {}\n\n'+s[j:])

# "tailor": what Claude did from outside can be made up.
if os.path.exists('app/Tailor.swift'):
    p='app/Remote.swift'; s=open(p).read(); a='    private(set) var deeds: [Deed] = []'
    assert s.count(a)==1; open(p,'w').write(s.replace(a,'    var deeds: [Deed] = []'))
else: open('app/Try-tailor.swift','w').write('extension Try { func tailor() async {} }\n')

# "extras": what hangs from the new buttons, drawn by itself (try/extras.swift).
if os.path.exists('app/Countdown.swift'):
    for p,a in (('app/Countdown.swift','private struct TimerChoices'),('app/Tools.swift','private struct TapeChoices')):
        s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,a[8:]))
    p='app/PageView.swift'; s=open(p).read()
    for a in ('private var raised: Set<UUID>','private var held: UUID?'):
        assert s.count(a)==1, a; s=s.replace(a,a[8:])
    open(p,'w').write(s)
else: open('app/Try-extras.swift','w').write('extension Try { func extras() async {} }\n')

# "comments": its signs and the words in its card.
if os.path.exists('app/Comment.swift'):
    for p,a in (('app/PageView.swift','private var pinViews:'),('app/Comment.swift','private var words: String\n    private let save')):
        s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,a[8:]))
else: open('app/Try-comments.swift','w').write('extension Try { func comments() async {} }\n')

# "menu beside": behind every tile and behind the left menu is a view that knows where it is.
for p,a,n in (('app/Tiles.swift','                            tile\n','tile'),('app/Home.swift','                side\n                    .frame(width: wide)\n','menu itself')):
    s=open(p).read(); assert s.count(a)==1, a; open(p,'w').write(s.replace(a,a+'.background { if CommandLine.arguments.contains("beside") { Behind(name: "'+n+'") } }\n'))

# "moodle": a pretend university answers (try/moodle.swift). The Keychain isn't open to this program.
p='app/Moodle.swift'; s=open(p).read(); s=s.replace('Self.ticket.saved','Campus.token').replace('Self.ticket.save(nil)','Campus.token = nil')
a='    func signOut() {'; assert s.count(a)==1
open(p,'w').write(s.replace(a,'    func pretend() { signed = true }\n    static func trial(_ place: School) async throws -> (School, Site, [Door]) { let site = try await site(place); return (place, site, doors(site, place)) }\n\n'+a))
p='app/SquaredApp.swift'; s=open(p).read(); a='        way.urlCache = nil\n'; assert s.count(a)==1
open(p,'w').write(s.replace(a,a+'        way.protocolClasses = [Campus.self, Cable.self, RambleNet.self] + (way.protocolClasses ?? [])\n'))
# "ramble": a download of a private AI meets a bad network too.
p='app/Qwen.swift'; s=open(p).read(); a='        kind.urlCache = nil\n'; assert s.count(a)==1
open(p,'w').write(s.replace(a,a+'        kind.protocolClasses = [RambleNet.self] + (kind.protocolClasses ?? [])\n'))
# Coming back from another app is played: the system's own notification upsets the system when it was never away.
p='app/Hands.swift'; s=open(p).read(); a='forName: UIApplication.willEnterForegroundNotification'
if a in s: assert s.count(a)==1; open(p,'w').write(s.replace(a,'forName: Notification.Name("came back")'))

p='app/PageView.swift'; s=open(p).read()
for a in ('private func write(_ thing: Thing, _ cell','private func hold(_ id: UUID)','private var writing: (thing'):
    assert s.count(a)==1,a; s=s.replace(a,a.replace('private ',''))
open(p,'w').write(s)

# Since the pages of a PDF are "leaves" that any thread may draw, the checks that draw a page of their own wrap it.
if 'final class Leaf' in open('app/Papers.swift').read():
    for p,a,b in (('app/Try-moodle.swift','Papers.image(sheets!.page(at: page)!.pageRef!,','Papers.image(Papers.Leaf(sheets!.page(at: page)!.pageRef!),'),('app/Try-soaks.swift','Papers.image(page, CGSize','Papers.image(Papers.Leaf(page), CGSize')):
        s=open(p).read(); open(p,'w').write(s.replace(a,b))
# What the menu of a selection does.
p='app/PageView.swift'; s=open(p).read()
if 'private func copyPicked()' in s: open(p,'w').write(s.replace('private func copyPicked()','func copyPicked()'))
# A page that goes away beside the main thread may close the app.
p='app/PageView.swift'; s=open(p).read(); a='deinit { early?.withLock { $0 = true } }'
if a in s: assert s.count(a)==1; open(p,'w').write(s.replace(a,'deinit { early?.withLock { $0 = true }; if !Thread.isMainThread { wrong += 1; say("WRONG a page went away beside the main thread") } }'))

# "stuck": what keeps the pages from being turned, the buttons from coming back, or the next touch from writing.
p='app/PageView.swift'; s=open(p).read()
open(p,'w').write(s+'''
extension PageView {
    var clasps: Bool { held != nil }
    /// - Parameter gripped: something is in the hand, maybe on another page. Then none of them moves, as it should be.
    func leftovers(_ gripped: Bool) -> [String] {
        var all: [String] = []
        if using { all.append("a line still isn't over") }
        if works { all.append("a touch still isn't over") }
        if sketch.superview != nil { all.append("the outline of a shape is still there") }
        if ring.path != nil { all.append("the circle of the eraser is still there") }
        if rubbed != nil { all.append("the eraser still remembers its ink") }
        guard held == nil else { return all }
        if writing != nil { all.append("words are still being written") }
        if holder.superview != nil { all.append("the frame is still there") }
        guard !gripped else { return all }
        if !canvas.isScrollEnabled { all.append("the page can't be moved") }
        if !canvas.panGestureRecognizer.isEnabled { all.append("no finger moves the page") }
        if canvas.pinchGestureRecognizer?.isEnabled == false { all.append("no fingers zoom the page") }
        return all
    }
}
''')
p='app/StripView.swift'; s=open(p).read()
open(p,'w').write(s+'''
extension StripView {
    var hands: [PageView] { views.values.filter(\\.clasps) }
    var locks: [String] {
        var all: [String] = []
        if desk?.writing == true { all.append("the buttons stay away") }
        if gripped, hands.isEmpty { all.append("something seems to be in the hand") }
        if !gripped, !hands.isEmpty { all.append("what is in the hand doesn't hold the pages") }
        if hands.count > 1 { all.append("two pages have something in the hand") }
        if let one = hands.first, one !== page { all.append("the page with something in the hand isn't the open one") }
        if !gripped, !down, !board {
            if !scroll.isScrollEnabled { all.append("the pages can't be turned") }
            if !scroll.panGestureRecognizer.isEnabled { all.append("no swipe turns the pages") }
        }
        return all + Set(views.values.flatMap { $0.leftovers(gripped) }).sorted()
    }
}
''')

# The pages of a PDF in the library (try/reader.swift).
p='app/DocumentView.swift'; s=open(p).read() if os.path.exists(p) else ''
if 'final class ReaderView' in s:
    for a,b in (('    private let sheet = UIView()\n    private var pages: [Papers.Leaf]','    let sheet = UIView()\n    private var pages: [Papers.Leaf]'),
                ('    private var places: [CGRect] = []\n','    private(set) var places: [CGRect] = []\n'),
                ('    private var near: [Int: Side] = [:]\n','    private(set) var near: [Int: Side] = [:]\n'),
                ('    private weak var marked: Side?\n','    private(set) weak var marked: Side?\n'),
                ('    private var reading: (page','    var reading: (page'),
                ('    private func go(to page: Int, _ part','    func go(to page: Int, _ part'),
                ('    private var fit = 1.0, room','    private(set) var fit = 1.0, room'),
                ('    private func drop() {','    func drop() {'),
                ('    private final class Words:','    final class Words:'),
                ('    private enum Goal {','    enum Goal {'),
                ('    private final class Side: UIView {','    final class Side: UIView {')):
        assert s.count(a)==1, a
        s=s.replace(a,b)
    open(p,'w').write(s)

# "pieces": what is there of a page, and with "apple" the tiles that it had until build 238 (try/pieces.swift).
p='app/PrintView.swift'
if os.path.exists(p):
    s=open(p).read(); a='final class PrintView: UIView {'
    assert s.count(a)==1
    open(p,'w').write(s.replace(a,'class PrintView: UIView {')+'''
extension PrintView {
    static func made() -> PrintView { CommandLine.arguments.contains("apple") ? OldPrint() : PrintView() }
    static var living: Int { all.filter { $0.view != nil }.count }
    /// Whether everything that is seen is there, as sharp as it has to be.
    var sharp: Bool {
        guard let net, !seen.isNull else { return false }
        return abs(near / net.scale - 1) < 0.003 && old.isEmpty && net.spots(seen).allSatisfy { pieces[$0] != nil }
    }
    var parts: Int { pieces.count + old.count }
}
''')
    for p,a,b in (('app/PageView.swift','    private let print = PrintView()','    private let print = PrintView.made()'),('app/DocumentView.swift','tiles = PrintView()','tiles = PrintView.made()')):
        s=open(p).read(); assert s.count(a)==1,a; open(p,'w').write(s.replace(a,b))
    p='app/PageView.swift'; s=open(p).read(); open(p,'w').write(s+'\nextension PageView { var leaf: PrintView { print } }\n')

# What was chosen for the AI has a file of its own only after build 241 (try/icloud.swift). Older apps keep nothing of it.
p='app/Setup.swift'
if os.path.exists(p):
    s=open(p).read()
    if 'aiPlace' not in s: open(p,'w').write(s+'\nextension Setup {\n    static let aiPlace = place + "-AI"\n    static func here(_ place: String) -> [String: Any] { place == Self.place ? here : [:] }\n}\n')
