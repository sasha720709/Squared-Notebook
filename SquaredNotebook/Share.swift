import UIKit

/// Shows one of Apple's sheets over whatever is there.
@MainActor
enum Front {
    /// - Parameter place: where its arrow points on an iPad, from the size of the window.
    static func show(_ sheet: UIViewController, at place: (CGRect) -> CGRect) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, var top = window.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        sheet.popoverPresentationController?.sourceView = window
        sheet.popoverPresentationController?.sourceRect = place(window.bounds)
        top.present(sheet, animated: true)
    }
}

/// Hands a file to another app, with the sheet that every app has for it.
@MainActor
enum Share {
    /// The pages as one PDF, exactly as they are.
    static func pages(_ notebook: Notebook, named name: String) async throws {
        let bad = CharacterSet(charactersIn: "/\\:")
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name.components(separatedBy: bad).joined(separator: "-") + ".pdf")
        let data = await Studio.make { Export.pdf(notebook) }
        try Disk.write(data, to: url)
        // Below its button, the second from the right.
        Front.show(UIActivityViewController(activityItems: [url], applicationActivities: nil)) { CGRect(x: $0.maxX - 107, y: 36, width: 36, height: 36) }
    }
}

/// Apple's sheet with all colours.
@MainActor
final class Colours: NSObject, UIColorPickerViewControllerDelegate {
    private static let shared = Colours()
    private var chosen: (String) -> Void = { _ in }

    static func ask(from color: String, at place: CGRect, _ chosen: @escaping (String) -> Void) {
        shared.chosen = chosen
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = Ink.color(color)
        picker.delegate = shared
        picker.modalPresentationStyle = .popover
        Front.show(picker) { _ in place }
    }

    func colorPickerViewController(_ picker: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        if !continuously { chosen(Ink.hex(color)) }
    }
}
