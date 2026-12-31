"""Asks a stand-in for OpenAI with the app's own code. What is sent is held against the types of OpenAI's own package."""
import http.server, json, pathlib, re, subprocess, threading
from openai.types.responses import response_create_params as params, ResponseStreamEvent, Response
from pydantic import TypeAdapter, ConfigDict

def part(text, start):
    at = text.index("\n" + start); return text[at:text.index("\n}\n", at) + 3]
source = pathlib.Path("SquaredNotebook/AI.swift").read_text()
def inner(start): at = source.index(start); return source[at:source.index("\n    }\n", at) + 7]
chat = part(source, "enum ChatGPT {").replace("https://api.openai.com/v1/", "http://127.0.0.1:8123/v1/")
assert "8123" in chat
swift = """import Foundation
struct Model { var id: String }
enum Provider: String { case claude, chatgpt, deepseek, kimi; var name: String { self == .chatgpt ? "ChatGPT" : rawValue } }
extension URLSession { static var own: URLSession { .shared } }
struct Trouble: Error, CustomStringConvertible { let text: String; var status = 0; var description: String { text }
    init(text: LocalizedStringResource) { self.text = String(localized: text) }
    init(said: String, status: Int = 0) { (text, self.status) = (said, status) } }
enum AI {
""" + "".join(inner(x) for x in ["    fileprivate static var broken", "    struct Reply {", "    static func events(", "    fileprivate static func message("] if x != "    fileprivate static var broken") \
 + '    fileprivate static var broken: LocalizedStringResource { "The answer broke off. Check the connection and ask again." }\n}\nenum Claude {\n' + inner("    fileprivate static func words(") + "}\n" + chat \
 + pathlib.Path(".github/chatgpt/main.swift").read_text()
out = pathlib.Path("t"); out.mkdir(exist_ok=True); (out / "main.swift").write_text(swift)

check, event, whole = TypeAdapter(params.ResponseCreateParams), TypeAdapter(ResponseStreamEvent), TypeAdapter(Response)
wrong = []
def message(content): return {"type": "message", "id": "m", "role": "assistant", "status": "completed", "phase": None, "content": content}
def text(words): return {"type": "output_text", "text": words, "annotations": []}
def response(status="completed", output=[], **more): return dict({"id": "r", "object": "response", "created_at": 1, "model": "gpt-6.3-astra", "status": status, "output": output, "parallel_tool_calls": True, "tool_choice": "auto", "tools": [], "error": None, "incomplete_details": None}, **more)
def delta(words): return {"type": "response.output_text.delta", "delta": words, "content_index": 0, "output_index": 0, "item_id": "m", "logprobs": []}
def done(item): return {"type": "response.output_item.done", "item": item, "output_index": 0}
def end(kind="completed", **more): return {"type": "response." + kind, "response": response(kind, **more)}

class Stand(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        try: check.validate_python(body)
        except Exception as error: wrong.append(str(error)[:1500])
        if body["store"] is not False or self.headers["Authorization"] != "Bearer k": wrong.append("store or key")
        mode, items = body["instructions"].split("\n\n")[0], body["input"]
        if mode == "answer":
            kinds = [i.get("type", i.get("role")) for i in items]
            print("sent:", kinds)
            if kinds != ["user", "assistant", "user", "reasoning", "message", "function_call", "function_call_output", "user"] or items[3].get("encrypted_content") != "xyz" or "phase" in items[4] or body["reasoning"]["effort"] != "low": wrong.append(f"the way back: {items}")
        refused = {"broke": (429, "You exceeded your current quota, please check your plan and billing details."), "key": (401, "Incorrect API key provided")}.get(mode)
        if mode == "unverified" and body["stream"]: refused = (400, "Your organization must be verified to stream this model. Please go to ...")
        if refused: return self.send(refused[0], json.dumps({"error": {"message": refused[1], "type": "x", "code": "x", "param": None}}).encode())
        if mode == "unverified":
            answer = response(output=[message([text("As a whole")])]); whole.validate_python(answer)
            return self.send(200, json.dumps(answer).encode())
        events = {
            "tool": [delta("Let me "), delta("look."), done({"type": "reasoning", "id": "rs", "summary": [], "encrypted_content": "xyz", "status": None}), done(message([text("Let me look.")])), done({"type": "function_call", "id": "f", "call_id": "call_1", "name": "read", "arguments": '{"item":"n3"}', "status": "completed"}), end()],
            "answer": [delta("Two "), delta("words"), done(message([text("Two words")])), end()],
            "long": [delta("Two"), end("incomplete", incomplete_details={"reason": "max_output_tokens"})],
            "filter": [end("incomplete", incomplete_details={"reason": "content_filter"})],
            "refuses": [done(message([{"type": "refusal", "refusal": "No."}])), end()],
            "fails": [end("failed", error={"code": "server_error", "message": "Oh"})],
            "cut": [delta("Two")],
        }[mode]
        for at, one in enumerate(events): one["sequence_number"] = at; event.validate_python(one)
        self.send(200, "".join(f"event: {one['type']}\ndata: {json.dumps(one)}\n\n" for one in events).encode())
    def send(self, status, body):
        self.send_response(status); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

server = http.server.ThreadingHTTPServer(("127.0.0.1", 8123), Stand); threading.Thread(target=server.serve_forever, daemon=True).start()
subprocess.run(["swiftc", "-swift-version", "5", "t/main.swift", "-o", "t/try"], check=True)
code = subprocess.run(["t/try"], timeout=60).returncode
print(*wrong, sep="\n"); raise SystemExit(code or bool(wrong))
