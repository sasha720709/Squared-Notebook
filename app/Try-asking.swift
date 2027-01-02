import SwiftUI
import UIKit

/// The window for questions over the page, with what decides how large it is.
private struct PausesAsking: View {
    let id: UUID
    let desk: Desk
    let chat: Chat
    @Bindable var spot: Spot

    var body: some View {
        AskPanel(id: id, desk: desk, chat: chat, form: .window, area: spot.area, typing: spot.typing)
            .frame(width: spot.area.width, height: spot.area.height, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
    }

    @Observable final class Spot {
        var area = CGSize(width: 900, height: 1100)
        var typing = false
    }
}

extension Try {
    /// "pauses asking": the window with a long answer was put low on the page, and then the keyboard comes. It has to go up
    /// at once, and be as high as there is room. Before 2027-01-02 it got lower step by step, down to 260.
    func pausesWhileAsking() async {
        let pulse = Pulse()
        defer { pulse.stop() }
        let book = make(2, down: false), asking = Desk(), chat = Chat(), spot = PausesAsking.Spot()
        let long = (1...40).map { "\($0). A step of the solution that takes a whole line of the answer." }.joined(separator: "\n")
        try! Disk.write(JSONEncoder().encode([Turn(text: "How do I solve this?", answer: long)]), to: Disk.folder(book).appending(path: "chat.json"))
        asking.open(book, in: store, reading: false)
        asking.panelSize = CGSize(width: 364, height: 0)
        asking.panelAt = CGPoint(x: 300, y: 600)
        chat.open(book)
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        let shown = PausesAsking(id: book, desk: asking, chat: chat, spot: spot)
        let host = UIHostingController(rootView: shown.environment(store).environment(cloud).environment(icloud).environment(reading))
        addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 900, height: 1100)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        chat.answers.show(chat.turns, busy: false, doing: chat.doing)
        chat.answers.warm()
        await wait(3)
        func place() -> CGRect { asking.covers["answers"] ?? .zero }
        let first = place()
        say("before: from \(Int(first.minY)) to \(Int(first.maxY)), the answer is \(Int(chat.answers.long)) high")
        check(abs(first.height - 488) < 2, "the window is \(first.height) high and not 488")
        for typed in [true, false, true] {
            await wait(0.4)
            _ = pulse.take()
            spot.area = CGSize(width: 900, height: typed ? 750 : 1100)
            spot.typing = typed
            var heights: [Int] = []
            for _ in 0..<50 {
                await wait(0.02)
                let now = Int(place().height.rounded())
                if heights.last != now { heights.append(now) }
            }
            let now = place(), right = typed ? 540.0 : 488.0
            say("\(typed ? "while typing" : "afterwards"): from \(Int(now.minY)) to \(Int(now.maxY)), its heights on the way \(heights.prefix(12)), " + pulse.take())
            check(abs(now.height - right) < 2, "the window is \(now.height) high and not \(right)")
            check(!typed || now.maxY <= 751, "the window reaches \(now.maxY - 750) points under the keyboard")
            check(heights.count < 6, "the window had \(heights.count) heights on the way")
        }
        chat.close(asking)
        asking.close()
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
        say("pauses asking: \(wrong) things wrong")
    }
}
