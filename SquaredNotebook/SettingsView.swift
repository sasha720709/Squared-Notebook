import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @AppStorage(Look.key) private var look = Look.device.rawValue
    @AppStorage("handwriting") private var languages = ""
    @State private var trash = false
    @State private var everything = Everything()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Look", selection: $look) { ForEach(Look.allCases) { Text($0.name).tag($0.rawValue) } }.pickerStyle(.segmented)
                } header: { Text("Look") } footer: { Text("The pages stay white, so that your colours look the same everywhere.") }
                .onChange(of: look) { Look.use() }
                Section {
                    if !Cloud.reads { NavigationLink { WritingSettings() } label: { Label("Writing", systemImage: "pencil.and.scribble") } }
                    NavigationLink { AISettings() } label: { AIRow() }
                    if !Cloud.reads {
                        NavigationLink { Form { HandwritingSection() }.navigationTitle("Handwriting").navigationBarTitleDisplayMode(.inline) } label: {
                            LabeledContent { Text(Handwriting.names(languages)).lineLimit(1) } label: { Label("Handwriting", systemImage: "text.magnifyingglass") }
                        }
                    }
                } footer: { if !Cloud.reads { Text("The pen and the buttons, who answers and what the AI may do, and the languages you write in, to find your words.") } }
                drive
                if !Cloud.reads {
                    Section {
                        Button { trash = true } label: {
                            LabeledContent { Text("\(store.bin.count)") } label: { Label("Trash", systemImage: store.bin.isEmpty ? "trash" : "trash.fill") }
                        }
                        .foregroundStyle(.primary)
                    } footer: { Text("Deleted notebooks stay here for 30 days.") }
                }
                ExportSection(everything: everything)
                ReportSection()
                Section {
                    if !Cloud.reads { NavigationLink("What's new") { News() } }
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .fullScreenCover(isPresented: $trash) { TrashView() }
            .modifier(Exporting(everything: everything))
        }
    }

    @ViewBuilder private var drive: some View {
        Section {
            if !Google.ready {
                Text("This build doesn't have your Google client ID yet.").foregroundStyle(.secondary)
            } else if cloud.signedIn {
                LabeledContent("Google Drive") {
                    if cloud.busy { ProgressView() } else if let last = cloud.last { Text(last, format: .relative(presentation: .named)) }
                }
                if let trouble = cloud.trouble { Text(trouble).foregroundStyle(.red) }
                Button("Sync now") { cloud.sync() }.disabled(cloud.busy)
                Button("Sign out of Google", role: .destructive) { cloud.signOut() }
            } else {
                GoogleButton()
                if let trouble = cloud.trouble { Text(trouble).foregroundStyle(.red) }
            }
        } header: { Text("Google Drive") } footer: {
            Text(Cloud.reads
                ? "Your notebooks and documents come from the folder “Squared” on your Drive."
                : "Your folders, notebooks and documents are kept in the folder “Squared” on your Drive. The app looks at nothing else there.")
        }
    }
}

/// Everything about writing, on a page of its own.
private struct WritingSettings: View {
    @State private var arranging = false
    @AppStorage("gestures") private var gestures = true

    var body: some View {
        Form {
            PenSettings()
            Section {
                Toggle("Finger gestures", isOn: $gestures)
            } footer: { Text("Tap with two fingers to undo and with three to redo. If you write with a Pencil, hold one finger on the page for colours, the eraser and Paste.") }
            Section {
                Button { arranging = true } label: { LabeledContent("Buttons") { Image(systemName: "slider.horizontal.below.rectangle") } }.foregroundStyle(.primary)
            } footer: { Text("Choose whether there is a bar at the top, and where each button is: in it, or below it, like undo and redo. Make them larger or put them away.") }
        }
        .navigationTitle("Writing").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $arranging) { BarEditor() }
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
        } header: { Text("Pen") } footer: { Text("With pressure, the line gets wider the harder you press the Pencil. You see the full effect as soon as the pen rests.") }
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

struct GoogleButton: View {
    @Environment(Cloud.self) private var cloud
    @Environment(\.webAuthenticationSession) private var web
    @State private var busy = false
    @State private var trouble: String?

    var body: some View {
        Button("Sign in to Google Drive") {
            busy = true
            Task {
                do {
                    let start = Google.start()
                    let back = try await web.authenticate(using: start.url, callbackURLScheme: Google.scheme, preferredBrowserSession: .shared)
                    try await Google.shared.finish(back, start)
                    cloud.signedInNow()
                } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                } catch {
                    trouble = error.localizedDescription
                }
                busy = false
            }
        }
        .disabled(busy)
        .alert("You aren't signed in", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
    }
}
