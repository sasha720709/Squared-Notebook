import Compression
import Foundation

/// A PowerPoint file as what it is: a zip with XML and pictures inside.
final class Package {
    private let bytes: Data
    private var entries: [String: (start: Int, packed: Int, size: Int, way: Int)] = [:]
    private var parsed: [String: Node] = [:]
    private var linked: [String: [String: Link]] = [:]

    /// What one part says about another.
    struct Link {
        let kind: String
        let target: String
        let outside: Bool
    }

    init(_ data: Data) throws {
        bytes = Data(data)
        let count = bytes.count
        // The list of what is inside lies at the end, before a comment of at most 64 KB.
        var end = count - 22
        while end >= 0, end > count - 66_000, long(end) != 0x0605_4b50 { end -= 1 }
        guard end >= 0, long(end) == 0x0605_4b50 else { throw Trouble(text: "It isn't a PowerPoint file, or it is damaged.") }
        var spot = long(end + 16)
        for _ in 0..<short(end + 10) {
            guard long(spot) == 0x0201_4b50 else { break }
            let name = short(spot + 28), start = long(spot + 42)
            guard spot + 46 + name <= count else { break }
            let title = String(decoding: bytes[(spot + 46)..<(spot + 46 + name)], as: UTF8.self)
            entries[Self.key(title)] = (start, long(spot + 20), long(spot + 24), short(spot + 10))
            spot += 46 + name + short(spot + 30) + short(spot + 32)
        }
    }

    private static func key(_ path: String) -> String { (path.hasPrefix("/") ? String(path.dropFirst()) : path).lowercased() }
    private func short(_ at: Int) -> Int { at >= 0 && at + 2 <= bytes.count ? Int(bytes[at]) | Int(bytes[at + 1]) << 8 : 0 }
    private func long(_ at: Int) -> Int { short(at) | short(at + 2) << 16 }

    func data(_ path: String) -> Data? {
        guard let entry = entries[Self.key(path)], long(entry.start) == 0x0403_4b50 else { return nil }
        let start = entry.start + 30 + short(entry.start + 26) + short(entry.start + 28)
        guard entry.packed > 0, entry.size > 0, entry.size < 600_000_000, start + entry.packed <= bytes.count else { return nil }
        let packed = bytes.subdata(in: start..<(start + entry.packed))
        if entry.way == 0 { return packed }
        guard entry.way == 8 else { return nil }
        // Nothing packed this way grows more than about a thousand times, whatever the file says.
        let size = min(entry.size, entry.packed * 1040 + 64)
        var out = Data(count: size)
        let made = out.withUnsafeMutableBytes { to in
            packed.withUnsafeBytes { from in
                compression_decode_buffer(to.bindMemory(to: UInt8.self).baseAddress!, size, from.bindMemory(to: UInt8.self).baseAddress!, entry.packed, nil, COMPRESSION_ZLIB)
            }
        }
        return made > 0 ? out.prefix(made) : nil
    }

    func xml(_ path: String) -> Node? {
        let key = Self.key(path)
        if let node = parsed[key] { return node }
        let node = data(path).flatMap(Node.parse)
        parsed[key] = node
        return node
    }

    /// Slides are looked at once; what they share stays at hand.
    func forget(_ path: String) { parsed[Self.key(path)] = nil }

    func links(_ part: String) -> [String: Link] {
        if let known = linked[part] { return known }
        let folder = (part as NSString).deletingLastPathComponent, file = (part as NSString).lastPathComponent
        var all: [String: Link] = [:]
        for node in xml((folder.isEmpty ? "" : folder + "/") + "_rels/" + file + ".rels")?.all("Relationship") ?? [] {
            guard let id = node.string("Id"), let target = node.string("Target") else { continue }
            let kind = (node.string("Type") ?? "").split(separator: "/").last.map(String.init) ?? ""
            all[id] = Link(kind: kind, target: Self.join(folder, target), outside: node.string("TargetMode") == "External")
        }
        linked[part] = all
        return all
    }

    func target(_ part: String, kind: String) -> String? { links(part).values.first { $0.kind == kind && !$0.outside }?.target }

    private static func join(_ folder: String, _ target: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var parts = folder.split(separator: "/").map(String.init)
        for part in target.split(separator: "/") {
            if part == ".." { _ = parts.popLast() } else if part != "." { parts.append(String(part)) }
        }
        let path = parts.joined(separator: "/")
        return path.removingPercentEncoding ?? path
    }
}

/// One element of the XML, by its name without the prefix.
final class Node {
    let name: String
    let marks: [String: String]
    fileprivate(set) var kids: [Node] = []
    fileprivate(set) var text = ""
    /// What the file offers to those who can't show this, usually a picture.
    fileprivate(set) var instead: Node?

    init(_ name: String, _ marks: [String: String] = [:], _ kids: [Node] = []) { (self.name, self.marks, self.kids) = (name, marks, kids) }

    subscript(_ name: String) -> Node? { kids.first { $0.name == name } }
    func at(_ path: String...) -> Node? { path.reduce(self as Node?) { $0?[$1] } }
    func all(_ name: String) -> [Node] { kids.filter { $0.name == name } }
    func first(_ names: Set<String>) -> Node? { kids.first { names.contains($0.name) } }
    /// The first with this name at any depth.
    func deep(_ name: String) -> Node? {
        for kid in kids { if kid.name == name { return kid } else if let found = kid.deep(name) { return found } }
        return nil
    }

    /// The shape of an old drawing with this id.
    func named(_ id: String) -> Node? { marks["id"] == id || link("spid") == id ? self : kids.lazy.compactMap { $0.named(id) }.first }

    func string(_ key: String) -> String? { marks[key] }
    func number(_ key: String) -> Double? {
        guard let text = marks[key] else { return nil }
        // The strict kind of file writes 50% where the usual one writes 50000.
        let value = text.hasSuffix("%") ? Double(text.dropLast()).map { $0 * 1000 } : Double(text)
        return value.flatMap { $0.isFinite && abs($0) < 1e12 ? $0 : nil }
    }
    func whole(_ key: String) -> Int? { number(key).map { Int($0) } }
    func flag(_ key: String) -> Bool? { marks[key].map { $0 == "1" || $0 == "true" || $0 == "on" } }
    /// The id of a link, whatever prefix it has.
    func link(_ key: String) -> String? { marks.first { $0.key.hasSuffix(":" + key) }?.value }
    /// The “val” that so many elements have.
    var value: String? { marks["val"] ?? marks["m:val"] }

    static func parse(_ data: Data) -> Node? {
        let reader = Reader(), parser = XMLParser(data: data)
        parser.delegate = reader
        parser.shouldResolveExternalEntities = false
        parser.parse()
        return reader.top
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var top: Node?
        private var open: [Node] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            let node = Node(name.split(separator: ":").last.map(String.init) ?? name, attributes)
            if top == nil { top = node }
            open.last?.kids.append(node)
            open.append(node)
            if open.count > 400 { parser.abortParsing() }
        }

        func parser(_ parser: XMLParser, foundCharacters text: String) { open.last?.text += text }
        func parser(_ parser: XMLParser, foundCDATA data: Data) { open.last?.text += String(decoding: data, as: UTF8.self) }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            guard let node = open.popLast(), node.name == "AlternateContent", let parent = open.last else { return }
            parent.kids.removeLast()
            let choice = node.all("Choice").first { $0.string("Requires") == "a14" && $0.deep("contentPart") == nil }, fallback = node["Fallback"]
            if let choice {
                choice.kids.first?.instead = fallback?.kids.first
                parent.kids += choice.kids
            } else {
                parent.kids += (fallback ?? node["Choice"])?.kids ?? []
            }
        }
    }
}
