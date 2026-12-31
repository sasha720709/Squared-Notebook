import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @AppStorage("handwriting") private var languages = ""
    @State private var trash = false
    @State private var everything = Everything()

    var body: some View {
        NavigationStack {
            Sheeted {
                // On an iPad this is under Appearance, in the menu.
                if Phone.here { ThemeSettings() }
                LanguageSection()
                Section {
                    // On an iPad the AI has a place of its own in the menu.
                    if Phone.here { NavigationLink { AISettings().onAppear { First.shared.found(.ai) } } label: { AIRow() } } else {
                        NavigationLink { Sheeted { HandwritingSection() }.navigationTitle("Handwriting").navigationBarTitleDisplayMode(.inline) } label: {
                            LabeledContent { Text(Handwriting.names(languages)).lineLimit(1) } label: { Label("Handwriting", systemImage: "text.magnifyingglass") }
                        }
                    }
                } footer: { if !Phone.here { Text("The languages you write in, so that your words are found. The AI, the colours, the pen and the buttons are in the menu, under “Your AI” and “Appearance”.") } }
                KeepingRow()
                Section {
                    Button { trash = true } label: {
                        LabeledContent { Text("\(store.bin.count)") } label: { Label("Trash", systemImage: store.bin.isEmpty ? "trash" : "trash.fill") }
                    }
                    .foregroundStyle(.primary)
                } footer: { Text("Deleted notebooks stay here for 30 days.") }
                if !Phone.here {
                    Section { NavigationLink { MovePage { dismiss() } } label: { Label("Move from GoodNotes or Notability", systemImage: "square.and.arrow.down") } }
                }
                ExportSection(everything: everything)
                ReportSection()
                TallySection()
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
                    Link("Support", destination: Self.support)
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

    static let support = URL(string: "https://sasha720709.github.io/open-write/")!
    static let privacy = URL(string: "https://sasha720709.github.io/open-write/privacy/")!
}
