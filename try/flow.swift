import PDFKit
import SwiftUI
import UIKit

/// Plays the AI companies: what they send, piece by piece as it comes over the network. Nothing leaves this Mac.
final class Cable: URLProtocol {
    struct Answer {
        var status = 200
        var pieces: [String] = []
        /// Between two pieces, in seconds.
        var pause = 0.0
        /// The connection breaks off.
        var cut = false
        /// And the user was in another app just then.
        var left = false
    }
    nonisolated(unsafe) static var next: [Answer] = []
    nonisolated(unsafe) static var asked: [(host: String, path: String, body: [String: Any], patience: Double)] = []
    /// Like somebody who has never heard of `eager_input_streaming`.
    nonisolated(unsafe) static var strict = false
    /// Also what is asked without tools is played.
    nonisolated(unsafe) static var plain = false
    private var over = false

    override class func canInit(with request: URLRequest) -> Bool { CommandLine.arguments.contains("flow") }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { over = true }

    override func startLoading() {
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
        }
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:], host = request.url?.host() ?? ""
        var answer = Answer(status: 503, pieces: [#"{"error":{"message":"Nothing is played for this."}}"#])
        // Other jobs, such as reading a page that was closed, get nothing of what was written for the question.
        if body["tools"] != nil || Self.plain {
            Self.asked.append((host, request.url?.path() ?? "", body, request.timeoutInterval))
            if Self.strict, String(decoding: data, as: UTF8.self).contains("eager_input_streaming") {
                answer = Answer(status: 400, pieces: [#"{"type":"error","error":{"type":"invalid_request_error","message":"tools.3.custom.eager_input_streaming: Extra inputs are not permitted"}}"#])
            } else if !Self.next.isEmpty { answer = Self.next.removeFirst() }
        }
        let type = answer.status == 200 && answer.pieces.first?.hasPrefix("{") == false ? "text/event-stream" : "application/json"
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!, cacheStoragePolicy: .notAllowed)
        let played = answer
        DispatchQueue.global().async { [self] in
            for piece in played.pieces {
                if over { return }
                if played.pause > 0 { Thread.sleep(forTimeInterval: played.pause) }
                client?.urlProtocol(self, didLoad: Data(piece.utf8))
            }
            // What has come is read first, as it is when a real network goes some time later.
            if played.cut { Thread.sleep(forTimeInterval: 0.3) }
            if played.left { DispatchQueue.main.sync { NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: UIApplication.shared) } }
            if played.cut { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) } else { client?.urlProtocolDidFinishLoading(self) }
        }
    }
}

extension Try {
    private static func json(_ what: Any) -> String { String(decoding: (try? JSONSerialization.data(withJSONObject: what)) ?? Data(), as: UTF8.self) }
    private static func event(_ what: [String: Any]) -> String { "event: \(what["type"] as? String ?? "message")\ndata: \(json(what))\n\n" }
    private static func cut(_ text: String, _ length: Int) -> [String] {
        var rest = Substring(text), all: [String] = []
        while !rest.isEmpty { all.append(String(rest.prefix(length))); rest = rest.dropFirst(length) }
        return all
    }

    /// As Claude sends it: a thought, some words, and what a tool is given in many small pieces.
    private static func anthropic(_ text: String = "", tool: (name: String, input: String)? = nil, stop: String = "", pause: Double = 0) -> Cable.Answer {
        var all = [event(["type": "message_start", "message": ["id": "msg_1", "type": "message", "role": "assistant", "content": [Any](), "usage": ["input_tokens": 10]] as [String: Any]]), event(["type": "ping"])]
        all.append(event(["type": "content_block_start", "index": 0, "content_block": ["type": "thinking", "thinking": "", "signature": ""]]))
        all.append(event(["type": "content_block_delta", "index": 0, "delta": ["type": "signature_delta", "signature": "abc"]]))
        all.append(event(["type": "content_block_stop", "index": 0]))
        if !text.isEmpty {
            all.append(event(["type": "content_block_start", "index": 1, "content_block": ["type": "text", "text": ""]]))
            for piece in cut(text, 7) { all.append(event(["type": "content_block_delta", "index": 1, "delta": ["type": "text_delta", "text": piece]])) }
            all.append(event(["type": "content_block_stop", "index": 1]))
        }
        if let tool {
            all.append(event(["type": "content_block_start", "index": 2, "content_block": ["type": "tool_use", "id": "toolu_1", "name": tool.name, "input": [String: Any]()] as [String: Any]]))
            all.append(event(["type": "content_block_delta", "index": 2, "delta": ["type": "input_json_delta", "partial_json": ""]]))
            for piece in cut(tool.input, 9) { all.append(event(["type": "content_block_delta", "index": 2, "delta": ["type": "input_json_delta", "partial_json": piece]])) }
            all.append(event(["type": "content_block_stop", "index": 2]))
        }
        let why = stop.isEmpty ? (tool == nil ? "end_turn" : "tool_use") : stop
        if stop != "nothing" {
            all.append(event(["type": "message_delta", "delta": ["stop_reason": why, "stop_sequence": NSNull()] as [String: Any], "usage": ["output_tokens": 15]]))
            all.append(event(["type": "message_stop"]))
        }
        return Cable.Answer(pieces: all, pause: pause)
    }

    /// As OpenAI sends it.
    private static func openai(_ text: String = "", tool: (name: String, input: String)? = nil, whole: Bool = false) -> Cable.Answer {
        var items: [[String: Any]] = [["type": "reasoning", "id": "rs_1", "summary": [Any](), "encrypted_content": "xyz"]]
        if let tool { items.append(["type": "function_call", "id": "fc_1", "call_id": "call_1", "name": tool.name, "arguments": tool.input, "status": "completed"]) }
        if !text.isEmpty { items.append(["type": "message", "id": "msg_1", "role": "assistant", "content": [["type": "output_text", "text": text, "annotations": [Any]()] as [String: Any]]]) }
        let answer: [String: Any] = ["id": "resp_1", "status": "completed", "error": NSNull(), "incomplete_details": NSNull(), "output": items]
        if whole { return Cable.Answer(pieces: [json(answer)]) }
        var all = [event(["type": "response.created", "response": ["id": "resp_1"]])]
        for item in items {
            var begun = item
            if begun["arguments"] != nil { begun["arguments"] = "" }
            all.append(event(["type": "response.output_item.added", "item": begun]))
            for piece in cut(item["arguments"] as? String ?? "", 9) { all.append(event(["type": "response.function_call_arguments.delta", "delta": piece])) }
            if item["type"] as? String == "message" { for piece in cut(text, 7) { all.append(event(["type": "response.output_text.delta", "delta": piece])) } }
            all.append(event(["type": "response.output_item.done", "item": item]))
        }
        all.append(event(["type": "response.completed", "response": answer]))
        return Cable.Answer(pieces: all, pause: 0.004)
    }

    /// As Google sends it: a call comes in one piece.
    private static func google(_ text: String = "", tool: (name: String, input: [String: Any])? = nil) -> Cable.Answer {
        var parts: [[String: Any]] = []
        if !text.isEmpty { parts.append(["text": text]) }
        if let tool { parts.append(["functionCall": ["name": tool.name, "args": tool.input] as [String: Any], "thoughtSignature": "abc"]) }
        let said: [String: Any] = ["role": "model", "parts": parts], nothing: [String: Any] = ["role": "model", "parts": [Any]()]
        let one: [String: Any] = ["content": said, "index": 0], two: [String: Any] = ["content": nothing, "finishReason": "STOP"]
        return Cable.Answer(pieces: [["candidates": [one]], ["candidates": [two]]].map { "data: " + json($0) + "\n\n" })
    }

    /// Whether a long document comes through whole from every company, what is seen meanwhile, and what goes wrong on the way.
    func flow() async {
        let cloud = Cloud(store), reading = Reading(store)
        for one in Provider.allCases { Key.allow(one, true) }
        for one in store.documents { store.delete(.document(one.id)) }
        let book = make(1, down: true), quad = "$a \\quad b$, $\\theta \\neq \\frac{1}{2}$"
        let line = "Докажите, что для каждого $n \\ge 1$ верно $\\sum_{k=1}^{n} k = \\frac{n(n+1)}{2}$, и объясните каждый шаг. "
        let sheet = "\\section*{Задача 1}\n" + String(repeating: line, count: 30) + "\n\n\(quad)\n\n\\section*{Задача 2}\n" + String(repeating: line, count: 30) + "\n\nПервая\u{2028}строка, вторая\u{85}строка\u{2029}и третья. Конец перевода."
        let given: [String: Any] = ["name": "Homework (Russian)", "text": sheet], proper = Self.json(given)
        // As it can come when nobody looks over it: one \ too few, and a line that really ends in the middle of the text.
        let loose = proper.replacingOccurrences(of: "a \\\\quad", with: "a \\quad").replacingOccurrences(of: "\\\\theta \\\\neq \\\\frac", with: "\\theta \\neq \\frac").replacingOccurrences(of: "2}\\n", with: "2}\n")
        check(loose != proper && (try? JSONSerialization.jsonObject(with: Data(loose.utf8))) == nil, "what should be broken is fine")
        let real = sheet.filter { $0 == " " }.count
        check(proper.contains("\u{2028}") && proper.contains("\u{85}"), "the odd ends of lines aren't sent as they are")

        func ask(_ model: String, _ answers: [Cable.Answer], strict: Bool = false) async -> (chat: Chat, seen: [String], awake: Bool) {
            Helper.answer(with: model)
            (Cable.next, Cable.asked, Cable.strict) = (answers, [], strict)
            let chat = Chat(), shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book)
            chat.open(book)
            chat.clear()
            var seen: [String] = [], awake = false
            chat.ask(Turn(text: "Translate this"), page: Task { Data() }, along: shelf.along(at: 0, for: "").texts, shelf: shelf)
            for _ in 0..<900 where chat.busy {
                if let now = chat.doing, seen.last != now { seen.append(now) }
                if UIApplication.shared.isIdleTimerDisabled { awake = true }
                await wait(0.03)
            }
            check(!chat.busy, "\(model): it never ends")
            return (chat, seen, awake)
        }
        /// The tools of a request that carry the new word.
        func eager(_ body: [String: Any]) -> [String] { (body["tools"] as? [[String: Any]] ?? []).filter { $0["eager_input_streaming"] != nil }.compactMap { $0["name"] as? String } }
        /// What was said and done so far, as it is sent back.
        func rows(_ body: [String: Any]?, _ key: String, _ inner: String) -> [[String: Any]] {
            let turns = body?[key] as? [[String: Any]] ?? []
            return turns.flatMap { turn -> [[String: Any]] in turn[inner] as? [[String: Any]] ?? [] }
        }
        func has(_ rows: [[String: Any]], _ wanted: [String: String]) -> Bool {
            rows.contains { row in wanted.allSatisfy { row[$0.key] as? String == $0.value } }
        }
        func numbers(_ seen: [String]) -> [Int] { seen.filter { $0.contains("typing") }.compactMap { Int($0.filter(\.isNumber)) } }
        /// Whether the file is there with everything in it.
        func whole(_ name: String, _ chat: Chat) {
            let files = store.documents.filter { $0.name.hasPrefix("Homework (Russian)") }
            check(files.count == 1, "\(name): \(files.count) files, trouble \(chat.turns.last?.trouble ?? "none"), answer \(chat.turns.last?.answer ?? "")")
            if let file = files.first, let place = try? cloud.file(file), let pdf = PDFDocument(url: place) {
                let text = (pdf.string ?? "").replacingOccurrences(of: "\n", with: " ")
                check(text.contains("Конец перевода") && text.contains("Задача 2"), "\(name): the end is missing in the file")
                say("    \(name): \(pdf.pageCount) pages, answer “\(chat.turns.last?.answer ?? "")”, trouble \(chat.turns.last?.trouble ?? "none")")
            } else { check(false, "\(name): the file can't be opened") }
            for file in files { store.delete(.document(file.id)) }
        }

        // Claude, with a company in between that doesn't know the new word.
        for strict in [false, true] {
            let name = strict ? "Claude, without the new word" : "Claude"
            let (chat, seen, awake) = await ask("claude-opus-5-6", [Self.anthropic("I'll type it.", tool: ("write", loose), pause: 0.004), Self.anthropic("It is there.")], strict: strict)
            whole(name, chat)
            let asked = Cable.asked
            say("    \(asked.count) requests, patience \(asked.map { $0.patience }), room \(asked.compactMap { $0.body["max_tokens"] as? Int }), the word on \(asked.map { eager($0.body) })")
            check(asked.count == (strict ? 4 : 2), "\(name): \(asked.count) requests")
            check(asked.allSatisfy { $0.body["max_tokens"] as? Int == 64_000 && $0.patience == 600 && $0.host == "api.anthropic.com" }, "\(name): not the right room or patience")
            let carried = asked.map { eager($0.body) }, wanted: [[String]] = strict ? [["write"], [], ["write"], []] : [["write"], ["write"]]
            check(carried == wanted, "\(name): the word is on the wrong tools")
            let counts = numbers(seen)
            say("    seen: \(seen), the screen stays on: \(awake)")
            check(counts.count > 1 && counts[0] > 1 && counts == counts.sorted() && (counts.last ?? 0) <= real + 40 && (counts.last ?? 0) > real / 3, "\(name): the words that are typed: \(counts) of \(real)")
            let sent = rows(asked.last?.body, "messages", "content")
            let input = sent.first { $0["type"] as? String == "tool_use" }?["input"] as? [String: Any]
            check(input?["text"] as? String == sheet, "\(name): what was typed has changed on the way")
            check(has(sent, ["type": "thinking", "signature": "abc"]), "\(name): its thought isn't sent back")
            check(has(sent, ["type": "tool_result", "tool_use_id": "toolu_1"]), "\(name): no result was sent back")
            check(chat.turns.last?.answer.hasSuffix("It is there.") == true && chat.turns.last?.trouble == nil, "\(name): the answer is “\(chat.turns.last?.answer ?? "")”")
        }
        check(!UIApplication.shared.isIdleTimerDisabled, "the screen stays on for good")

        // What can't be read at all: it hears so and goes on.
        do {
            let (chat, _, _) = await ask("claude-opus-5-6", [Self.anthropic(tool: ("write", String(proper.dropLast(200)))), Self.anthropic("Once more.", tool: ("write", proper)), Self.anthropic("Now it is there.")])
            whole("Claude, broken off once", chat)
            let sent = rows(Cable.asked.last?.body, "messages", "content")
            let results = sent.filter { $0["type"] as? String == "tool_result" }.compactMap { (($0["content"] as? [[String: Any]])?.first)?["text"] as? String }
            check(results.first == "The text is missing.", "what it hears about a broken call: \(results.first ?? "-")")
        }

        // What goes wrong on the way is said, and nothing half is saved.
        var bad: [(String, Cable.Answer, String)] = []
        bad.append(("too long", Self.anthropic(tool: ("write", String(proper.prefix(2000))), stop: "max_tokens"), "too long"))
        bad.append(("no end", Self.anthropic("Half an ans", stop: "nothing"), "broke off"))
        bad.append(("declined", Self.anthropic("", stop: "refusal"), "declined"))
        bad.append(("too many", Cable.Answer(status: 429, pieces: [#"{"type":"error","error":{"type":"rate_limit_error","message":"This would exceed your limit"}}"#]), "Too many"))
        bad.append(("wrong key", Cable.Answer(status: 401, pieces: [#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#]), "didn't accept"))
        bad.append(("overloaded on the way", Cable.Answer(pieces: [Self.event(["type": "error", "error": ["type": "overloaded_error", "message": "Overloaded"]])]), "Overloaded"))
        for (name, answer, want) in bad {
            let (chat, _, _) = await ask("claude-opus-5-6", [answer])
            let trouble = chat.turns.last?.trouble ?? "nothing"
            say("    \(name): “\(trouble)”")
            check(trouble != "nothing" && trouble.contains(want), "\(name): it says “\(trouble)”")
            check(store.documents.isEmpty, "\(name): something half was saved")
        }
        do {
            var answer = Self.anthropic("Half an answer and", stop: "nothing")
            answer.cut = true
            let (chat, _, _) = await ask("claude-opus-5-6", [answer])
            say("    the network goes: “\(chat.turns.last?.answer ?? "")”, “\(chat.turns.last?.trouble ?? "nothing")”")
            check(chat.turns.last?.trouble != nil && chat.turns.last?.answer.isEmpty == false, "the network goes: nothing is said, or what was there is gone")
        }

        // The user was in another app for too long, and comes back to a broken connection. Then it is asked once more by itself.
        func broken(_ answer: Cable.Answer, _ part: Double, left: Bool = true) -> Cable.Answer {
            var answer = answer
            (answer.pieces, answer.cut, answer.left) = (Array(answer.pieces.prefix(Int(Double(answer.pieces.count) * part))), true, left)
            return answer
        }
        say("    the app is \(UIApplication.shared.applicationState == .active ? "active" : UIApplication.shared.applicationState == .background ? "in the background" : "inactive")")
        do {
            let typing = Self.anthropic("I'll type it.", tool: ("write", proper), pause: 0.004)
            var (chat, seen, awake) = await ask("claude-opus-5-6", [broken(typing, 0.6), broken(typing, 0.4), Self.anthropic("Here it is.", tool: ("write", proper), pause: 0.004), Self.anthropic("It is there.")])
            whole("Left twice while it typed", chat)
            let bodies = Cable.asked.map { ($0.body["messages"] as? [Any])?.count ?? 0 }
            check(chat.turns.last?.answer == "I'll type it.\n\nIt is there." && chat.turns.last?.trouble == nil && Cable.asked.count == 4 && bodies[0] == bodies[2] && bodies[3] == bodies[0] + 2, "left while it typed: “\(chat.turns.last?.answer ?? "")”, \(chat.turns.last?.trouble ?? "no trouble"), messages \(bodies)")
            check(awake && numbers(seen).count > 3, "left while it typed: the screen stays on \(awake), seen \(seen)")
            say("    left while it typed: seen \(numbers(seen))")

            (chat, seen, awake) = await ask("claude-opus-5-6", [broken(typing, 0.6), Self.anthropic("I can't type this.")])
            check(chat.turns.last?.answer == "I'll type it.\n\nI can't type this." && chat.turns.last?.trouble == nil && Cable.asked.count == 2 && store.documents.isEmpty, "left, then only words: “\(chat.turns.last?.answer ?? "")”, \(Cable.asked.count) requests")

            (chat, seen, awake) = await ask("claude-opus-5-6", [Cable.Answer(pieces: Array(typing.pieces.prefix(4)), cut: true, left: true), Self.anthropic("Four.")])
            check(chat.turns.last?.answer == "Four." && chat.turns.last?.trouble == nil && Cable.asked.count == 2, "left while it thought: “\(chat.turns.last?.answer ?? "")”, \(Cable.asked.count) requests")

            (chat, seen, awake) = await ask("claude-opus-5-6", [Cable.Answer(pieces: Array(Self.anthropic("Half an answer and", stop: "nothing").pieces), cut: true, left: true), Self.anthropic("Never.")])
            check(chat.turns.last?.answer == "Half an answer and" && chat.turns.last?.trouble != nil && Cable.asked.count == 1, "left while it answered: “\(chat.turns.last?.answer ?? "")”, \(Cable.asked.count) requests")

            (chat, seen, awake) = await ask("claude-opus-5-6", [broken(typing, 0.6, left: false), Self.anthropic("Never.")])
            say("    broken, but nobody has left: “\(chat.turns.last?.trouble ?? "nothing")”")
            check(chat.turns.last?.trouble != nil && Cable.asked.count == 1 && store.documents.isEmpty, "broken, but nobody has left: \(Cable.asked.count) requests")

            (chat, seen, awake) = await ask("claude-opus-5-6", Array(repeating: broken(typing, 0.2), count: 6))
            check(chat.turns.last?.trouble != nil && Cable.asked.count == 4, "it breaks again and again: \(Cable.asked.count) requests, \(chat.turns.last?.trouble ?? "no trouble")")

            // Jobs without tools, such as tidying up or typing a notebook.
            (Cable.plain, Cable.asked, Cable.next) = (true, [], [broken(Self.anthropic("One two three four five six"), 0.7), Self.anthropic("All of it.")])
            var heard: [String] = []
            let said = try? await AI.talk(Model(id: "claude-opus-5-6", name: "Opus 5.6"), "Be short.", [["role": "user", "content": [["type": "text", "text": "Go"]]]], heard: { heard.append($0) })
            Cable.plain = false
            say("    a job without tools: heard \(heard)")
            check(said == "All of it." && heard.last == "All of it." && Cable.asked.count == 2, "a job without tools: “\(said ?? "nothing")”, \(Cable.asked.count) requests")
        }
        check(!UIApplication.shared.isIdleTimerDisabled, "the screen stays on for good after all that")

        // Those who are asked in Claude's form. They get neither the word nor more room than they have.
        for (model, host) in [("deepseek-flash", "api.deepseek.com"), ("kimi-k3.1-pro", "api.moonshot.ai")] {
            let (chat, seen, _) = await ask(model, [Self.anthropic(tool: ("write", proper), pause: 0.002), Self.anthropic("It is there.")])
            whole(model, chat)
            check(Cable.asked.count == 2 && Cable.asked.allSatisfy { $0.host == host && $0.body["max_tokens"] as? Int == 32_000 && eager($0.body).isEmpty }, "\(model): \(Cable.asked.map { ($0.host, $0.body["max_tokens"] ?? 0) })")
            check(!numbers(seen).isEmpty, "\(model): no words are counted: \(seen)")
        }

        // OpenAI, also for somebody who gets the answer only as a whole.
        for whole in [false, true] {
            let name = whole ? "ChatGPT as a whole" : "ChatGPT", refused = Cable.Answer(status: 400, pieces: [#"{"error":{"message":"Your organization must be verified to stream this model.","type":"invalid_request_error","param":"stream","code":"unsupported_value"}}"#])
            let call = Self.openai(tool: ("write", whole ? proper : loose), whole: whole), end = Self.openai("It is there.", whole: whole)
            let (chat, seen, _) = await ask("gpt-6.3-astra", whole ? [refused, call, refused, end] : [call, end])
            let files = store.documents.filter { $0.name.hasPrefix("Homework (Russian)") }
            check(files.count == 1 && chat.turns.last?.answer == "It is there." && chat.turns.last?.trouble == nil, "\(name): \(files.count) files, answer \(chat.turns.last?.answer ?? ""), trouble \(chat.turns.last?.trouble ?? "none")")
            for file in files { store.delete(.document(file.id)) }
            say("    \(name): \(Cable.asked.count) requests, room \(Cable.asked.compactMap { $0.body["max_output_tokens"] as? Int }), seen \(seen)")
            check(Cable.asked.allSatisfy { $0.host == "api.openai.com" && $0.body["max_output_tokens"] as? Int == 64_000 }, "\(name): not the right room")
            check(whole || !numbers(seen).isEmpty, "\(name): no words are counted: \(seen)")
            let items = Cable.asked.last?.body["input"] as? [[String: Any]] ?? []
            let back = has(items, ["type": "function_call", "call_id": "call_1"]) && has(items, ["type": "function_call_output", "call_id": "call_1"]) && has(items, ["encrypted_content": "xyz"])
            check(back, "\(name): what it did isn't sent back")
        }

        // Google.
        do {
            let (chat, _, _) = await ask("gemini-3.8-flash", [Self.google("I'll type it.", tool: ("write", given)), Self.google("It is there.")])
            whole("Gemini", chat)
            check(Cable.asked.count == 2 && Cable.asked.allSatisfy { $0.host == "generativelanguage.googleapis.com" && ($0.body["generationConfig"] as? [String: Any])?["maxOutputTokens"] as? Int == 64_000 }, "Gemini: not the right requests")
            let parts = rows(Cable.asked.last?.body, "contents", "parts")
            let heard = parts.contains { part in (part["functionResponse"] as? [String: Any])?["name"] as? String == "write" }
            check(has(parts, ["thoughtSignature": "abc"]) && heard, "Gemini: what it did isn't sent back")
        }

        // Somebody stops it while it types.
        do {
            Helper.answer(with: "claude-opus-5-6")
            (Cable.next, Cable.asked, Cable.strict) = ([Self.anthropic(tool: ("write", proper), pause: 0.01), Self.anthropic("It is there.")], [], false)
            let chat = Chat(), shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book)
            chat.open(book)
            chat.clear()
            chat.ask(Turn(text: "Translate this"), page: Task { Data() }, along: [], shelf: shelf)
            await wait(1.2)
            chat.stop()
            for _ in 0..<60 where chat.busy { await wait(0.05) }
            await wait(0.5)
            check(!chat.busy && Cable.asked.count == 1 && store.documents.isEmpty && !UIApplication.shared.isIdleTimerDisabled, "stopped: busy \(chat.busy), \(Cable.asked.count) requests, \(store.documents.count) files")
            say("    stopped: “\(chat.turns.last?.trouble ?? "nothing")”")
        }
        say("flow: \(wrong) things wrong")
    }
}
