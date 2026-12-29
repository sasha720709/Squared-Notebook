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
    @AppStorage(Job.rest) private var rest = ""
    @AppStorage("reading") private var reads = true
    @AppStorage(Desk.besideKey) private var beside = true
    @State private var local = LocalAI.shared
    @State private var key = ""
    @State private var saved = Provider.allCases.filter { Key.saved($0) != nil }
    @State private var checking = false
    @State private var asking = false
    @State private var trouble: String?

    var body: some View {
        Form {
            keys
            if doer.ready { jobs }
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
                    Text("After you close a notebook, \(Job.reading.ready ? Job.reading.name : "the AI") reads the pages that have changed, formulas and drawings too, so that you can find them in your own words. With a small model such as Haiku that costs far less than a cent a page, with Qwen nothing.")
                }
                .onChange(of: reads) { if reads { Task { await reading.read() } } }
                OrganizeSwitch()
            }
        }
        .navigationTitle("AI").navigationBarTitleDisplayMode(.inline)
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} } message: { Text(trouble ?? "") }
        // Nothing goes to a company before the user has allowed it. Without a key nothing can.
        .alert("Send your notes to \(company)?", isPresented: $asking) {
            Button("Allow", action: save)
            Button("Not now", role: .cancel) {}
        } message: {
            Text("To answer you and to do its other jobs, \(Provider.of(typed).name) gets your questions, pictures and text of your pages and documents, and the names of your notebooks and folders. While “Let the AI read my pages” is on, changed pages go there by themselves. They go straight to \(company). To end this, remove the key.")
        }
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
            if !typed.isEmpty { Button("Save") { asking = true }.disabled(checking) }
            if saved.isEmpty {
                Link("Get a key from Claude", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                Link("Get a key from Gemini", destination: URL(string: "https://aistudio.google.com/apikey")!)
            }
        } header: { Text("API keys") } footer: {
            Text("A key stays in this device's Keychain and is sent only to its own company. Questions are paid from your account there.")
        }
    }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var company: String { Provider.of(typed) == .claude ? "Anthropic" : "Google" }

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

    // MARK: Who does what

    private var jobs: some View {
        Section {
            ModelPicker(title: "Answering my questions", shown: doer.model.short, usual: nil, choice: Binding { doer.model.id } set: { Helper.answer(with: $0) })
            ModelPicker(title: "Everything else", shown: Model.able.first { $0.id == rest }?.short ?? "Automatic", usual: "Automatic", choice: $rest)
            NavigationLink("Choose for each job") { JobSettings() }
        } header: { Text("Who does what") } footer: {
            Text("Automatic takes a cheap model for reading and finding, and a better one for organizing and typing.")
        }
    }

    private var device: some View {
        Section {
            NavigationLink { LocalSettings() } label: {
                LabeledContent { Text(state).monospacedDigit() } label: { Label { Text("AI on this \(LocalAI.device)") } icon: { Image("Qwen").resizable().scaledToFit().frame(width: 22, height: 22) } }
            }
        } footer: { Text("Qwen is a small AI that is free and works offline. Download it, and choose above what it does.") }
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

/// One of the models of all that can work, in a menu.
private struct ModelPicker: View {
    let title: String
    /// What stands in the row.
    let shown: String
    /// What it is called to choose none.
    let usual: String?
    @Binding var choice: String

    var body: some View {
        let able = Model.able
        Picker(selection: Binding { usual == nil || able.contains { $0.id == choice } ? choice : "" } set: { choice = $0 }) {
            if let usual { Text(usual).tag("") }
            ForEach(able) { Text($0 == .qwen ? "Qwen, free on this \(LocalAI.device)" : $0.name).tag($0.id) }
        } label: { Text(title) } currentValueLabel: { Text(shown) }
        .pickerStyle(.menu)
    }
}

/// A model for each job on its own.
private struct JobSettings: View {
    var body: some View {
        Form {
            Section { ForEach(Job.allCases.filter { $0 != .answers }) { JobRow($0) } } footer: {
                Text("A job without a choice of its own is done by the model for everything else.")
            }
        }
        .navigationTitle("Each job").navigationBarTitleDisplayMode(.inline)
    }
}

private struct JobRow: View {
    @Doer private var job: Job

    init(_ job: Job) { _job = Doer(job) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ModelPicker(title: job.title, shown: job.model.short, usual: "Like everything else", choice: Binding { job.own ?? "" } set: { job.choose($0) })
            if job.local { Text(job.fit).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}
