import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @AppStorage("model") private var model = ""
    @AppStorage("gemini.model") private var gemini = ""
    @AppStorage("provider") private var provider = ""
    @AppStorage("reading") private var reads = true
    @AppStorage(Look.key) private var look = Look.device.rawValue
    @State private var key = ""
    @State private var saved = Provider.allCases.filter { Key.saved($0) != nil }
    @State private var checking = false
    @State private var trash = false
    @State private var everything = Everything()
    @State private var trouble: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Look", selection: $look) { ForEach(Look.allCases) { Text($0.name).tag($0.rawValue) } }.pickerStyle(.segmented)
                } header: { Text("Look") } footer: { Text("The pages stay white, so that your colours look the same everywhere.") }
                .onChange(of: look) { Look.use() }
                if !Cloud.reads {
                    Section {
                        NavigationLink { WritingSettings() } label: { Label("Writing", systemImage: "pencil.and.scribble") }
                    } footer: { Text("The pen, the highlighter and the bar above your pages.") }
                }
                drive
                keys
                if !saved.isEmpty { models }
                Section {
                    NavigationLink { LocalSettings() } label: { Label("AI on this device", systemImage: "cpu") }
                } footer: { Text("Download Qwen, a small AI that is free and works offline, and choose what it does.") }
                if !Cloud.reads { OrganizeSwitch() }
                if !Cloud.reads {
                    Section {
                        Toggle("Let the AI read my pages", isOn: $reads)
                        if reading.busy { LabeledContent("Reading your pages") { ProgressView() } }
                    } header: { Text("Finding") } footer: {
                        Text("After you close a notebook, the AI reads the pages that have changed, formulas and drawings too, so that you can find them in your own words. With Claude or Gemini that costs far less than a cent a page, with Qwen nothing.")
                    }
                    .onChange(of: reads) { if reads { Task { await reading.read() } } }
                    HandwritingSection()
                }
                if !Cloud.reads {
                    Section {
                        Button { trash = true } label: {
                            LabeledContent { Text("\(store.bin.count)") } label: { Label("Trash", systemImage: store.bin.isEmpty ? "trash" : "trash.fill") }
                        }
                        .foregroundStyle(.primary)
                    } footer: { Text("Deleted notebooks stay here for 30 days.") }
                }
                ExportSection(everything: everything)
                Section {
                    if !Cloud.reads { NavigationLink("What's new") { News() } }
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} } message: { Text(trouble ?? "") }
            .task { if let key = Key.saved(.gemini) { try? await Gemini.list(key) } }
            .onAppear(perform: refresh)
            .onChange(of: provider) { AppSign.follow() }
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

    private var keys: some View {
        Section {
            ForEach(Provider.allCases.filter(saved.contains)) { one in
                LabeledContent("\(one.name) API key") {
                    Button("Remove", role: .destructive) {
                        Key.save(nil, for: one)
                        refresh()
                    }
                }
            }
            SecureField(saved.isEmpty ? "Paste your key from Claude or Gemini" : "Paste another key", text: $key).accessibilityIdentifier("key")
            if !typed.isEmpty { Button("Save", action: save).disabled(checking) }
            if saved.isEmpty {
                Link("Get a key from Claude", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                Link("Get a key from Gemini", destination: URL(string: "https://aistudio.google.com/apikey")!)
            }
        } header: { Text("AI") } footer: {
            Text("A key stays in this device's Keychain and is sent only to its own company. Questions are paid from your account there.")
        }
    }

    private var models: some View {
        Section {
            if saved.count > 1 {
                Picker("From", selection: $provider) { ForEach(Provider.allCases) { Text($0.name).tag($0.rawValue) } }.pickerStyle(.segmented)
            }
            Picker("Model", selection: Binding { Model.chosen.id } set: { if Provider.current == .claude { model = $0 } else { gemini = $0 } }) {
                ForEach(Model.all(.current)) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline).labelsHidden()
            .id(provider + model + gemini)
        } header: { Text("Answers come from") }
    }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func refresh() {
        saved = Provider.allCases.filter { Key.saved($0) != nil }
        provider = Provider.current.rawValue
    }

    /// Google is asked for its models, which also shows whether the key works.
    private func save() {
        let new = typed, whose = Provider.of(new)
        checking = true
        Task {
            do {
                if whose == .gemini { try await Gemini.list(new) }
                guard Key.save(new, for: whose) else { throw Trouble(text: "The key wasn't saved. Try again.") }
                key = ""
                refresh()
                Task { await reading.read() }
            } catch { trouble = error.localizedDescription }
            checking = false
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
                Button { arranging = true } label: { LabeledContent("Top bar") { Image(systemName: "slider.horizontal.below.rectangle") } }.foregroundStyle(.primary)
            } footer: { Text("Move the buttons above your notebooks, make them larger or put them away.") }
        }
        .navigationTitle("Writing").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $arranging) { BarEditor() }
    }
}

/// How wide the pen and the highlighter write, and how much the pen feels the hand.
struct PenSettings: View {
    /// Beside the page only the tool in hand is set.
    var tool: Tool?
    @AppStorage("pen.width") private var width = Pen.usual
    @AppStorage("pen.feels") private var feels = Pen.feels
    @AppStorage("pen.touch") private var touch = Pen.touch
    @AppStorage("marker.width") private var marker = Pen.marker

    var body: some View {
        if tool != .marker {
            Section {
                sample("Width", $width, Pen.widths, 0.4, .primary)
                Toggle("Pressure", isOn: $feels)
                if feels {
                    LabeledContent("Sensitivity") { Slider(value: $touch, in: 0...1) { Text("Sensitivity") }.frame(maxWidth: 260).accessibilityIdentifier("pen-touch") }
                }
            } header: { Text("Pen") } footer: { Text("With pressure, the line gets wider the harder you press the Pencil. You see the full effect as soon as the pen rests.") }
        }
        if tool != .pen {
            Section("Highlighter") { sample("Width", $marker, Pen.markers, 1, Color(Ink.color(Ink.lights[0]))) }
        }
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
