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
    @State private var key = ""
    @State private var saved = Provider.allCases.filter { Key.saved($0) != nil }
    @State private var checking = false
    @State private var arranging = false
    @State private var trouble: String?

    var body: some View {
        NavigationStack {
            Form {
                if !Cloud.reads {
                    PenSettings()
                    Section {
                        Button { arranging = true } label: { LabeledContent("Top bar") { Image(systemName: "slider.horizontal.below.rectangle") } }.foregroundStyle(.primary)
                    } footer: { Text("Move the buttons above your notebooks, make them larger or put them away.") }
                }
                drive
                keys
                if !saved.isEmpty { models }
                if !Cloud.reads {
                    Section {
                        Toggle("Read my pages", isOn: $reads)
                        if reading.busy { LabeledContent("Reading your pages") { ProgressView() } }
                    } header: { Text("Finding") } footer: {
                        Text("After you close a notebook, the cheapest model reads the pages that have changed, so that you can find them in your own words. That costs far less than a cent a page.")
                    }
                    .onChange(of: reads) { if reads { Task { await reading.read() } } }
                }
                if !store.bin.isEmpty {
                    Section("Recently deleted") {
                        ForEach(store.bin) { thrown in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(thrown.notebook.name)
                                    Text((thrown.from.isEmpty ? "" : thrown.from + ", ") + thrown.date.formatted(.dateTime.day().month())).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Put back") { store.putBack(thrown.id) }.buttonStyle(.bordered)
                            }
                        }
                    }
                }
                Section {
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} } message: { Text(trouble ?? "") }
            .task { if let key = Key.saved(.gemini) { try? await Gemini.list(key) } }
            .onAppear(perform: look)
            .fullScreenCover(isPresented: $arranging) { BarEditor() }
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
                        look()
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

    private func look() {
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
                look()
                Task { await reading.read() }
            } catch { trouble = error.localizedDescription }
            checking = false
        }
    }
}

/// How wide the pen writes and whether it feels the hand.
struct PenSettings: View {
    @AppStorage("pen.width") private var width = Pen.usual
    @AppStorage("pen.pressure") private var pressure = Pen.Pressure.some

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Width", value: Measurement(value: width / 4, unit: UnitLength.millimeters).formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1)))))
                Squiggle().stroke(.primary, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)).frame(height: 34).padding(.horizontal, 8)
                Slider(value: $width, in: Pen.widths, step: 0.4) { Text("Width") }.accessibilityIdentifier("pen-width")
            }
            Picker("Pressure", selection: $pressure) { ForEach(Pen.Pressure.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
        } header: { Text("Pen") } footer: { Text("With pressure, the line gets wider the harder you press the Pencil.") }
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
