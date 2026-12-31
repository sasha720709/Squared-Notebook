import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What opens when someone taps Open Write in the share menu of another app: it asks where the files go and what they are
/// called, puts them down for the app, says so, and goes. Apple gives this place no way to open the app itself, and the AI
/// is in the app: what it decides happens there.
@objc(ShareController)
final class ShareController: UIViewController {
    private let state = Handing()
    private var drafts: [Handed.Draft] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        preferredContentSize = CGSize(width: 540, height: 620)
        let host = UIHostingController(rootView: HandingView(state: state) { [weak self] in self?.cancel() } save: { [weak self] in self?.save() })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Task { await fetch() }
    }

    /// The files are copied while somebody chooses, so that nothing has to be waited for afterwards.
    private func fetch() async {
        let items = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        var lost = 0
        for item in items {
            guard let type = Self.type(item) else { continue }
            guard let draft = await Self.draft(item, type) else {
                lost += 1
                continue
            }
            // It was closed in the meantime.
            guard state.step != .gone else { return Handed.drop(draft) }
            drafts.append(draft)
        }
        guard state.step != .gone else { return }
        guard lost == 0, !drafts.isEmpty else {
            drop()
            return state.step = .failed
        }
        state.choice = Choice(Rack.read(), drafts.map { Choice.File(id: $0.id, name: $0.name) })
        state.step = .asking
    }

    private func save() {
        guard state.step == .asking, let choice = state.choice, choice.ready else { return }
        do {
            for file in choice.files {
                guard let at = drafts.firstIndex(where: { $0.id == file.id }) else { continue }
                try Handed.put(drafts[at], choice.wish(file))
                drafts.remove(at: at)
            }
        } catch {
            // Those that are there already stay there.
            if drafts.count < choice.files.count { Handed.call() }
            drop()
            return state.step = .failed
        }
        Handed.call()
        Rack.keep(choice.goal)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.snappy) { state.step = .done }
        Task {
            try? await Task.sleep(for: .seconds(2))
            close()
        }
    }

    private func cancel() {
        guard state.step != .done else { return close() }
        state.step = .gone
        drop()
        close()
    }

    private func drop() {
        drafts.forEach(Handed.drop)
        drafts = []
    }

    private func close() {
        guard !closed else { return }
        closed = true
        extensionContext?.completeRequest(returningItems: nil)
    }
    private var closed = false

    /// The same kinds that the menu shows the app for, see ShareMenu-Info.plist.
    private nonisolated static func type(_ item: NSItemProvider) -> String? {
        let slides = ["presentation", "slideshow"].map { "org.openxmlformats.presentationml." + $0 }
        return item.registeredTypeIdentifiers.first { slides.contains($0) || UTType($0)?.conforms(to: .pdf) == true }
    }

    /// The file is only there until the closure ends, so it is copied inside it.
    private nonisolated static func draft(_ item: NSItemProvider, _ type: String) async -> Handed.Draft? {
        let name = item.suggestedName
        return await withCheckedContinuation { next in
            _ = item.loadFileRepresentation(forTypeIdentifier: type) { file, _ in
                next.resume(returning: file.flatMap { try? Handed.draft($0, named: name) })
            }
        }
    }
}

@MainActor @Observable final class Handing {
    enum Step { case busy, asking, done, failed, gone }
    var step = Step.busy
    var choice: Choice?
}

private struct HandingView: View {
    let state: Handing
    let close: () -> Void
    let save: () -> Void

    var body: some View {
        if state.step == .asking, let choice = state.choice {
            VStack(spacing: 18) {
                head(choice)
                Choosing(choice: choice)
            }
            .padding(20)
            .frame(maxWidth: 640, maxHeight: .infinity, alignment: .top)
            .transition(.opacity)
        } else { word }
    }

    /// The name is in the middle, unless a long word on the button needs that room.
    private func head(_ choice: Choice) -> some View {
        ViewThatFits(in: .horizontal) {
            ZStack {
                title.padding(.horizontal, 140)
                HStack {
                    cross
                    Spacer()
                    done(choice)
                }
            }
            HStack(spacing: 8) {
                cross
                Spacer(minLength: 0)
                title
                Spacer(minLength: 0)
                done(choice)
            }
        }
    }

    private var title: some View { Text(verbatim: "Open Write").font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader) }

    private var cross: some View {
        Button(action: close) { Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44).background(.primary.opacity(0.06), in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).accessibilityLabel("Close").keyboardShortcut(.cancelAction)
    }

    private func done(_ choice: Choice) -> some View {
        Button(action: save) { Text("Save").fontWeight(.semibold).padding(.horizontal, 6).frame(minHeight: 30) }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).disabled(!choice.ready)
    }

    private var word: some View {
        VStack(spacing: 14) {
            switch state.step {
            case .busy, .asking, .gone:
                ProgressView().controlSize(.large)
            case .done:
                sign("checkmark.circle.fill")
                Text("Saved for Open Write").font(.headline)
                Text(next).font(.subheadline).foregroundStyle(.secondary)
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

    /// What happens when the app is opened.
    private var next: LocalizedStringKey {
        guard let choice = state.choice else { return "Open the app, and it becomes a notebook." }
        switch choice.goal {
        case .ai: return "Open the app, and \(choice.rack.ai ?? "") puts it in the right folder."
        case .book: return "Open the app, and it is in “\(choice.rack.book?.name ?? "")”."
        case .folder(let id):
            guard let folder = choice.rack.folders.first(where: { $0.id == id }) else { return "Open the app, and it becomes a notebook." }
            return "Open the app, and it is in “\(folder.name)”."
        }
    }

    private func sign(_ name: String) -> some View { Image(systemName: name).font(.system(size: 44)).accessibilityHidden(true) }
}
