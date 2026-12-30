import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What opens when someone taps Open Write in the share menu of another app: it puts the files down for the app, says so, and goes.
/// Apple gives this place no way to open the app itself.
@objc(ShareController)
final class ShareController: UIViewController {
    private let state = Handing()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let host = UIHostingController(rootView: HandingView(state: state) { [weak self] in self?.close() })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Task { await hand() }
    }

    private func hand() async {
        let items = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        var put = 0, lost = 0
        let awake = Awake()
        for item in items {
            guard let type = Self.type(item) else { continue }
            if await Self.put(item, type) { put += 1 } else { lost += 1 }
        }
        awake.end()
        state.step = lost == 0 && put > 0 ? .done : .failed
        guard state.step == .done else { return }
        try? await Task.sleep(for: .seconds(2))
        close()
    }

    private func close() { extensionContext?.completeRequest(returningItems: nil) }

    /// The same kinds that the menu shows the app for, see ShareMenu-Info.plist.
    private nonisolated static func type(_ item: NSItemProvider) -> String? {
        let slides = ["presentation", "slideshow"].map { "org.openxmlformats.presentationml." + $0 }
        return item.registeredTypeIdentifiers.first { slides.contains($0) || UTType($0)?.conforms(to: .pdf) == true }
    }

    /// The file is only there until the closure ends, so it is copied inside it.
    private nonisolated static func put(_ item: NSItemProvider, _ type: String) async -> Bool {
        let name = item.suggestedName
        return await withCheckedContinuation { next in
            _ = item.loadFileRepresentation(forTypeIdentifier: type) { file, _ in
                guard let file else { return next.resume(returning: false) }
                do {
                    try Handed.put(file, named: name)
                    next.resume(returning: true)
                } catch { next.resume(returning: false) }
            }
        }
    }
}

/// Someone may go straight on to Open Write. iOS then puts the other app to sleep and this with it, and the file would only
/// be put down once that app is on the screen again. This asks iOS to wait until everything is there.
private final class Awake: Sendable {
    private let over = DispatchSemaphore(value: 0)

    init() {
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Putting files down") { [over] late in
            // iOS waits as long as this does. When it can't wait any longer, it calls this once more.
            if late { over.signal() } else { over.wait() }
        }
    }

    func end() { over.signal() }
}

@Observable final class Handing {
    enum Step { case busy, done, failed }
    var step = Step.busy
}

private struct HandingView: View {
    let state: Handing
    let close: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            switch state.step {
            case .busy:
                ProgressView().controlSize(.large)
            case .done:
                sign("checkmark.circle.fill")
                Text("Saved for Open Write").font(.headline)
                Text("Open the app, and it becomes a notebook.").font(.subheadline).foregroundStyle(.secondary)
            case .failed:
                sign("exclamationmark.circle")
                Text("That didn't work").font(.headline)
                Button("Close", action: close).buttonStyle(.bordered)
            }
        }
        .multilineTextAlignment(.center)
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sign(_ name: String) -> some View { Image(systemName: name).font(.system(size: 44)).accessibilityHidden(true) }
}
