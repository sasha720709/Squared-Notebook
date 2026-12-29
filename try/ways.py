# How long does each step of waking a page take?
p='app/StripView.swift'; s=open(p).read()
def put(a,b):
    global s
    assert s.count(a)==1,(s.count(a),a)
    s=s.replace(a,b)
put('''        let view = spare.popLast() ?? PageView()
        view.strip = self
''','''        let began = CACurrentMediaTime(), new = spare.isEmpty
        var last = began
        func lap(_ name: String) { let now = CACurrentMediaTime(); laps[name, default: []].append((now - last) * 1000); last = now }
        let view = spare.popLast() ?? PageView()
        lap(new ? "wake: made" : "wake: used again")
        view.strip = self
''')
put('''        view.layoutIfNeeded()
        let print = desk?.print(id), ink = ready.removeValue(forKey: id) ?? Disk.queue.sync { Disk.drawing(book, id) }
''','''        view.layoutIfNeeded()
        lap("wake: added")
        let had = ready[id] != nil
        let print = desk?.print(id), ink = ready.removeValue(forKey: id) ?? Disk.queue.sync { Disk.drawing(book, id) }
        lap(had ? "wake: ink was ready" : "wake: ink from the disk")
''')
put('''        if down { arranging = false }
        view.slides(true)
        views[id] = view
        if down { hand(view) } else { useTool() }
        zoomed(view)
''','''        if down { arranging = false }
        lap("wake: load")
        view.slides(true)
        views[id] = view
        if down { hand(view) } else { useTool() }
        zoomed(view)
        lap("wake: tool")
        last = began
        lap("WAKE")
''')
put('''    private func retire(_ view: PageView) {
''','''    private func retire(_ view: PageView) {
        let began = CACurrentMediaTime()
        defer { laps["RETIRE", default: []].append((CACurrentMediaTime() - began) * 1000) }
''')
put('''    func moved(_ view: PageView) {
''','''    func moved(_ view: PageView) {
        let began = CACurrentMediaTime()
        defer { laps["MOVED", default: []].append((CACurrentMediaTime() - began) * 1000) }
''')
s=s.replace('final class StripView:','nonisolated(unsafe) var laps: [String: [Double]] = [:]\nfinal class StripView:',1)
open(p,'w').write(s)
