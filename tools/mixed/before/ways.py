# "icloud": a folder that several pretend devices share stands in for the user's iCloud (try/icloud.swift).
p='app/ICloud.swift'; s=open(p).read()
for a,b in (('    private func ready() async throws -> Bool {\n','''    private func ready() async throws -> Bool {
        if CommandLine.arguments.contains("icloud"), Sky.on {
            if query == nil {
                try FileManager.default.createDirectory(at: Sky.place, withIntermediateDirectories: true)
                (place, reachable, query) = (Sky.place, true, NSMetadataQuery())
            }
            since = Sky.since
            return true
        }
'''),
            ('    private func look() {\n','''    private func look() {
        if CommandLine.arguments.contains("icloud"), Sky.on {
            (list, done) = ([:], [:])
            for name in Sky.files { list[name.replacingOccurrences(of: "~", with: "/")] = Spot(url: Sky.place.appending(path: name), date: Sky.date(name), here: true, up: true, clash: !Sky.versions(Sky.place.appending(path: name)).isEmpty) }
            return
        }
'''),
            ('NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []','Sky.versions(url)'),
            ('try NSFileVersion.removeOtherVersionsOfItem(at: url)','Sky.forget(url)'),
            ('    private static let me = String(Data((UIDevice.current.identifierForVendor ?? UUID()).uuidString.utf8).sum.prefix(8))','    private static var me: String { Gadget.now?.name ?? "" }'),
            ('guard let news = new.writers, let olds = old.writers else','guard !Sky.blind, let news = new.writers, let olds = old.writers else'),
            ('        guard state.writers?[key] != nil ||','        guard !Sky.blind, state.writers?[key] != nil ||'),
            ('    private func stop() {\n','    func stop() {\n')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
# Clocks that are wrong, and the dates of notebooks as they were while a clock could set them back.
p='app/Store.swift'; s=open(p).read()
for a,b in (('        if new.changed < last { new.changed = Self.later(new.changed, than: last) }\n','        if !Sky.naive, new.changed < last { new.changed = Self.later(new.changed, than: last) }\n'),
            ('book.changed = Self.later(.now, than: max(book.changed, touched[id] ?? .distantPast))','book.changed = Sky.naive ? .now + Sky.clock : Self.later(.now + Sky.clock, than: max(book.changed, touched[id] ?? .distantPast))')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
