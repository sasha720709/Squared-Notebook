"""The check "typing" as a test inside the app, for the night: python3 tools/typing-tests.py <folder>

Writes TypingTests.swift for the newest app and store/TypingTests.swift for the app in the App Store, which has no tables,
no comments and no AI that changes pages. Each belongs into `Inside/` of the branch with the night's tests."""
import pathlib, sys

here = pathlib.Path(__file__).resolve().parent.parent
text = (here / 'try/typing.swift').read_text()
core, _ = text.split('extension Try {')
core = core.replace('import PencilKit\nimport UIKit\n', '')

HEAD = '''import PencilKit
import UIKit
import XCTest
@testable import SquaredNotebook

// Made of `try/typing.swift` by `tools/typing-tests.py`, both on the branch `symbols`. Changes belong there.
'''
TAIL = '''@MainActor
final class TypingTests: NightCase {
    private func run(_ work: (Meanwhile) async -> Void) async throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "an iPhone only shows notebooks")
        empty()
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        var told = 0
        await work(Meanwhile(Store(), in: window, say: { Night.note($0) }, check: { right, what in
            guard !right else { return }
            told += 1
            if told < 40 { XCTFail(what) }
        }, trying: { Night.trying($0) }))
    }

    func testTypingInANote() async throws { try await run { await $0.alone(.note); await $0.each(.note) } }
    func testTypingWords() async throws { try await run { await $0.alone(.words); await $0.each(.words) } }
    func testTypingInANewNote() async throws { try await run { await $0.alone(.sticky); await $0.each(.sticky) } }
    func testTypingNewWords() async throws { try await run { await $0.begun(); await $0.alone(.fresh); await $0.each(.fresh) } }
    func testTypingInARectangle() async throws { try await run { await $0.alone(.box); await $0.each(.box) } }
    func testTypingInATable() async throws { try await run { await $0.alone(.cell); await $0.each(.cell) } } // 1.1
    func testTypingInTheLastCell() async throws { try await run { await $0.alone(.last); await $0.each(.last) } } // 1.1
    func testTypingByChance() async throws { try await run { await $0.many(Int(Night.seed % 100_000), 400, 180) } }
}
'''


def made(store):
    lines = (HEAD + core + TAIL).split('\n')
    if store: lines = [line.replace('// 1.0: ', '') for line in lines if not line.endswith('// 1.1')]
    return '\n'.join(line.removesuffix(' // 1.1') for line in lines if '// 1.0: ' not in line)


out = pathlib.Path(sys.argv[1])
(out / 'store').mkdir(parents=True, exist_ok=True)
(out / 'TypingTests.swift').write_text(made(False))
(out / 'store/TypingTests.swift').write_text(made(True))
