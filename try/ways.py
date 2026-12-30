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
