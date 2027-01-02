import SwiftUI
import UIKit

/// Shows one of Apple's sheets over whatever is there.
@MainActor
enum Front {
    /// The window in use. The app may have several, also some that are out of sight, and iOS lists them in no order.
    static var window: UIWindow? {
        func rank(_ window: UIWindow) -> Int {
            (window.windowScene?.activationState == .foregroundActive ? 2 : 0) + (window.traitCollection.activeAppearance == .active ? 1 : 0)
        }
        return UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.max { rank($0) < rank($1) }
    }

    /// Whether the app has one window only.
    static var alone: Bool { UIApplication.shared.connectedScenes.filter { $0.session.role == .windowApplication }.count < 2 }

    /// - Parameter place: where its arrow points on an iPad, from the size of the window.
    static func show(_ sheet: UIViewController, at place: (CGRect) -> CGRect) {
        if let stage = Stage.now { stage.sheets += 1; return }
        guard let window, var top = window.rootViewController else { return }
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
        Tally.did("share")
        let url = try await pdf(notebook, named: name)
        // Below its button, the second from the right.
        Front.show(UIActivityViewController(activityItems: [url], applicationActivities: nil)) { CGRect(x: $0.maxX - 107, y: 36, width: 36, height: 36) }
    }

    /// What is being made right now, and the line on the home screen that says so.
    private static var going: (work: Task<Void, Never>, line: UUID?)?

    /// What was chosen among the notebooks. One after the other: what is asked for next ends what went on before.
    static func files(_ notebooks: [Notebook], _ documents: [Document], _ cloud: Cloud, trouble: @escaping @MainActor (String) -> Void) {
        Tally.did("share")
        stop()
        // One short notebook is there at once.
        let slow = notebooks.count > 1 || notebooks.contains { $0.pages.count > 15 }
        if slow { Home.shared.working("Getting ready to share…") { stop() } }
        let line = slow ? Home.shared.word?.id : nil
        going = (Task {
            do { try await hand(notebooks, documents, cloud) } catch { if !Task.isCancelled { trouble(error.localizedDescription) } }
            if !Task.isCancelled { hush(line) }
        }, line)
    }

    private static func stop() {
        going?.work.cancel()
        hush(going?.line)
        going = nil
    }

    /// Takes the line away, unless it is already about something else.
    private static func hush(_ line: UUID?) {
        if let line, Home.shared.word?.id == line { withAnimation(.glide) { Home.shared.word = nil } }
    }

    /// Notebooks become PDFs, and other files stay what they are.
    private static func hand(_ notebooks: [Notebook], _ documents: [Document], _ cloud: Cloud) async throws {
        var urls: [URL] = []
        for notebook in notebooks {
            try Task.checkCancellation()
            // Without its print, the PDF would look complete and not be.
            guard notebook.papers.allSatisfy({ FileManager.default.fileExists(atPath: Papers.file(notebook.id, $0).path) }) else {
                throw Trouble(text: "“\(notebook.name)” is not completely on this device yet. Try again in a moment.")
            }
            urls.append(try await pdf(notebook, named: notebook.name))
        }
        for document in documents {
            let file = try cloud.file(document)
            // The file keeps the name it came with, also after the user has given it another.
            let name = document.name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
            guard name != file.lastPathComponent, (name as NSString).pathExtension.lowercased() == file.pathExtension.lowercased() else {
                urls.append(file)
                continue
            }
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: file, to: folder.appending(path: name))
            urls.append(folder.appending(path: name))
        }
        try Task.checkCancellation()
        // Out of the lower edge, where the bar for several is and where it said that it was getting ready.
        Front.show(UIActivityViewController(activityItems: urls, applicationActivities: nil)) { CGRect(x: $0.midX - 20, y: $0.maxY - 80, width: 40, height: 40) }
    }

    private static func pdf(_ notebook: Notebook, named name: String) async throws -> URL {
        let bad = CharacterSet(charactersIn: "/\\:")
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name.components(separatedBy: bad).joined(separator: "-") + ".pdf")
        let data = await Studio.make { Export.pdf(notebook) }
        try Disk.write(data, to: url)
        return url
    }
}

/// Apple's sheet with all colours.
@MainActor
final class Colours: NSObject, UIColorPickerViewControllerDelegate {
    private static let shared = Colours()
    private var chosen: (UIColor) -> Void = { _ in }

    static func ask(from color: UIColor, at place: CGRect, _ chosen: @escaping (UIColor) -> Void) {
        shared.chosen = chosen
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = color
        picker.delegate = shared
        picker.modalPresentationStyle = .popover
        Front.show(picker) { _ in place }
    }

    func colorPickerViewController(_ picker: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        if !continuously { chosen(color) }
    }
}
