import UIKit

/// Hands a file to another app, with the sheet that every app has for it.
@MainActor
enum Share {
    /// The pages as one PDF, exactly as they are.
    static func pages(_ notebook: Notebook, named name: String, from place: CGRect) async throws {
        let data = await Task.detached { Export.pdf(notebook) }.value
        try file(data, name + ".pdf", from: place)
    }

    static func file(_ data: Data, _ name: String, from place: CGRect) throws {
        let bad = CharacterSet(charactersIn: "/\\:")
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name.components(separatedBy: bad).joined(separator: "-"))
        try Disk.write(data, to: url)
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, var top = window.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = window
        sheet.popoverPresentationController?.sourceRect = place == .zero ? CGRect(x: window.bounds.midX, y: 60, width: 1, height: 1) : place
        top.present(sheet, animated: true)
    }
}
