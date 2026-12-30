import XCTest
@testable import SquaredNotebook

/// Finding things, answers of two devices, the bar, and other small rules.
@MainActor
final class SearchTests: NightCase {
    func testTheRightPageComesFirst() {
        let pages = ["Breadth-first search visits a graph layer by layer", "Dijkstra uses a priority queue", "משפט המאסטר לנוסחאות נסיגה", "Поиск в ширину и очередь", ""]
        func best(_ ask: String) -> Int? { let points = WordIndex.rank(pages, ask); return points.max().flatMap { $0 > 0 ? points.firstIndex(of: $0) : nil } }
        XCTAssertEqual(best("graph search"), 0)
        XCTAssertEqual(best("DIJKSTRA"), 1)
        XCTAssertEqual(best("המשפט"), 2)
        XCTAssertEqual(best("очереди"), 3)
        XCTAssertNil(best("quantum"))
        XCTAssertNil(best(""))
        XCTAssertNil(best("!!! ???"))
    }

    func testStrangeRequests() {
        var dice = Dice(Night.seed)
        for _ in 0..<500 {
            let text = String(String.UnicodeScalarView((0..<Int.random(in: 0...60, using: &dice)).compactMap { _ in Unicode.Scalar(UInt32.random(in: 0...0x1FFFF, using: &dice)) }))
            XCTAssertTrue(WordIndex.rank([text, "one two", text + text], text).allSatisfy(\.isFinite))
        }
    }

    func testAnswersOfTwoDevices() throws {
        let one = Turn(text: "one", answer: "1"), two = Turn(text: "two", answer: "2"), three = Turn(text: "three", answer: "3"), coder = JSONEncoder()
        let both = try XCTUnwrap(Turn.joined(try coder.encode([one, two]), try coder.encode([two, three])))
        XCTAssertEqual(try JSONDecoder().decode([Turn].self, from: both).map(\.text), ["one", "two", "three"])
        XCTAssertNil(Turn.joined(nil, nil))
        XCTAssertNotNil(Turn.joined(Data("damaged".utf8), try coder.encode([one])))
    }

    func testTheBar() {
        for kind in TopBar.Kind.allCases {
            var bar = TopBar(Data("damaged".utf8), kind)
            bar.move(.home, to: nil)
            XCTAssertNotNil(bar.place(of: .home), "the way home can't be put away")
            bar.move(.pen, to: nil)
            XCTAssertNil(bar.place(of: .pen))
            bar.move(.pen, to: .left, at: 0)
            XCTAssertEqual(TopBar(bar.data, kind), bar)
        }
        var dice = Dice(Night.seed), bar = TopBar.usual
        for _ in 0..<2000 {
            let zone = Bool.random(using: &dice) ? TopBar.Zone.allCases.randomElement(using: &dice) : nil
            bar.move(BarItem.allCases.randomElement(using: &dice)!, to: zone, at: Int.random(in: 0...3, using: &dice))
            let all = TopBar.Zone.allCases.flatMap { bar[$0].map(\.item) }
            XCTAssertEqual(all.count, Set(all).count, "a button is there twice")
            XCTAssertTrue(all.contains(.home))
        }
    }

    func testWhichKeyIsWhose() {
        XCTAssertEqual(Provider.of("sk-ant-api03-x"), .claude)
        XCTAssertEqual(Provider.of("AIzaSomething"), .gemini)
    }

    func testEveryUpdateSaysSomething() {
        for change in News.updates.joined() {
            XCTAssertFalse(String(localized: change.title).isEmpty || String(localized: change.text).isEmpty)
            XCTAssertNotNil(UIImage(systemName: change.sign), "“\(change.title)” has no picture: \(change.sign)")
        }
        let drawn: Set<BarItem> = [.fountain, .liner, .brush, .pencil, .laser]
        for item in BarItem.allCases where !drawn.contains(item) { XCTAssertNotNil(UIImage(systemName: item.symbol), item.symbol) }
        XCTAssertNotNil(UIImage(named: "Mark"))
        XCTAssertNotNil(UIImage(named: "Gemini"))
    }
}
