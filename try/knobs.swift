import UIKit

extension Try {
    /// "knobs": while one types in something, its corner still makes it larger and its bin throws it away, also where the field
    /// for the words lies over them. What was typed is kept, and undo brings all of it back.
    func knobs() async {
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        UserDefaults.standard.set(true, forKey: "pencil")
        guard let window = view.window else { return say("WRONG no window") }
        var tried = 0
        func holder() -> Holder? { strip.page?.canvas.subviews.compactMap { $0 as? Holder }.first }
        /// What a finger would touch there.
        func under(_ at: CGPoint) -> (String, Bool) {
            guard let view = window.hitTest(at, with: nil) else { return ("nothing", false) }
            return ("\(type(of: view))", holder().map { view.isDescendant(of: $0) } ?? false)
        }
        for (kind, top) in [("a text", 300.0), ("a text", 20), ("a note", 300), ("a note", 20), ("a table", 300)] {
            for deed in ["the corner", "the bin", "the words"] {
                tried += 1
                let name = "\(kind) at \(Int(top)), \(deed)", book = make(1, down: false)
                open(book)
                await wait(0.5)
                desk.pick(.text)
                guard let page = strip.page else { check(false, "\(name): no page"); continue }
                let small = kind == "a text"
                var new = Thing(small ? .text : kind == "a note" ? .note : .box, from: CGPoint(x: 200, y: top), to: CGPoint(x: small ? 240 : 420, y: top + (small ? 32 : 140)), color: kind == "a note" ? "FFD84D" : "2338B8")
                if kind == "a table" {
                    new.table = Cells([["A", "B"], ["C", "D"]], head: true)
                    new.arrange()
                } else {
                    new.words = "Some words"
                    new.grow()
                }
                desk.lay([new], on: page.id)
                page.hold(new.id)
                page.write(page.things[0], kind == "a table" ? 3 : 0)
                guard let field = page.writing?.field else { check(false, "\(name): nobody can type"); desk.close(); continue }
                field.text = field.text + " and more"
                page.textViewDidChange(field)
                await wait(0.1)
                let typed = field.text ?? ""
                func words(_ thing: Thing?) -> String { thing?.table?.words(1, 1) ?? thing?.words ?? "nothing" }
                guard let old = page.writing?.thing else { check(false, "\(name): typing has ended by itself"); desk.close(); continue }
                let place = page.convert(page.place(of: old.box), to: nil)
                switch deed {
                case "the corner":
                    let from = CGPoint(x: place.maxX, y: place.maxY), view = under(CGPoint(x: from.x - 6, y: from.y - 6))
                    check(view.1, "\(name): a finger there touches \(view.0)")
                    Finger.kind = .direct
                    await play([Glide(from: from, to: CGPoint(x: from.x + 110, y: from.y + 60), start: 0.02, long: 0.3)])
                    await wait(0.2)
                    guard let now = page.writing?.thing else { check(false, "\(name): typing has ended"); break }
                    check(now.box.width > old.box.width + 30 && now.box.height > old.box.height + 10, "\(name): it was \(old.box.size) and is \(now.box.size)")
                    if small { check(now.letters > old.letters * 1.15, "\(name): the letters were \(old.letters) and are \(now.letters)") }
                    page.letGo()
                    await wait(0.3)
                    desk.flush()
                    let kept = store[book]?.things(page.id).first
                    check(words(kept) == typed && kept?.box.size == page.things.first?.box.size, "\(name): kept is “\(words(kept))”, \(kept?.box.size ?? .zero)")
                case "the bin":
                    guard let bin = holder()?.subviews.compactMap({ $0 as? UIButton }).first(where: { $0.accessibilityIdentifier == "holder.bin" || $0.accessibilityLabel == String(localized: "Delete the picture") }) else { check(false, "\(name): no bin"); break }
                    for button in holder()?.subviews.compactMap({ $0 as? UIButton }).filter({ !$0.isHidden }) ?? [] {
                        let at = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil), view = under(at)
                        check(view.1, "\(name): a finger on “\(button.accessibilityLabel ?? "?")” at \(Int(at.x)) \(Int(at.y)) touches \(view.0)")
                    }
                    bin.sendActions(for: .touchUpInside)
                    await wait(0.3)
                    check(page.things.isEmpty && page.writing == nil && strip.hands.isEmpty, "\(name): \(page.things.count) things are still there, \(page.writing == nil ? "nobody" : "somebody") types")
                    desk.undo()
                    await wait(0.4)
                    check(words(page.things.first) == typed, "\(name): undo brings back “\(words(page.things.first))”")
                default:
                    // In the middle of the words the field is touched, to set the cursor.
                    let room = field.convert(field.bounds, to: nil), at = CGPoint(x: kind == "a table" ? room.midX : min(place.minX + 24, room.maxX - 2), y: kind == "a table" ? room.midY : min(place.midY, room.maxY - 2)), view = window.hitTest(at, with: nil)
                    check(view?.isDescendant(of: field) == true, "\(name): a finger on the words touches \(view.map { "\(type(of: $0))" } ?? "nothing")")
                }
                desk.close()
                store.delete(.notebook(book))
            }
        }
        say("knobs: \(tried) times, \(wrong) things wrong")
    }
}
