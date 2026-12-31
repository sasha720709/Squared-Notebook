import SwiftUI

/// On an iPhone, the way to everything about the AI, with the sign and the name of the one that answers.
struct AIRow: View {
    @Doer(.answers) private var doer

    var body: some View {
        LabeledContent { Text(doer.ready ? doer.name : String(localized: "Not set up")) } label: { Label { Text("Your AI") } icon: { Mark(.answers, size: 22).modifier(Hopping(clues: [.ai])) } }
    }
}

/// The page about the AI alone, opened from the answers.
struct AISheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { NavigationStack { AISettings().toolbar { Button("Done") { dismiss() } } } }
}

/// The AI inside a notebook: the keys, who answers, the one on this device, and what it may do
/// by itself.
struct AISettings: View {
    @Environment(Reading.self) private var reading
    @Doer(.answers) private var doer
    @AppStorage(Job.rest) private var rest = ""
    @AppStorage("reading") private var reads = true
    @AppStorage(Desk.besideKey) private var beside = true
    @State private var local = LocalAI.shared
    @State private var key = ""
    @State private var saved = Provider.allCases.filter { Key.kept($0) != nil }
    /// Whose key it is, where the key doesn't show it.
    @State private var from: Provider?
    @State private var checking = false
    /// The company about which the user is being asked.
    @State private var asking: Provider?
    @State private var trouble: String?

    var body: some View {
        Sheeted {
            keys
            if doer.ready { jobs }
            device
            if !Phone.here {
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
                    Text("After you close a notebook, \(Job.reading.ready ? Job.reading.name : String(localized: "the AI", comment: "In the middle of a sentence: After you close a notebook, the AI reads…")) reads the pages that have changed, formulas and drawings too, so that you can find them in your own words. With a small model such as Haiku that costs far less than a cent a page, with the one on this \(LocalAI.device) nothing.")
                }
                .onChange(of: reads) { if reads { Task { await reading.read() } } }
                OrganizeSwitch()
            }
        }
        .navigationTitle(Phone.here ? "Your AI" : "In your notebook").navigationBarTitleDisplayMode(.inline)
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} } message: { Text(trouble ?? "") }
        // Nothing goes to a company before the user has allowed it. Without a key nothing can.
        .alert("Send your notes to \(asking?.company ?? "")?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { one in
            Button(one.yes) { if !typed.isEmpty, whose == one { save(for: one) } else { permit(one) } }
            Button("Not now", role: .cancel) {}
        } message: { one in
            Text(one.terms)
        }
        .task { if let key = Key.saved(.gemini) { try? await Gemini.list(key) } }
        .onAppear(perform: refresh)
    }

    // MARK: The keys

    private var keys: some View {
        Section {
            ForEach(Provider.allCases.filter(saved.contains)) { one in
                LabeledContent {
                    if Key.allowed(one) != true { Button("Allow") { asking = one }.buttonStyle(.borderless) }
                    Button("Remove", role: .destructive) {
                        Key.save(nil, for: one)
                        Key.allow(one, nil)
                        refresh()
                    }
                    .buttonStyle(.borderless)
                } label: { Label { Text(one.name) } icon: { Image("Own").resizable().scaledToFit().frame(width: 22, height: 22) } }
            }
            SecureField(saved.isEmpty ? "Paste your key" : "Paste another key", text: $key).accessibilityIdentifier("key")
            if !typed.isEmpty {
                if Provider.of(typed) == nil {
                    Picker("This key is from", selection: $from) {
                        if from == nil { Text("Choose").tag(Provider?.none) }
                        ForEach(Provider.alike) { Text($0.name).tag(Provider?.some($0)) }
                    }
                }
                Button("Save") { asking = whose }.disabled(checking || whose == nil)
            }
            if saved.isEmpty {
                Link("Get a key from Claude", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                Link("Get a key from Gemini", destination: URL(string: "https://aistudio.google.com/apikey")!)
                Link("Get a key from DeepSeek", destination: URL(string: "https://platform.deepseek.com/api_keys")!)
                Link("Get a key from Kimi", destination: URL(string: "https://platform.kimi.ai/console/api-keys")!)
            }
        } header: { Text("API keys") } footer: {
            Text("A key stays in this device's Keychain and is sent only to its own company. Questions are paid from your account there.")
        }
    }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The company of what is typed.
    private var whose: Provider? { Provider.of(typed) ?? from }

    /// For a key that is here already.
    private func permit(_ one: Provider) {
        Key.allow(one, true)
        refresh()
        Task { await reading.read() }
    }

    private func refresh() {
        saved = Provider.allCases.filter { Key.kept($0) != nil }
        AppSign.follow()
    }

    /// Google is asked for its models, which also shows whether the key works. DeepSeek and Kimi are asked for that alone.
    private func save(for whose: Provider) {
        let new = typed
        checking = true
        Task {
            do {
                if whose == .gemini { try await Gemini.list(new) }
                if Provider.alike.contains(whose) { try await Claude.check(new, whose) }
                guard Key.save(new, for: whose) else { throw Trouble(text: "The key wasn't saved. Try again.") }
                Key.allow(whose, true)
                (key, from) = ("", nil)
                refresh()
                Task { await reading.read() }
            } catch { trouble = error.localizedDescription }
            checking = false
        }
    }

    // MARK: Who does what

    private var jobs: some View {
        Section {
            ModelPicker(title: String(localized: "Answering my questions"), shown: doer.model.short, usual: nil, choice: Binding { doer.model.id } set: { Helper.answer(with: $0) })
            ModelPicker(title: String(localized: "Everything else"), shown: Model.able.first { $0.id == rest }?.short ?? String(localized: "Automatic"), usual: String(localized: "Automatic"), choice: $rest)
            NavigationLink("Choose for each job") { JobSettings() }
        } header: { Text("Who does what") } footer: {
            Text("Automatic takes a cheap model for reading and finding, and a better one for organizing and typing.")
        }
    }

    private var device: some View {
        Section {
            NavigationLink { LocalSettings() } label: {
                LabeledContent { Text(state).monospacedDigit() } label: { Label { Text("AI on this \(LocalAI.device)") } icon: { Image("Own").resizable().scaledToFit().frame(width: 22, height: 22) } }
            }
        } footer: { Text("Small AIs such as Qwen and Gemma are free and work offline. Download one, and choose above what it does.") }
    }

    private var state: String {
        switch local.state {
        case .away: LocalAI.fits ? String(localized: "Not downloaded") : String(localized: "Doesn't fit")
        case .coming(let part): "\(Int(part * 100)) %"
        case .checking: String(localized: "Checking")
        case .here: local.using.name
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
            ForEach(able) { Text($0.here ? String(localized: "\($0.name), free on this \(LocalAI.device)") : $0.name).tag($0.id) }
        } label: { Text(title) } currentValueLabel: { Text(shown) }
        .pickerStyle(.menu)
    }
}

/// A model for each job on its own.
private struct JobSettings: View {
    var body: some View {
        Sheeted {
            Section { ForEach(Job.allCases.filter { $0 != .answers }) { JobRow($0) } } footer: {
                Text("A job without a choice of its own is done by the model for everything else.")
            }
        }
        .navigationTitle("Each job").navigationBarTitleDisplayMode(.inline)
    }
}

private struct JobRow: View {
    @Doer private var job: Job
    @AppStorage(Organizer.key) private var names = false
    @AppStorage("reading") private var reads = true

    init(_ job: Job) { _job = Doer(job) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ModelPicker(title: job.title, shown: job.model.short, usual: String(localized: "Like everything else"), choice: Binding { job.own ?? "" } set: { new in
                job.choose(new)
                // Whoever chooses who names quick notes wants them named.
                if job == .naming, !new.isEmpty { (names, reads) = (true, true) }
            })
            if job == .naming, !names { Text("Quick notes are not named right now. Turn on “Organize quick notes by itself” under “Your AI”.").font(.footnote).foregroundStyle(.red) }
            if job.local { Text(job.fit).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}
