import MetricKit
import SwiftUI

/// What was done last, in a small file, so that there is something to go by when the app has closed by itself.
/// It says which buttons were used and when, never what is written, asked or called.
enum Steps {
    private static let folder = URL.applicationSupportDirectory.appending(path: "Steps")
    private static let now = folder.appending(path: "now.txt")
    /// What can be sent, about the last times it happened.
    static let report = folder.appending(path: "Open Write report.txt")
    private static let queue = DispatchQueue(label: "steps", qos: .utility)
    private static var file: FileHandle?
    private static let ear = Ear()
    private static let (front, away) = ("in front", "away")

    static func log(_ what: String) {
        let time = Date.now
        // Beside the main thread: this is called whenever the pen leaves the page.
        queue.async { try? file?.write(contentsOf: Data("\(time.formatted(date: .omitted, time: .standard))  \(what)  (\(os_proc_available_memory() / 1_000_000) MB free)\n".utf8)) }
    }

    /// When the last thing happened that can be reported.
    static var stopped: Date? { (try? FileManager.default.attributesOfItem(atPath: report.path))?[.modificationDate] as? Date }
    static func forget() { try? FileManager.default.removeItem(at: report) }

    @MainActor static func start() {
        let device = UIDevice.current, build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let head = "Build \(build), \(device.systemName) \(device.systemVersion), \(kind)"
        queue.sync {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let lines = (try? String(contentsOf: now, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
            // It was in front to the end, and nobody closed it.
            if let last = lines.last(where: { $0.contains("  \(front)  ") || $0.contains("  \(away)  ") }), last.contains("  \(front)  ") {
                add("Closed by itself.\n" + ([lines[0]] + lines.dropFirst().suffix(80)).joined(separator: "\n"))
            }
            try? Data("\(Date.now.formatted(date: .abbreviated, time: .standard))  \(head)\n".utf8).write(to: now)
            file = try? FileHandle(forWritingTo: now)
            _ = try? file?.seekToEnd()
        }
        for (name, what) in [(UIApplication.didBecomeActiveNotification, front), (UIApplication.willResignActiveNotification, away),
                             (UIApplication.willTerminateNotification, away), (UIApplication.didReceiveMemoryWarningNotification, "memory is low")] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in log(what) }
        }
        MXMetricManager.shared.add(ear)
    }

    /// Behind what is there already, as long as that isn't too much.
    private static func add(_ text: String) {
        let old = (try? String(contentsOf: report, encoding: .utf8)) ?? ""
        try? Data(((old.count < 60_000 ? old : "") + text + "\n\n").utf8).write(to: report, options: .atomic)
    }

    /// Like “iPad14,3”.
    private static var kind: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// The system says after the next start where and why it stopped.
    private final class Ear: NSObject, MXMetricManagerSubscriber {
        func didReceive(_ payloads: [MXDiagnosticPayload]) {
            let all = payloads.flatMap { $0.crashDiagnostics ?? [] }.map(describe)
            queue.async { all.forEach(add) }
        }

        private struct Tree: Decodable {
            struct Stack: Decodable { let threadAttributed: Bool?, callStackRootFrames: [Frame] }
            struct Frame: Decodable { let binaryName: String?, offsetIntoBinaryTextSegment: Int?, subFrames: [Frame]? }
            let callStacks: [Stack]
        }

        private func describe(_ crash: MXCrashDiagnostic) -> String {
            var lines = ["What the system says: build \(crash.metaData.applicationBuildVersion), \(crash.metaData.osVersion)"]
            if let type = crash.exceptionType { lines.append("Exception \(type), code \(crash.exceptionCode ?? 0), signal \(crash.signal ?? 0)") }
            if let why = crash.terminationReason { lines.append(why) }
            if #available(iOS 17, *), let why = crash.exceptionReason { lines.append("\(why.exceptionName): \(why.composedMessage)") }
            let tree = try? JSONDecoder().decode(Tree.self, from: crash.callStackTree.jsonRepresentation())
            var frame = (tree?.callStacks.first { $0.threadAttributed == true } ?? tree?.callStacks.first)?.callStackRootFrames.first
            while let one = frame, lines.count < 60 {
                lines.append("\(one.binaryName ?? "?") + \(one.offsetIntoBinaryTextSegment ?? 0)")
                frame = one.subFrames?.first
            }
            return lines.joined(separator: "\n")
        }
    }
}

/// Only there after the app has closed by itself.
struct ReportSection: View {
    @State private var when = Steps.stopped

    var body: some View {
        if let when {
            Section {
                ShareLink(item: Steps.report) { Label("Send the crash report", systemImage: "exclamationmark.bubble") }
                Button("Delete it", role: .destructive) {
                    Steps.forget()
                    self.when = nil
                }
            } footer: { Text("Open Write closed by itself (\(when.formatted(date: .abbreviated, time: .shortened))). The report says which buttons were used last and where the app stopped, never what you wrote.") }
        }
    }
}
