import SwiftUI

/// Everything that people set up for themselves, for all notebooks at once. It has its own place in the menu.
struct Customize: View {
    @Environment(\.dismiss) private var dismiss
    @State private var arranging = false
    @AppStorage("gestures") private var gestures = true
    @AppStorage("import.opens") private var opening = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { arranging = true } label: { LabeledContent("Arrange the buttons") { Image(systemName: "slider.horizontal.below.rectangle") } }.foregroundStyle(.primary)
                } header: { Text("Buttons") } footer: { Text("Choose whether there is a bar at the top, and where each button is. Make them larger or put them away.") }
                PenSettings()
                HoldSettings()
                Section {
                    Toggle("Finger gestures", isOn: $gestures)
                } footer: { Text("Tap with two fingers to undo and with three to redo. If you write with a Pencil, hold one finger on the page for colours, the eraser and Paste.") }
                Section {
                    Toggle("Open what I import", isOn: $opening)
                } footer: { Text("A document, slides or a scan opens as soon as it is imported. Several at once stay closed.") }
            }
            .navigationTitle("Customize").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .fullScreenCover(isPresented: $arranging) { BarEditor() }
        }
    }
}

/// How wide the pen and the highlighter write, and how much the pen feels the hand.
private struct PenSettings: View {
    @AppStorage("pen.width") private var width = Pen.usual
    @AppStorage("pen.feels") private var feels = Pen.feels
    @AppStorage("pen.touch") private var touch = Pen.touch
    @AppStorage("marker.width") private var marker = Pen.marker

    var body: some View {
        Section {
            sample("Width", $width, Pen.widths, 0.4, .primary)
            Toggle("Pressure", isOn: $feels)
            if feels {
                LabeledContent("Sensitivity") { Slider(value: $touch, in: 0...1) { Text("Sensitivity") }.frame(maxWidth: 260).accessibilityIdentifier("pen-touch") }
            }
        } header: { Text("Pen") } footer: { Text("With pressure, the line gets wider the harder you press the Pencil. The line follows your hand while you write.") }
        Section("Highlighter") { sample("Width", $marker, Pen.markers, 1, Color(Ink.color(Ink.lights[0]))) }
    }

    private func sample(_ name: String, _ width: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double, _ color: Color) -> some View {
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
        } footer: { Text("Draw a line, a circle, a rectangle or a triangle and keep the pen still at the end. Then move it to change the size, and lift it.") }
    }
}

/// A line as a pen would try itself out.
private struct Squiggle: Shape {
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
