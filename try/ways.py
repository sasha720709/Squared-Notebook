# The check looks at what is private in the app.
p='app/PageView.swift'; s=open(p).read()
for a,b in (('    private func wade(','    func wade('),('    private var trail =','    var trail ='),('    private var soaked =','    private(set) var soaked ='),('    private var sunk =','    private(set) var sunk =')):
    if a in s: s=s.replace(a,b)
open(p,'w').write(s)

# Parts of the gestures can be left out by a word at the start, to see what each of them does.
p='app/StripView.swift'; s=open(p).read()
for a,b in (('        stack.interactivePopGestureRecognizer?.require(toFail: scroll.panGestureRecognizer)','        if CommandLine.arguments.contains("freepop") { return }\n        stack.interactivePopGestureRecognizer?.require(toFail: scroll.panGestureRecognizer)'),
            ('        shares && gesture === panGestureRecognizer\n','        !CommandLine.arguments.contains("alone") && shares && gesture === panGestureRecognizer\n')):
    print(s.count(a), a.strip()[:60])
    s=s.replace(a,b)
open(p,'w').write(s)
