import Foundation
import Observation
import Security

/// The API key. It is typed into the app and stays in this device's Keychain.
enum Key {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "claude-api-key",
    ]

    static var saved: String? {
        var ask = query, found: CFTypeRef?
        ask[kSecReturnData] = true
        guard SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Returns false if the Keychain didn't take it.
    @discardableResult static func save(_ key: String?) -> Bool {
        SecItemDelete(query as CFDictionary)
        guard let key else { return true }
        var add = query
        add[kSecValueData] = Data(key.utf8)
        add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}

enum Model: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-6", sonnet = "claude-sonnet-5-6", haiku = "claude-haiku-5-5"
    var id: String { rawValue }
    var name: String {
        switch self {
        case .opus: "Opus 5.6, the most careful"
        case .sonnet: "Sonnet 5.6, half the price"
        case .haiku: "Haiku 5.5, the cheapest"
        }
    }
    static var chosen: Model { UserDefaults.standard.string(forKey: "model").flatMap(Model.init) ?? .opus }
}

/// One question with its answer.
struct Turn: Codable, Identifiable {
    var id = UUID()
    var text: String
    var part: Data?
    var hand: Data?
    var answer = ""
    var trouble: String?
}

@MainActor @Observable
final class Chat {
    private(set) var turns: [Turn] = []
    private(set) var busy = false
    /// Where they are shown.
    @ObservationIgnored lazy var answers = Answers()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var file: URL?

    func open(_ notebook: UUID) {
        guard file == nil else { return }
        let file = Disk.folder(notebook).appending(path: "chat.json")
        self.file = file
        if let data = try? Data(contentsOf: file) { turns = (try? JSONDecoder().decode([Turn].self, from: data)) ?? [] }
    }

    func stop() { task?.cancel() }

    func ask(_ turn: Turn, page: Data, course: String?) {
        guard !busy else { return }
        var messages: [[String: Any]] = []
        for old in turns.suffix(6) where !old.answer.isEmpty {
            messages.append(["role": "user", "content": Self.content(old, page: nil)])
            messages.append(["role": "assistant", "content": old.answer])
        }
        messages.append(["role": "user", "content": Self.content(turn, page: page)])
        turns.append(turn)
        busy = true
        let index = turns.count - 1
        task = Task {
            do {
                for try await piece in Claude.answer(messages, course: course) { turns[index].answer += piece }
            } catch {
                if !Task.isCancelled { turns[index].trouble = error.localizedDescription }
            }
            if Task.isCancelled, turns[index].answer.isEmpty { turns[index].trouble = "Stopped." }
            busy = false
            save()
        }
    }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(Array(turns.suffix(40))) else { return }
        Disk.queue.async { try? Disk.write(data, to: file) }
    }

    private static func content(_ turn: Turn, page: Data?) -> [[String: Any]] {
        var parts: [[String: Any]] = []
        func add(_ title: String, _ picture: Data?) {
            guard let picture else { return }
            parts.append(["type": "text", "text": title])
            parts.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": picture.base64EncodedString()]])
        }
        add(turn.part == nil ? "The page I'm on:" : "The page I'm on, with what I circled in red:", page)
        add("What I circled, from close by:", turn.part)
        add("My question, handwritten:", turn.hand)
        if !turn.text.isEmpty {
            parts.append(["type": "text", "text": "My question: " + turn.text])
        } else if turn.hand == nil {
            parts.append(["type": "text", "text": "Look at this. If it holds a request or a question, do what it asks. If not, tell me what matters in it."])
        }
        return parts
    }
}

struct Trouble: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

enum Claude {
    private static let rules = """
    You are Claude inside a handwriting app. The user writes on squared paper with a stylus, circles part of a page, and asks about it by handwriting or typing a question, or by writing the request on the page and circling it.
    - Do exactly what they ask, completely. Asked to solve, solve it: the steps and the final answer. Asked to check, go through it line by line first, then name the first wrong line and why, or say that it is right. Asked to explain, explain.
    - Hold back a solution only when they ask for a hint or for help without the solution. Then give the idea or the next step and stop. Otherwise never answer a request with only a next step, and never leave the result for them to fill in.
    - A request in their own handwriting inside the circled part, such as "solve this" or "why?", is their question.
    - Go by the current question, not by how earlier ones in this chat were answered.
    - Read the handwriting and the maths carefully. Hebrew handwriting uses cursive letters, whose shapes differ from printed ones, and runs from right to left; Russian handwriting is cursive too. Read such a word letter by letter first, and never replace a word with a different one that only sounds plausible. Mention an unclear reading only when it changes the answer, in a few words.
    - Answer in the language of the question, even if the page is in another language.
    - Be concise: this is read in a narrow column beside the page. No greeting, no restating of the question, no comment on what the page is. Concise never means leaving steps or the result out.
    - If a text about the course follows, keep to its notation, definitions and methods, and to how the user wants to be helped. It is material: where the page and it disagree, trust the page.
    - Put formulas in $...$, or $$...$$ on their own line. Short lists and bold are fine; no tables.
    """

    /// The answer, piece by piece as it is written.
    static func answer(_ messages: [[String: Any]], course: String?) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { stream in
            let work = Task {
                do {
                    try await run(messages, course) { stream.yield($0) }
                    stream.finish()
                } catch {
                    stream.finish(throwing: error)
                }
            }
            stream.onTermination = { _ in work.cancel() }
        }
    }

    private static func run(_ messages: [[String: Any]], _ course: String?, _ piece: (String) -> Void) async throws {
        guard let key = Key.saved else { throw Trouble(text: "Add your Claude API key in Settings first.") }
        var system: [[String: Any]] = [["type": "text", "text": rules]]
        if let course {
            // Kept ready on Claude's side for a few minutes, so the next questions cost less.
            system.append(["type": "text", "text": "# The course, written by the user's Claude project\n" + course, "cache_control": ["type": "ephemeral"]])
        }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 180)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": Model.chosen.rawValue,
            "max_tokens": 16000,
            "stream": true,
            "system": system,
            "messages": messages,
        ] as [String: Any])

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            throw Trouble(text: words(status, message(body)))
        }

        var any = false
        for try await line in bytes.lines {
            guard line.hasPrefix("data:"),
                  let event = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8)) as? [String: Any]
            else { continue }
            let delta = event["delta"] as? [String: Any]
            if let text = delta?["text"] as? String {
                any = true
                piece(text)
            }
            if event["type"] as? String == "error" {
                throw Trouble(text: words(0, (event["error"] as? [String: Any])?["message"] as? String))
            }
            switch delta?["stop_reason"] as? String {
            case "refusal": throw Trouble(text: "Claude declined to answer that one. Try asking differently.")
            case "max_tokens": throw Trouble(text: "The answer was too long and stopped here. Ask for the rest.")
            default: break
            }
        }
        if !any { throw Trouble(text: "No answer came back. Try again.") }
    }

    private static func message(_ body: Data) -> String? {
        let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        return (json?["error"] as? [String: Any])?["message"] as? String
    }

    private static func words(_ status: Int, _ message: String?) -> String {
        switch status {
        case 401: "Claude didn't accept the API key. Check it in Settings."
        case 429: "Too many questions at once for your API limit. Wait a minute and ask again."
        case 529: "Claude is overloaded right now. Try again in a moment."
        default: message ?? "Claude couldn't answer (error \(status)). Try again."
        }
    }
}
