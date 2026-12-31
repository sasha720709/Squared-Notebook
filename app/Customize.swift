import SwiftUI

/// Everything that people set up for themselves, for all notebooks at once: the colours, the buttons and the pen. It has
/// its own place in the menu, where it is called Appearance.
struct Customize: View {
    @Environment(\.dismiss) private var dismiss
    @State private var arranging = false
    @AppStorage(TopBar.solidKey) private var solid = true
    @AppStorage(TopBar.staysKey) private var stays = false
    @AppStorage("gestures") private var gestures = true
    @AppStorage("palm") private var palm = true
    @AppStorage("pull.adds") private var pulls = true
    @AppStorage("import.opens") private var opening = true

    var body: some View {
        NavigationStack {
            Sheeted {
                ThemeSettings()
                FamiliarSettings()
                Section {
                    Toggle("Bar at the top", isOn: $solid).accessibilityIdentifier("bar")
                    Button { arranging = true } label: { LabeledContent("Arrange the buttons") { Image(systemName: "slider.horizontal.below.rectangle") } }.foregroundStyle(.primary)
                    Toggle("Always show the page number", isOn: $stays)
                } header: { Text("Buttons") } footer: { Text("Without a bar, the buttons lie in glass over the page. Put each one where you want it, take away what you don't need, and add more, like zoom buttons or a bookmark.") }
                TabSettings()
                GlassSettings()
                PenSettings()
                HoldSettings()
                Section {
                    Toggle("Finger gestures", isOn: $gestures)
                } footer: { Text("Tap with two fingers to undo, with three to redo, and twice with one to fit the page to the screen. If you write with a Pencil, hold one finger on the page for colours, the eraser and Paste.") }
                Section {
                    Toggle("Palm rejection", isOn: $palm)
                } footer: { Text("Only the Pencil writes, and your hand can rest on the page. Without it, fingers write too, and two of them move the page.") }
                Section {
                    Toggle("Pull to add a page", isOn: $pulls)
                } footer: { Text("Pull past the first or the last page and let go.") }
                Section {
                    Toggle("Open what I import", isOn: $opening)
                } footer: { Text("A document, slides or a scan opens as soon as it is imported. Several at once stay closed.") }
            }
            .navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { First.shared.found(.customize) }
            .task { if CommandLine.arguments.contains("over") { try? await Task.sleep(for: .seconds(1.5)); arranging = true } }
            .fullScreenCover(isPresented: $arranging) { BarEditor() }
        }
    }
}

/// How much of the page shines through the bar.
private struct GlassSettings: View {
    @AppStorage(TopBar.glassKey) private var clear: Double?

    var body: some View {
        Section {
            VStack(spacing: 14) {
                ZStack(alignment: .top) {
                    Color.white
                    Squiggle().stroke(Color(Ink.color(Ink.all[0])), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).padding(.horizontal, 24).padding(.vertical, 12)
                    HStack(spacing: 0) { ForEach([BarItem.home, .pen, .marker, .eraser, .share]) { BarSign(item: $0, size: 1) } }
                        .frame(maxWidth: .infinity).frame(height: 50).barGround()
                }
                .frame(height: 100).clipShape(.rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.13), lineWidth: 0.5) }
                .accessibilityHidden(true)
                HStack(spacing: 14) {
                    Text("Solid")
                    Slider(value: Binding { clear ?? 0.3 } set: { clear = $0 < 0.02 ? 0 : $0 }, in: 0...1) { Text("Glass") }.accessibilityIdentifier("bar-glass")
                    Text("Clear, like glass")
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } header: { Text("Glass") } footer: { Text("How much of the page shines through the bar and the buttons over it.") }
    }
}

/// How wide the pen and the highlighter write, and how much the pen feels the hand.
private struct PenSettings: View {
    @AppStorage(Pen.key(.pen)) private var width = Pen.usual(.pen)
    @AppStorage("pen.feels") private var feels = Pen.feels
    @AppStorage("pen.touch") private var touch = Pen.touch
    @AppStorage(Pen.key(.marker)) private var marker = Pen.usual(.marker)

    var body: some View {
        Section {
            sample("Width", $width, Pen.widths(.pen), 0.4, .primary)
            Toggle("Pressure", isOn: $feels)
            if feels {
                LabeledContent("Sensitivity") { Slider(value: $touch, in: 0...1) { Text("Sensitivity") }.frame(maxWidth: 260).accessibilityIdentifier("pen-touch") }
            }
        } header: { Text("Pen") } footer: { Text("With pressure, the line gets wider the harder you press the Pencil. The line follows your hand while you write.") }
        Section("Highlighter") { sample("Width", $marker, Pen.widths(.marker), 1, Color(Ink.color(Ink.lights[0]))) }
    }

    private func sample(_ name: LocalizedStringKey, _ width: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double, _ color: Color) -> some View {
        let length = Measurement(value: width.wrappedValue / 4, unit: UnitLength.millimeters)
        return VStack(alignment: .leading, spacing: 10) {
            LabeledContent(name, value: length.formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1)))))
            Squiggle().stroke(color, style: StrokeStyle(lineWidth: width.wrappedValue, lineCap: .round, lineJoin: .round)).frame(height: 44).padding(.horizontal, 12)
            Slider(value: width, in: range, step: step) { Text(name) }
        }
    }
}

/// Whether what is held at its end becomes exact.
private struct HoldSettings: View {
    @AppStorage(Figure.key) private var exact = true

    var body: some View {
        Section {
            Toggle("Hold for exact shapes", isOn: $exact)
        } footer: { Text("Draw a line, a circle, a rectangle or a triangle with the pen or the highlighter and keep it still at the end. Then move it to change the size, and lift it.") }
    }
}

/// A line as a pen would try itself out.
struct Squiggle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            for step in 1...120 {
                let part = Double(step) / 120
                path.addLine(to: CGPoint(x: rect.minX + rect.width * part, y: rect.midY - sin(part * 5 * .pi) * rect.height * 0.32))
            }
        }
    }
}
