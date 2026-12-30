import Compression
import Foundation

/// A zip that is read from the disk piece by piece: one with a whole library in it is larger than the memory.
/// Nothing in it decides where a file goes. What is taken out goes where the app says.
final class Zip {
    struct Entry {
        /// The folders it lies in, and its own name.
        let folders: [String]
        let name: String
        fileprivate let start, packed, size: UInt64
        fileprivate let way: Int
        fileprivate let sum: UInt32
        fileprivate let locked: Bool
        var ending: String { (name as NSString).pathExtension.lowercased() }
        var title: String { ending.isEmpty ? name : (name as NSString).deletingPathExtension }
    }

    struct Damaged: LocalizedError { var errorDescription: String? { String(localized: "It isn't a zip, or it is damaged.") } }

    private(set) var entries: [Entry] = []
    private let file: FileHandle
    /// Larger than this, a file isn't taken out.
    private static let most: UInt64 = 1_000_000_000

    init(_ url: URL) throws {
        file = try FileHandle(forReadingFrom: url)
        let length = try file.seekToEnd(), tail = min(length, 66_000)
        guard length >= 22 else { throw Damaged() }
        // The list of what is inside lies at the end, before a comment of at most 64 KB.
        let end = try read(length - tail, Int(tail))
        guard let last = stride(from: end.count - 22, through: 0, by: -1).first(where: { end.number($0, 4) == 0x0605_4b50 }) else { throw Damaged() }
        var count = end.number(last + 10, 2), size = end.number(last + 12, 4), start = end.number(last + 16, 4)
        // A very large one has its numbers in a second place.
        if last >= 20, end.number(last - 20, 4) == 0x0706_4b50 {
            let more = try read(end.number(last - 12, 8), 56)
            guard more.number(0, 4) == 0x0606_4b50 else { throw Damaged() }
            (count, size, start) = (more.number(32, 8), more.number(40, 8), more.number(48, 8))
        }
        guard size <= 200_000_000, start <= length, size <= length - start else { throw Damaged() }
        let list = try read(start, Int(size))
        var at = 0
        for _ in 0..<min(count, 1_000_000) {
            guard at + 46 <= list.count, list.number(at, 4) == 0x0201_4b50 else { throw Damaged() }
            let name = Int(list.number(at + 28, 2)), extra = Int(list.number(at + 30, 2)), comment = Int(list.number(at + 32, 2))
            guard at + 46 + name + extra + comment <= list.count else { throw Damaged() }
            var (packed, size, start) = (list.number(at + 20, 4), list.number(at + 24, 4), list.number(at + 42, 4))
            // Numbers that don't fit there are behind the name, in this order.
            var spot = at + 46 + name
            let stop = spot + extra
            while spot + 4 <= stop {
                let kind = list.number(spot, 2), long = Int(list.number(spot + 2, 2))
                var next = spot + 4
                guard next + long <= stop else { break }
                if kind == 1 {
                    let limit = next + long
                    func wide(_ value: inout UInt64) {
                        guard value == 0xFFFF_FFFF, next + 8 <= limit else { return }
                        value = list.number(next, 8)
                        next += 8
                    }
                    wide(&size)
                    wide(&packed)
                    wide(&start)
                }
                spot += 4 + long
            }
            let path = String(decoding: list[(at + 46)..<(at + 46 + name)], as: UTF8.self).precomposedStringWithCanonicalMapping
            if let (folders, title) = Self.parts(path) {
                entries.append(Entry(folders: folders, name: title, start: start, packed: packed, size: size, way: Int(list.number(at + 10, 2)), sum: UInt32(list.number(at + 16, 4)), locked: list.number(at + 8, 2) & 1 == 1))
            }
            at += 46 + name + extra + comment
        }
    }

    deinit { try? file.close() }

    /// Only names are left of a path: no way up or to the top of the disk. Nil for a folder and for what a Mac adds by itself.
    static func parts(_ path: String) -> (folders: [String], name: String)? {
        guard !path.hasSuffix("/"), !path.hasSuffix("\\") else { return nil }
        let parts = path.split(whereSeparator: { $0 == "/" || $0 == "\\" })
            .map { String($0.components(separatedBy: .controlCharacters).joined().trimmingCharacters(in: .whitespaces).prefix(200)) }
            .filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        guard let name = parts.last, !name.hasPrefix("."), parts.first != "__MACOSX" else { return nil }
        return (Array(parts.dropLast().prefix(30)), name)
    }

    /// Writes one of its files to this place, and checks that it is whole.
    func take(_ entry: Entry, to place: URL) throws {
        guard !entry.locked, entry.way == 0 || entry.way == 8, entry.size <= Self.most else { throw Damaged() }
        let head = try read(entry.start, 30)
        guard head.number(0, 4) == 0x0403_4b50 else { throw Damaged() }
        try file.seek(toOffset: entry.start + 30 + head.number(26, 2) + head.number(28, 2))
        guard FileManager.default.createFile(atPath: place.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let out = try FileHandle(forWritingTo: place)
        defer { try? out.close() }
        var left = entry.packed, made: UInt64 = 0, sum: UInt32 = 0xFFFF_FFFF
        func write(_ data: Data) throws {
            made += UInt64(data.count)
            // It never gets larger than it says.
            guard made <= entry.size else { throw Damaged() }
            sum = data.withUnsafeBytes { bytes in bytes.reduce(sum) { Self.table[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) } }
            try out.write(contentsOf: data)
        }
        func piece() throws -> Data? {
            guard left > 0 else { return nil }
            guard let data = try file.read(upToCount: Int(min(left, 1 << 18))), !data.isEmpty else { throw Damaged() }
            left -= UInt64(data.count)
            return data
        }
        if entry.way == 0 {
            while let data = try autoreleasepool(invoking: piece) { try autoreleasepool { try write(data) } }
        } else {
            let filter = try InputFilter(.decompress, using: .zlib) { (_: Int) in try piece() }
            while let data = try autoreleasepool(invoking: { try filter.readData(ofLength: 1 << 18) }), !data.isEmpty { try autoreleasepool { try write(data) } }
        }
        guard made == entry.size, ~sum == entry.sum else { throw Damaged() }
    }

    private func read(_ at: UInt64, _ count: Int) throws -> Data {
        try file.seek(toOffset: at)
        guard let data = try file.read(upToCount: count), data.count == count else { throw Damaged() }
        return data
    }

    private static let table: [UInt32] = (0..<256).map { (0..<8).reduce(UInt32($0)) { sum, _ in sum & 1 == 1 ? 0xEDB8_8320 ^ (sum >> 1) : sum >> 1 } }
}

private extension Data {
    /// A number with its smallest part first. What lies behind the end is 0.
    func number(_ at: Int, _ count: Int) -> UInt64 {
        guard at >= 0, at + count <= self.count else { return 0 }
        return (0..<count).reduce(0) { $0 | UInt64(self[startIndex + at + $1]) << (8 * UInt64($1)) }
    }
}
