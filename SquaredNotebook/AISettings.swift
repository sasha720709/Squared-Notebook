import SwiftUI

/// The way to everything about the AI, with the sign and the name of the one that answers.
struct AIRow: View {
    @Doer(.answers) private var doer

    var body: some View {
        LabeledContent { Text(doer.ready ? doer.name : "Not set up") } label: { Label { Text("AI") } icon: { Mark(.answers, size: 22) } }
    }
}

/// The page about the AI alone, opened from the answers.
struct AISheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { NavigationStack { AISettings().toolbar { Button("Done") { dismiss() } } } }
}

/// Everything about the AI, on a page of its own: the keys, who answers, the one on this device, and what it may do
/// by itself.
struct AISettings: View {
    @Environment(Reading.self) private var reading
    @Doer(.answers) private var doer
    @AppStorage("model") private var model = ""
    @AppStorage("gemini.model") private var gemini = ""
    @AppStorage("reading") private var reads = true
    @AppStorage(Desk.besideKey) private var beside = true
    @State private var local = LocalAI.shared
    @State private var key = ""
    @State private var saved = Provider.allCases.filter { Key.saved($0) != nil }
    @State private var checking = false
    @State private var trouble: String?

    var body: some View {
        Form {
            keys
            if doer.ready { answers }
            device
            if !Cloud.reads {
                Section {
                    Picker("In a notebook it opens", selection: $beside) {
                        Text("Beside the page").tag(true)
                        Text("Over the page").tag(false)
                    }
                    .pickerStyle(.segmented)
                } header: { Text("In a notebook it opens") } footer: {
                    Text(beside ? "It comes in from the right, and the page makes room for it." : "It is a window that you can move and resize. The page stays as it is.")
                }
                Section {
                    Toggle("Let the AI read my pages", isOn: $reads)
                    if reading.busy { LabeledContent("Reading your pages") { ProgressView() } }
                } footer: {
                    Text("After you close a notebook, \(Job.reading.ready ? Job.reading.name : "the AI") reads the pages that have changed, formulas and drawings too, so that you can find them in your own words. With Claude or Gemini that costs far less than a cent a page, with Qwen nothing.")
                }
                .onChange(of: reads) { if reads { Task { await reading.read() } } }
                OrganizeSwitch()
            }
        }
        .navigationTitle("AI").navigationBarTitleDisplayMode(.inline)
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} } message: { Text(trouble ?? "") }
        .task { if let key = Key.saved(.gemini) { try? await Gemini.list(key) } }
        .onAppear(perform: refresh)
    }

    // MARK: The keys

    private var keys: some View {
        Section {
            ForEach(Provider.allCases.filter(saved.contains)) { one in
                LabeledContent {
                    Button("Remove", role: .destructive) {
                        Key.save(nil, for: one)
                        refresh()
                    }
                } label: { Label { Text(one.name) } icon: { Image(one == .gemini ? "Gemini" : "Mark").resizable().scaledToFit().frame(width: 22, height: 22) } }
            }
            SecureField(saved.isEmpty ? "Paste your key from Claude or Gemini" : "Paste another key", text: $key).accessibilityIdentifier("key")
            if !typed.isEmpty { Button("Save", action: save).disabled(checking) }
            if saved.isEmpty {
                Link("Get a key from Claude", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                Link("Get a key from Gemini", destination: URL(string: "https://aistudio.google.com/apikey")!)
            }
        } header: { Text("API keys") } footer: {
            Text("A key stays in this device's Keychain and is sent only to its own company. Questions are paid from your account there.")
        }
    }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func refresh() {
        saved = Provider.allCases.filter { Key.saved($0) != nil }
        AppSign.follow()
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

    // MARK: Who answers

    private var answers: some View {
        let able = Helper.able, one = doer.helper
        return Section {
            if able.count > 1 {
                Picker("Answers come from", selection: Binding { one } set: { Helper.answers = $0 }) { ForEach(able) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
            }
            if one == .qwen { LabeledContent("Model", value: LocalAI.name) } else {
                Picker(able.count > 1 ? "Model" : one.name, selection: Binding { Model.chosen.id } set: { if Provider.current == .claude { model = $0 } else { gemini = $0 } }) {
                    ForEach(Model.all(.current)) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.navigationLink)
                .id(one.rawValue + model + gemini)
            }
        } header: { Text("Answers come from") }
    }

    private var device: some View {
        Section {
            NavigationLink { LocalSettings() } label: {
                LabeledContent { Text(state).monospacedDigit() } label: { Label { Text("AI on this \(LocalAI.device)") } icon: { Image("Qwen").resizable().scaledToFit().frame(width: 22, height: 22) } }
            }
        } footer: { Text("Qwen is a small AI that is free and works offline. Download it, and choose what it does and what the others do.") }
    }

    private var state: String {
        switch local.state {
        case .away: LocalAI.fits ? "Not downloaded" : "Doesn't fit"
        case .coming(let part): "\(Int(part * 100)) %"
        case .checking: "Checking"
        case .here: "Qwen"
        }
    }
}
