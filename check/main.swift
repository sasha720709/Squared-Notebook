import Foundation
let whole = try Data(contentsOf: URL(filePath: "/tmp/whole")), size = Int64(whole.count)
let part = URL(filePath: "/tmp/model.part")
func bring(_ path: String) async throws { try await Pieces.load(URL(string: "http://127.0.0.1:8901/" + path)!, size: size, into: part, piece: 500_000, session: .shared, pause: 0.02) { _ in } }
func check(_ name: String, _ right: Bool) { print(right ? "PASS" : "FAIL", name); if !right { exit(1) } }
func clean() { try? FileManager.default.removeItem(at: part) }
clean(); try await bring("cut"); check("connections that break", try Data(contentsOf: part) == whole)
clean(); try await bring("moved"); check("sent on to another place", try Data(contentsOf: part) == whole)
clean(); try await bring("whole"); check("whole file at once", try Data(contentsOf: part) == whole)
clean(); try whole.prefix(1_234_567).write(to: part); try await bring("cut"); check("goes on after closing the app", try Data(contentsOf: part) == whole)
clean(); do { try await bring("none"); check("missing file", false) } catch is Pieces.Refused { check("missing file", true) }
clean(); do { try await bring("dead"); check("gives up", false) } catch is URLError { check("gives up", true) }
clean(); let work = Task { try await bring("dead") }; work.cancel()
do { try await work.value; check("Stop", false) } catch { check("Stop", true) }
