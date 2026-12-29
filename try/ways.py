
# Different ways to give a canvas that is used again its new ink.
p='app/StripView.swift'; s=open(p).read()
a='''        view.removeFromSuperview()
        if down { ready[view.id] = view.canvas.drawing }
'''
assert s.count(a)==1
s=s.replace(a,'''        let old = view.canvas.drawing
        if fillWay == 1 || fillWay == 5 { view.canvas.drawing = PKDrawing() }
        view.removeFromSuperview()
        if down { ready[view.id] = old }
''')
a='''            hand(view)
        } else {
            useTool()
        }
        zoomed(view)
    }
'''
assert s.count(a)==1
s=s.replace(a,'''            hand(view)
        } else {
            useTool()
        }
        zoomed(view)
        if fillWay == 2 || fillWay == 5 { view.fill(ink) }
        if fillWay == 3 { DispatchQueue.main.async { view.canvas.drawing = view.canvas.drawing } }
        if fillWay == 6 { view.canvas.removeFromSuperview(); view.addSubview(view.canvas) }
    }
''')
if 'spare.popLast() ?? PageView()' in s: s=s.replace('spare.popLast() ?? PageView()','(fillWay == 4 ? nil : spare.popLast()) ?? PageView()')
s=s.replace('final class StripView:','nonisolated(unsafe) var fillWay = 0\nfinal class StripView:',1)
open(p,'w').write(s)
p='app/PageView.swift'; s=open(p).read()
a='''        if fitted != .zero { measure() }
        set(drawing)
        canvas.undo.removeAllActions()
'''
assert s.count(a)==1
s=s.replace(a,'''        if fitted != .zero { measure() }
        if fillWay != 2 && fillWay != 5 { set(drawing) }
        canvas.undo.removeAllActions()
''')
a='    private func cut(to size: CGSize) {'
assert s.count(a)==1
s=s.replace(a,'    func fill(_ drawing: PKDrawing) { set(drawing) }\n\n'+a)
open(p,'w').write(s)
