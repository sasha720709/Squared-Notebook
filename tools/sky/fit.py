"""Puts the check for iCloud (try/icloud.swift) into the prepared code of the app. python3 fit.py <folder with app/> <this branch>"""
import sys,re
W=sys.argv[1]+'/'; A=W+'app/'
def sub(f,pairs):
    p=A+f; s=open(p).read()
    for a,b in pairs:
        assert s.count(a)==1,(f,a,s.count(a)); s=s.replace(a,b)
    open(p,'w').write(s)
sub('Edits.swift',[("var ways = (-60...60).flatMap { y in","var ways: [CGPoint] = (-60...60).flatMap { (y: Int) -> [CGPoint] in")])
# Typed notes are open without a desk, since 1.1.
use = next(one for one in ('var inUse: Set<UUID> { writing.union(', 'var inUse: Set<UUID> { Set(') if one in open(W + 'app/Store.swift').read())
sub('Store.swift',[('        if new.changed < last { new.changed = Self.later(new.changed, than: last) }\n','        if !Sky.naive, new.changed < last { new.changed = Self.later(new.changed, than: last) }\n'),
  ('book.changed = Self.later(.now, than: max(book.changed, touched[id] ?? .distantPast))','book.changed = Sky.naive ? .now + Sky.clock : Self.later(.now + Sky.clock, than: max(book.changed, touched[id] ?? .distantPast))'),
  (use, use.replace('{ ', '{ Gadget.held ?? '))])
sub('ICloud.swift',[('here: true, up: true, clash:','here: Lazy.isHere(Sky.place.appending(path: name)), up: true, clash:')])
import os
if os.path.exists(A+'Subscription.swift'): sub('Subscription.swift',[('DateComponentsFormatter.localizedString(from: time, unitsStyle: .full)','"\\(time)"')])
s=open(sys.argv[2]+'/try/icloud.swift').read()
s=re.sub(r'^import (PencilKit|SwiftUI|UIKit)\n','',s,flags=re.M)
s='@testable import Apple; import Foundation; import Observation\n'+s
def one(a,b,n=1):
    global s
    assert s.count(a)==n,(a,s.count(a)); s=s.replace(a,b)
one('UserDefaults.standard.setPersistentDomain(kept, forName: Self.domain)','Pocket.fill(kept)')
one('kept = UserDefaults.standard.persistentDomain(forName: Self.domain) ?? [:]','kept = Pocket.all()')
one('    private static var domain: String { Bundle.main.bundleIdentifier! }\n','')
# What comes from the others is only a name at first.
one('                if here == old || here == nil { copy(file, server, mine) }','                if here == old || here == nil { copy(file, server, mine); if there != nil { Lazy.new(mine.appending(path: file)) } }')
one('if won { copy(file, mine, server) } else { copy(file, server, mine) }','if won { copy(file, mine, server) } else { copy(file, server, mine); Lazy.new(mine.appending(path: file)) }')
# A round that had to wait for something is followed by others, as iCloud's list says that it has come.
one('        if Self.sky { await (Self.onDrive ? drive : icloud).sync()?.value }\n','''        if Self.sky { await (Self.onDrive ? drive : icloud).sync()?.value }
        var rounds = 0
        while Lazy.on, Lazy.waits(Sky.place.path), rounds < 30 {
            Lazy.arrive(Sky.place.path, all: rounds > 8)
            await icloud.sync()?.value
            rounds += 1
        }
''')
one('start.timeIntervalSinceNow > -390','start.timeIntervalSinceNow > -Double(CommandLine.arguments.compactMap { $0.hasPrefix("for=") ? Double($0.dropFirst(4)) : nil }.first ?? 45)')
one('where start.timeIntervalSinceNow > -170','where start.timeIntervalSinceNow > -20')
one('where mid.timeIntervalSinceNow > -150','where mid.timeIntervalSinceNow > -15')
one('        await turn(0) { write($0, $0.store.add("Physics", in: nil).id) }\n','''        await turn(0) { gadget in
            let id = gadget.store.add("Physics", in: nil).id
            if weather != .old, weather != .back { Behind.lay(gadget, id) }
            write(gadget, id)
        }
''')
one('            shelves.append(shelf)\n','''            shelves.append(shelf)
            if weather != .old, weather != .back { faults += Behind.wrong(gadget).map { "device \\(index): \\($0)" } }
''')
open(A+'Check.swift','w').write(s)
# The same with a pretend Google Drive. Its pictures are left out.
s=open(sys.argv[2]+'/try/drive.swift').read()
s=re.sub(r'^import (PencilKit|SwiftUI|UIKit)\n','',s,flags=re.M)
s='@testable import Apple; import Foundation; import FoundationNetworking; import Observation\n'+s
one('        if CommandLine.arguments.contains("look") { return await looks() }\n','')
a=s.index('    /// The page in the settings: in iCloud, on the way to Drive'); b=s.index('    /// From iCloud to Drive, and back.'); s=s[:a]+s[b:]
open(A+'CheckDrive.swift','w').write(s)
open(A+'Harness.swift','w').write(open(sys.argv[2]+'/tools/sky/Harness.swift').read())
# A file that is written here is here, and one that is read before it has come is noted.
p=A+'ICloud.swift'; s=open(p).read()
one('found = Result { try Data(contentsOf: url) }','Lazy.read(url); found = Result { try Data(contentsOf: url) }')
one('do { try data.write(to: url, options: .atomic) } catch { failed = error }','Lazy.mine(url); do { try data.write(to: url, options: .atomic) } catch { failed = error }')
open(p,'w').write(s)
p=A+'SquaredApp.swift'; s=open(p).read(); one('@main\n',''); open(p,'w').write(s)
# Nothing measures words here.
p=A+'Things.swift'; s=open(p).read().replace('    private func high(','    func high(')
# How much room words take is made up.
one('    func high(_ size: Double) -> Double {\n','    func high(_ size: Double) -> Double { let w = max(1, Int(room.width / size * 2)); return size * 1.2 * Double(words.split(separator: "\\n", omittingEmptySubsequences: false).reduce(0) { $0 + max(1, ($1.count + w - 1) / w) }) }\n    private func highest(_ size: Double) -> Double {\n'); open(p,'w').write(s)
