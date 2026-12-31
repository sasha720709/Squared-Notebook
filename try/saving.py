# For the app since its rules for saving are in Keeper.swift and Versions.swift, and Google Drive is a choice too. ways.py runs it.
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
HEED            return
        }
'''),
            ('(NSFileVersion.unresolvedConflictVersionsOfItem(at: spot.url) ?? [])','Sky.versions(spot.url)'),
            ('try NSFileVersion.removeOtherVersionsOfItem(at: url)','Sky.forget(url)')):
    assert s.count(a)==1, a; s=s.replace(a,b)
# Since our own cloud, a device says in iCloud when it keeps its notebooks somewhere else.
assert s.count('HEED')==1; s=s.replace('HEED','            try await heed()\n' if 'func heed()' in s else '')
open(p,'w').write(s)
# "drive": a pretend Google Drive (try/drive.swift).
p='app/Drive.swift'; s=open(p).read(); a='try await URLSession.own.data(for: request)'
assert s.count(a)==1; open(p,'w').write(s.replace(a,'try await (CommandLine.arguments.contains("drive") ? Heaven.answer(request) : URLSession.own.data(for: request))'))
p='app/Google.swift'; s=open(p).read()
for a,b in (('static var signedIn: Bool { ','static var signedIn: Bool { CommandLine.arguments.contains("drive") || '),('static var ready: Bool { ','static var ready: Bool { CommandLine.arguments.contains("drive") || '),('        if fresh { access = nil }\n','        if CommandLine.arguments.contains("drive") { return "pass" }\n        if fresh { access = nil }\n')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
# Which version came out of which is told in a file of its own since there are several clouds.
p='app/Versions.swift'; s=open(p).read()
for a,b in (('    private static let me = String(Data((UIDevice.current.identifierForVendor ?? UUID()).uuidString.utf8).sum.prefix(8))','    private static var me: String { Gadget.now?.name ?? "" }'),
            ('guard let news = new.writers, let olds = old.writers else','guard !Sky.blind, let news = new.writers, let olds = old.writers else'),
            ('        guard state.writers[key] != nil ||','        guard !Sky.blind, state.writers[key] != nil ||')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
# A device that was put away is closed, so nothing of it goes on. With "quick", what waits for seconds waits for thousandths.
p='app/Keeper.swift'; s=open(p).read()
for a,b in (('    private(set) var on: Bool\n','    var on: Bool\n'),('    @ObservationIgnored private var run: Task<Void, Never>?','    @ObservationIgnored var run: Task<Void, Never>?'),
            ('            try? await Task.sleep(for: .seconds(seconds))\n','            try? await Task.sleep(for: .seconds(seconds * Gadget.pace))\n'),
            ('            try Export.put(files, id)\n','            Gadget.writes(self, id)\n            try Export.put(files, id)\n')):
    assert s.count(a)==1, a; s=s.replace(a,b)
open(p,'w').write(s)
p='app/OnDrive.swift'; s=open(p).read(); a='try? await Task.sleep(for: .seconds(45))'
assert s.count(a)==1; open(p,'w').write(s.replace(a,'try? await Task.sleep(for: .seconds(Gadget.ear))'))
