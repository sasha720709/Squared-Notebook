import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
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
                LanguageSection()
                Section {
                    NavigationLink { AISettings().onAppear { First.shared.found(.ai) } } label: { AIRow() }
                    if !Phone.here {
                        NavigationLink { Form { HandwritingSection() }.navigationTitle("Handwriting").navigationBarTitleDisplayMode(.inline) } label: {
                            LabeledContent { Text(Handwriting.names(languages)).lineLimit(1) } label: { Label("Handwriting", systemImage: "text.magnifyingglass") }
                        }
                    }
                } footer: { if !Phone.here { Text("Who answers and what the AI may do, and the languages you write in, to find your words. The pen and the buttons are under Customize, in the menu.") } }
                ICloudSection()
                LeavingSection()
                Section {
                    Button { trash = true } label: {
                        LabeledContent { Text("\(store.bin.count)") } label: { Label("Trash", systemImage: store.bin.isEmpty ? "trash" : "trash.fill") }
                    }
                    .foregroundStyle(.primary)
                } footer: { Text("Deleted notebooks stay here for 30 days.") }
                if !Phone.here {
                    Section { NavigationLink { GoodNotesPage { dismiss() } } label: { Label("Move from GoodNotes", systemImage: "square.and.arrow.down") } }
                }
                ExportSection(everything: everything)
                ReportSection()
                Section {
                    if !Phone.here { NavigationLink("What's new") { News() } }
                    Button("Show the welcome again") {
                        dismiss()
                        // It would lie under this sheet.
                        Task {
                            try? await Task.sleep(for: .seconds(0.5))
                            First.shared.again()
                        }
                    }
                    .foregroundStyle(.primary)
                    Link("Privacy policy", destination: Self.privacy)
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { First.shared.found(.settings) }
            .fullScreenCover(isPresented: $trash) { TrashView() }
            .modifier(Exporting(everything: everything))
        }
    }

    static let privacy = URL(string: "https://sasha720709.github.io/open-write/privacy/")!
}
