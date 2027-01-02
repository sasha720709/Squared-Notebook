"""fit.py <folder>: 1.0.1, or another version before the cloud, with the check for iCloud in it."""
import sys,re
W=sys.argv[1]+'/'; A=W+'app/'
def sub(f,pairs):
    p=A+f; s=open(p).read()
    for a,b in pairs:
        assert s.count(a)==1,(f,a,s.count(a)); s=s.replace(a,b)
    open(p,'w').write(s)
import os, pathlib
HERE=pathlib.Path(__file__).resolve().parent
os.chdir(W)
exec((HERE/'ways.py').read_text())
sub('Store.swift',[])
sub('ICloud.swift',[('here: true, up: true, clash:','here: Lazy.isHere(Sky.place.appending(path: name)), up: true, clash:')])
s=(HERE/'icloud.swift').read_text()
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
one('        await icloud.sync()?.value\n','''        await icloud.sync()?.value
        var rounds = 0
        while Lazy.on, Lazy.waits(Sky.place.path), rounds < 30 {
            Lazy.arrive(Sky.place.path, all: rounds > 8)
            await icloud.sync()?.value
            rounds += 1
        }
''')
one('private func storm(','func storm('); one('private enum Weather','enum Weather')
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
open(A+'Harness.swift','w').write((HERE/'Harness.swift').read_text())
# A file that is written here is here, and one that is read before it has come is noted.
p=A+'ICloud.swift'; s=open(p).read()
one('found = Result { try Data(contentsOf: url) }','Lazy.read(url); found = Result { try Data(contentsOf: url) }')
one('do { try data.write(to: url, options: .atomic) } catch { failed = error }','Lazy.mine(url); do { try data.write(to: url, options: .atomic) } catch { failed = error }')
open(p,'w').write(s)
p=A+'SquaredApp.swift'; s=open(p).read(); one('@main\n',''); open(p,'w').write(s)
# Nothing measures words here.
p=A+'Things.swift'; s=open(p).read(); one('    private func high(_ size: Double) -> Double {\n','    private func high(_ size: Double) -> Double { size * 1.2 }\n    private func highest(_ size: Double) -> Double {\n'); open(p,'w').write(s)
