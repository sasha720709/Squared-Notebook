import os
import UIKit

/// Where pages are drawn as pictures: on a few threads of its own, on each one after the other.
/// PencilKit makes a thread wait for the graphics chip. If it did that on the few threads that
/// Swift shares among all tasks, they could all end up waiting, and nothing would go on.
enum Studio {
    private static let small = DispatchQueue(label: "small pictures", qos: .userInitiated)
    private static let large = DispatchQueue(label: "whole pages", qos: .utility)
    private static let asked = DispatchQueue(label: "what is asked about", qos: .userInitiated)
    private static let outside = DispatchQueue(label: "what the system is asked", qos: .userInitiated, attributes: .concurrent)

    /// A small picture that is on the screen. Nil if it isn't needed any more when its turn comes.
    static func picture(_ notebook: Notebook, _ page: UUID, scale: CGFloat) async -> UIImage? {
        let gone = OSAllocatedUnfairLock(initialState: false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { next in
                small.async { next.resume(returning: gone.withLock { $0 } ? nil : autoreleasepool { Export.picture(notebook, page, scale: scale, shown: true) }) }
            }
        } onCancel: { gone.withLock { $0 = true } }
    }

    /// What a question is about: somebody waits for it.
    static func ask<Result>(_ work: @escaping () -> Result) async -> Result {
        await withCheckedContinuation { next in asked.async { next.resume(returning: autoreleasepool(invoking: work)) } }
    }

    /// Anything that takes longer.
    static func make<Result>(_ work: @escaping () -> Result) async -> Result {
        await withCheckedContinuation { next in large.async { next.resume(returning: autoreleasepool(invoking: work)) } }
    }

    /// What the system is asked, if the answer can take seconds: the clipboard may be that of an iPhone nearby.
    static func system<Result>(_ work: @escaping () -> Result) async -> Result {
        await withCheckedContinuation { next in outside.async { next.resume(returning: autoreleasepool(invoking: work)) } }
    }
}

/// The system closes an app that takes too much memory, without a word. Before that it says that memory is short.
enum Slim {
    @MainActor static func listen() {
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                Papers.slim()
                Covers.slim()
                Picture.slim()
                PrintView.slim()
                for desk in Desk.opened { desk.strip.slim() }
            }
            Task { await Qwen.shared.leave() }
        }
    }
}
