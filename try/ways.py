# The check looks at what is private in the app.
p='app/PageView.swift'; s=open(p).read()
for a,b in (('    private func wade(','    func wade('),('    private var trail =','    var trail ='),('    private var soaked =','    private(set) var soaked ='),('    private var sunk =','    private(set) var sunk =')):
    if a in s: s=s.replace(a,b)
open(p,'w').write(s)

