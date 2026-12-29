# Writes down what PencilKit puts on a canvas, to find what draws the shadow of the Pencil.
p='SquaredNotebook/PageView.swift'; s=open(p).read()
s=s.replace("""        super.layoutSubviews()
        calm()
""","""        super.layoutSubviews()
        calm()
        Probe.once(self)
""",1)+"""
import ObjectiveC
enum Probe {
    static var done = false
    static func once(_ canvas: UIView) {
        guard !done else { return }; done = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            var out = "ranges pen \\(PKInkingTool.InkType.pen.validWidthRange) \\(PKInkingTool.InkType.pen.defaultWidth) mono \\(PKInkingTool.InkType.monoline.validWidthRange) \\(PKInkingTool.InkType.monoline.defaultWidth) fountain \\(PKInkingTool.InkType.fountainPen.validWidthRange) \\(PKInkingTool.InkType.fountainPen.defaultWidth)\\n"
            func go(_ v: UIView, _ d: Int) {
                let pad = String(repeating: "  ", count: d)
                out += pad + NSStringFromClass(type(of: v)) + "\\n"
                for g in v.gestureRecognizers ?? [] { out += pad + "  g " + NSStringFromClass(type(of: g)) + " \\(g.isEnabled)\\n" }
                for i in v.interactions { out += pad + "  i " + NSStringFromClass(type(of: i)) + "\\n" }
                for s in v.subviews { go(s, d + 1) }
            }
            go(canvas.window ?? canvas, 0)
            for name in ["PKCanvasView", "PKTiledView", "PKHoverController", "PKHoverSettings", "PKToolShadowView", "PKPencilShadowView", "PKDrawingGestureRecognizer", "PKTiledCanvasView", "PKMetalView", "PKController", "PKPencilObserverInteraction", "PKPencilHoverInteraction"] {
                guard let c = NSClassFromString(name) else { continue }
                out += "class " + name + "\\n"
                var m: UInt32 = 0
                if let methods = class_copyMethodList(c, &m) { for j in 0..<Int(m) { let s = NSStringFromSelector(method_getName(methods[j])); if s.lowercased().contains("hover") || s.lowercased().contains("shadow") { out += name + " " + s + "\\n" } } }
            }
            var k: UInt32 = 0
            if let image = class_getImageName(PKCanvasView.self), let names = objc_copyClassNamesForImage(image, &k) { for x in 0..<Int(k) { let s = String(cString: names[x]); if s.contains("Hover") || s.contains("Shadow") { out += "in image " + s + "\\n" } } }
            try? out.write(toFile: "/tmp/shots/probe.txt", atomically: true, encoding: .utf8)
        }
    }
}
"""
open(p,'w').write(s)
