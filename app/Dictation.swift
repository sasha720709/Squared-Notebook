import SwiftUI

/// What is said becomes words on the page.
extension Desk {
    /// The button in the bar: begins to listen, or writes down what was said.
    func dictate() {
        switch voice.state {
        case .off:
            Steps.log("speech")
            Task {
                await voice.start()
                if voice.state == .off, let words = voice.trouble { trouble = words }
            }
        case .listening:
            Task {
                let said = await voice.finish([])
                if let said, !gone { strip.page?.lay(words: said) } else if let words = voice.trouble { trouble = words }
            }
        case .writing: break
        }
    }

    func stick(_ sticker: Sticker) {
        guard let id = notebook, let page = strip.page else { return }
        Steps.log("sticker")
        let wide = page.handy(96)
        var middle = page.middle
        // The next one doesn't hide the last.
        for _ in 0..<8 where page.pictures.contains(where: { hypot($0.box.midX - middle.x, $0.box.midY - middle.y) < wide / 4 }) { middle = CGPoint(x: middle.x + wide / 3, y: middle.y + wide / 3) }
        do { page.add(try sticker.keep(in: id, at: middle, on: page.size, wide: wide)) } catch { trouble = error.localizedDescription }
    }
}

struct SpeechButton: View {
    let desk: Desk
    let size: Double

    var body: some View {
        let on = desk.voice.state != .off
        Button { desk.dictate() } label: { BarSign(item: .speech, size: size, symbol: on ? "mic.fill" : nil, lit: on) }
            .buttonStyle(Springy(depth: 0.82, lift: 1)).accessibilityLabel(BarItem.speech.name)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// While somebody speaks: how loud it is, and the two ways to end it.
struct Dictating: View {
    let desk: Desk
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let voice = desk.voice
        ZStack {
            if voice.state != .off {
                HStack(spacing: 4) {
                    button("Cancel", "xmark") { voice.cancel() }
                    if voice.state == .listening { Waves(levels: voice.levels).frame(width: 170, height: 40) } else { ProgressView().frame(width: 170, height: 40) }
                    button("Done", "checkmark") { desk.dictate() }.disabled(voice.state == .writing)
                }
                .padding(.horizontal, 6).frame(height: 52)
                .modifier(Glass(shape: Capsule(), steady: true))
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                .accessibilityElement(children: .contain).accessibilityIdentifier("dictating")
            }
        }
        .animation(.smooth(duration: 0.25), value: voice.state)
        .task(id: voice.state) {
            // Apple writes down a minute at a time. What was said until then isn't lost.
            guard voice.state == .listening else { return }
            try? await Task.sleep(for: .seconds(57))
            if !Task.isCancelled, voice.state == .listening { desk.dictate() }
        }
        .onChange(of: phase) { if phase == .background, voice.state == .listening { desk.dictate() } }
    }

    private func button(_ name: LocalizedStringKey, _ symbol: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(Springy(depth: 0.82)).accessibilityLabel(name)
    }
}
