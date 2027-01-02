import AppKit
// The upper 48 points of a picture of the screen, small enough for the log.
let path = CommandLine.arguments[1], name = CommandLine.arguments[2]
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!, image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let top = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 96))!
let data = NSBitmapImageRep(cgImage: top).representation(using: .jpeg, properties: [.compressionFactor: 0.8])!
print("Z T size \(image.width) \(image.height) \(data.count)")
print("P: begin " + name)
var text = data.base64EncodedString()
while !text.isEmpty { print("P:" + text.prefix(3000)); text = String(text.dropFirst(3000)) }
print("P: end")
