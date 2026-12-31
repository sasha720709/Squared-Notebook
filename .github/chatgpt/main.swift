let key = "k", model = Model(id: "gpt-6.3-astra")
let tools: [[String: Any]] = [["name": "read", "description": "Reads", "input_schema": ["type": "object", "properties": ["item": ["type": "string"], "from": ["type": "integer"]], "required": ["item"]]]]
let picture: [String: Any] = ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": "QUJD"]]
func go(_ mode: String, _ messages: [[String: Any]], effort: String? = nil) async -> (AI.Reply?, String) {
    var said = ""
    do {
        let reply = try await ChatGPT.run(key, model, [["type": "text", "text": mode], ["type": "text", "text": "along", "cache_control": ["type": "ephemeral"]]], messages, effort: effort, room: 2000, tools: tools) { said += $0 }
        return (reply, said)
    } catch { return (nil, "\(error)") }
}
func expect(_ yes: Bool, _ what: String) { print(yes ? "ok  " : "BAD ", what); if !yes { failed = true } }
var failed = false
let ask: [[String: Any]] = [["role": "user", "content": "before"], ["role": "assistant", "content": "earlier"], ["role": "user", "content": [picture, ["type": "text", "text": "why?"]]]]
let (one, first) = await go("tool", ask)
expect(first == "Let me look." && one?.calls.count == 1 && one?.calls.first?.id == "call_1" && one?.calls.first?.input["item"] as? String == "n3", "calls a tool: \(first)")
let next = ask + [["role": "assistant", "content": one?.parts ?? []], ["role": "user", "content": [["type": "tool_result", "tool_use_id": "call_1", "name": "read", "content": [["type": "text", "text": "page"], picture]]]], ["role": "user", "content": [["type": "text", "text": "Answer now."]]]]
expect(await go("answer", next, effort: "low").1 == "Two words", "answers with what it saw")
expect(await go("unverified", ask).1 == "As a whole", "answers as a whole without an ID")
for (mode, words) in [("broke", "no money"), ("key", "didn't accept"), ("long", "too long"), ("refuses", "declined"), ("filter", "declined"), ("fails", "overloaded"), ("cut", "broke off")] {
    let said = await go(mode, ask).1
    expect(said.contains(words), "\(mode): \(said)")
}
exit(failed ? 1 : 0)
