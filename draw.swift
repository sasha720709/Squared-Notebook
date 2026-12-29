import AppKit
let names = ["pencil.tip", "highlighter", "eraser", "lasso", "rectangle.dashed", "pencil", "eraser.fill", "paintbrush.pointed", "square.grid.3x3", "squareshape.split.3x3", "sidebar.left", "scribble"]
let cell = 200.0, columns = 6
let kinds = 2
let size = NSSize(width: cell * Double(columns), height: cell * Double((names.count / columns) * kinds))
let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: map)
NSColor.white.setFill()
NSRect(origin: .zero, size: size).fill()
for (index, name) in names.enumerated() {
    for kind in 0..<kinds {
        var set = NSImage.SymbolConfiguration(pointSize: 120, weight: .medium)
        set = set.applying(kind == 0 ? .init(paletteColors: [.black]) : .init(paletteColors: [.black, .red, .blue]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(set) else { print("none", name); continue }
        let box = NSRect(x: Double(index % columns) * cell, y: size.height - Double((index / columns) * kinds + kind + 1) * cell, width: cell, height: cell)
        let at = NSRect(x: box.midX - image.size.width / 2, y: box.midY - image.size.height / 2, width: image.size.width, height: image.size.height)
        image.draw(in: at)
        NSColor.gray.setStroke()
        NSBezierPath.stroke(at)
        if kind == 0 { print(name, image.size, image.alignmentRect) }
    }
}
let data = map.representation(using: .png, properties: [:])!.base64EncodedString()
print("PNG-BEGIN")
var rest = Substring(data)
while !rest.isEmpty { print("P:" + rest.prefix(4000)); rest = rest.dropFirst(4000) }
print("PNG-END")
