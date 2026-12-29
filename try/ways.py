# The old order for comparison: way 1 puts the ink in before the zoom.
p='app/PageView.swift'; s=open(p).read()
a='''        if fitted != .zero { measure() }
        loose = true
'''
assert s.count(a)==1
s=s.replace(a,a+'        if fillWay == 1 { set(drawing) }\n')
a='''        defer {
            set(drawing)
'''
assert s.count(a)==1
s=s.replace(a,'''        defer {
            if fillWay != 1 { set(drawing) }
''')
s=s.replace('final class PageView:','nonisolated(unsafe) var fillWay = 0\nfinal class PageView:',1)
open(p,'w').write(s)
