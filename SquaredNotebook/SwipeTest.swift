import PencilKit
import SwiftUI

/// A test for testers only, to feel it: a note is pushed off the top of one device and lands on the other, ready to be
/// written on. It is always the same note, nothing of the user's is sent. The texts aren't translated for that reason.
struct SwipeRow: View {
    @State private var page = false

    var body: some View {
        Button { page = true } label: { Label { Text(verbatim: "Swipe test") } icon: { Image(systemName: "arrow.up.doc") } }
            .foregroundStyle(.primary)
            .fullScreenCover(isPresented: $page) { SwipePage() }
    }
}

struct SwipePage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var link = Bumping(swipes: true)
    /// The note is here. At first it is on the iPhone.
    @State private var here = Phone.here
    /// How far it is from its place.
    @State private var away = 0.0
    /// It flies off or comes in, and no finger leads it.
    @State private var flies = false
    /// Far enough to go when it is let go now.
    @State private var ready = false
    @State private var ink = PKDrawing()
    @State private var heavy = UIImpactFeedbackGenerator(style: .medium)

    var body: some View {
        GeometryReader { room in
            let tall = room.size.height
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                if !here { Text(verbatim: waits).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(40) }
                if here {
                    note(tall).offset(y: away).scaleEffect(1 + away / tall * 0.12, anchor: .bottom)
                }
                // The other one's note looks in from below while it is pulled there.
                if link.pulled > 0 {
                    note(tall).allowsHitTesting(false).offset(y: tall * (1 - 0.2 * link.pulled))
                        .animation(.interactiveSpring(duration: 0.12), value: link.pulled)
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(width: room.size.width, height: tall)
            .onChange(of: link.landed) { arrive(tall) }
        }
        .overlay { glow }
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).modifier(Glass(shape: Circle())) }
                .foregroundStyle(.primary).padding(.horizontal, 18).padding(.top, 6)
        }
        .animation(.smooth(duration: 0.3), value: link.target)
        .onAppear { link.start() }
        .onDisappear { link.stop() }
        .onChange(of: phase) { if phase == .active { link.start() } else if phase == .background { link.stop() } }
        // It would be lost on the way, and the finger with it.
        .onChange(of: link.target) { if link.target == nil, !flies { withAnimation(.spring(duration: 0.35)) { (away, ready) = (0, false) } } }
    }

    private var waits: String {
        if let trouble = link.trouble { return trouble }
        return link.target.map { "Push the note off \($0)" } ?? "Open the swipe test on the other device too"
    }

    private func note(_ tall: Double) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: "Lab report outline").font(.title.bold())
                Text(verbatim: "Does the swing time depend on the weight?")
                Text(verbatim: "☐  Three measurements per weight\n☐  Graph with error bars\n☐  Compare with the formula").lineSpacing(8)
            }
            .foregroundStyle(.black).padding(28).padding(.top, 8)
            if !Phone.here { SwipePaper(ink: $ink) }
        }
        .frame(maxWidth: 720, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) { handle(tall) }
        .background(.white, in: .rect(cornerRadius: 30))
        .clipShape(.rect(cornerRadius: 30))
        .shadow(color: .black.opacity(0.16), radius: 22, y: 8)
        .padding(.horizontal, 16).padding(.top, 62).padding(.bottom, 10)
    }

    /// Only there while the other device is near: the rest of the note stays free for scrolling and writing.
    @ViewBuilder private func handle(_ tall: Double) -> some View {
        if let target = link.target {
            VStack(spacing: 8) {
                Capsule().frame(width: 54, height: 5)
                Text(verbatim: target).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(ready ? Color.green : Color.vivid)
            .frame(maxWidth: .infinity).frame(height: 84)
            .background(.white)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { drag in
                guard !flies else { return }
                // Downwards it gives way a little and comes back.
                away = drag.translation.height < 0 ? drag.translation.height : drag.translation.height * 0.15
                link.pull(-away / (tall * 0.5))
                if ready != goes(drag, tall) {
                    ready.toggle()
                    if ready { heavy.impactOccurred() }
                }
            }.onEnded { drag in
                guard !flies else { return }
                if goes(drag, tall) { leave(tall, speed: -drag.velocity.height) } else {
                    link.pull(0)
                    withAnimation(.spring(duration: 0.4, bounce: 0.25)) { (away, ready) = (0, false) }
                }
            })
        }
    }

    /// A quick flick is enough, or a slow pull over a third of the screen.
    private func goes(_ drag: DragGesture.Value, _ tall: Double) -> Bool {
        drag.translation.height < -30 && drag.predictedEndTranslation.height < -tall * 0.35
    }

    private func leave(_ tall: Double, speed: Double) {
        flies = true
        link.land()
        // As fast as the finger was, but never so slow that one waits for it.
        let left = tall * 1.15 + away, time = min(max(left / max(speed, 1), 0.14), 0.3)
        withAnimation(.easeOut(duration: time)) { away = -tall * 1.15 } completion: {
            (here, away, flies, ready, ink) = (false, 0, false, false, PKDrawing())
        }
    }

    private func arrive(_ tall: Double) {
        var plain = Transaction()
        plain.disablesAnimations = true
        // From where it looked in.
        withTransaction(plain) { (here, away, flies, ready, ink) = (true, tall * 0.8, true, false, PKDrawing()) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        // Only once it stands there, or it would begin at its end.
        Task {
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(.spring(duration: 0.5, bounce: 0.22)) { away = 0 } completion: { flies = false }
        }
    }

    /// The edge lights up as far as the note has been pulled on the other device.
    private var glow: some View {
        RoundedRectangle(cornerRadius: 40, style: .continuous).strokeBorder(Color.vivid, lineWidth: 10).blur(radius: 9)
            .opacity(min(link.pulled * 1.6, 1)).animation(.smooth(duration: 0.2), value: link.pulled)
            .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// To write on the note that came, with the Pencil or a finger. Nothing of it is kept.
private struct SwipePaper: UIViewRepresentable {
    @Binding var ink: PKDrawing

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1), width: 3)
        canvas.drawing = ink
        return canvas
    }
    func updateUIView(_ canvas: PKCanvasView, context: Context) {}
}
