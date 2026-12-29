import Foundation
struct Trouble: LocalizedError { let text: String; var errorDescription: String? { text } }
setvbuf(stdout, nil, _IOLBF, 0)
let from = URL(fileURLWithPath: CommandLine.arguments[1]), to = URL(fileURLWithPath: CommandLine.arguments[2])
for file in try FileManager.default.contentsOfDirectory(at: from, includingPropertiesForKeys: nil).sorted(by: { $0.path < $1.path }) where file.pathExtension == "pptx" {
    let start = Date()
    print("open", file.lastPathComponent)
    do {
        let pdf = try Slides.pdf(Data(contentsOf: file))
        try pdf.write(to: to.appendingPathComponent(file.deletingPathExtension().lastPathComponent + ".pdf"))
        print("  ok", pdf.count / 1000, "KB", String(format: "%.2f s", Date().timeIntervalSince(start)))
    } catch { print("  failed:", error.localizedDescription) }
}
