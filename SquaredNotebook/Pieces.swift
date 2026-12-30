import Foundation
import os

/// Brings a large file in small pieces and keeps each one. When the connection is lost or the app is closed, it goes
/// on from the last whole piece.
enum Pieces {
    static func load(_ from: URL, size: Int64, into part: URL, piece: Int64 = 16_000_000, session: URLSession, pause: Double = 1, _ far: @escaping @Sendable (Int64) -> Void) async throws {
        let files = FileManager.default
        var have = (try? files.attributesOfItem(atPath: part.path))?[.size] as? Int64 ?? 0
        if have > size { try files.removeItem(at: part); have = 0 }
        if have == 0, !files.createFile(atPath: part.path, contents: nil) { throw CocoaError(.fileWriteUnknown) }
        far(have)
        var failed = 0
        while have < size {
            try Task.checkCancellation()
            let end = min(have + piece, size) - 1, watch = Watch(), before = have
            var ask = URLRequest(url: from)
            ask.setValue("bytes=\(have)-\(end)", forHTTPHeaderField: "Range")
            // Packed on the way, the bytes would not be where they were asked for.
            ask.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            let ticking = Task { while !Task.isCancelled { far(before + watch.received); try? await Task.sleep(for: .seconds(0.3)) } }
            defer { ticking.cancel() }
            do {
                let (file, reply) = try await session.download(for: ask, delegate: watch)
                defer { try? files.removeItem(at: file) }
                let http = reply as? HTTPURLResponse, code = http?.statusCode ?? 0
                let came = (try files.attributesOfItem(atPath: file.path))[.size] as? Int64 ?? 0
                if code == 206, came == end - have + 1, http?.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes \(have)-") == true {
                    let handle = try FileHandle(forWritingTo: part)
                    defer { try? handle.close() }
                    try handle.seekToEnd()
                    try handle.write(contentsOf: Data(contentsOf: file, options: .mappedIfSafe))
                    have += came
                } else if code == 200, came == size {
                    // It gave the whole file at once.
                    try files.removeItem(at: part)
                    try files.moveItem(at: file, to: part)
                    have = size
                } else if (400..<500).contains(code), code != 408, code != 429 {
                    throw Refused()
                } else {
                    throw URLError(.badServerResponse)
                }
                failed = 0
                far(have)
            } catch let error as URLError {
                try Task.checkCancellation()
                failed += 1
                if failed == 6 { throw error }
                try await Task.sleep(for: .seconds(Double(failed) * pause * 2 - pause))
            }
        }
    }

    /// The place doesn't have it: asking again doesn't help.
    struct Refused: Error {}

    final class Watch: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let task = OSAllocatedUnfairLock<URLSessionTask?>(uncheckedState: nil)
        var received: Int64 { task.withLockUnchecked { $0?.countOfBytesReceived ?? 0 } }
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { self.task.withLockUnchecked { $0 = task } }
    }
}
