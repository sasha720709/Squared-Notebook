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
                    NavigationLink { YourAI() } label: { AIRow() }
                    if !Phone.here {
                        NavigationLink { Sheeted {
                            HandwritingSection()
                            OwnHandRow()
                        }.navigationTitle("Handwriting").navigationBarTitleDisplayMode(.inline) } label: {
                            LabeledContent { Text(Handwriting.names(languages)).lineLimit(1) } label: { Label("Handwriting", systemImage: "text.magnifyingglass") }
                        }
                    }
                }
                KeepingRow()
                if !Phone.here, Moodle.offered { MoodleRow() }
                Section {
                    Button { trash = true } label: {
                        let count = store.bin.count + store.thrownFiles.count
                        LabeledContent { Text("\(count)") } label: { Label("Trash", systemImage: count == 0 ? "trash" : "trash.fill") }
                    }
                    .foregroundStyle(.primary)
                } footer: { Text("What you delete stays here for 30 days.") }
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
                BumpRow()
                Trying()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { First.shared.found(.settings) }
            .fullScreenCover(isPresented: $trash) { TrashView().environment(store) }
            .modifier(Exporting(everything: everything))
        }
    }

    static let support = URL(string: "https://sasha720709.github.io/open-write/")!
    static let privacy = URL(string: "https://sasha720709.github.io/open-write/privacy/")!
}
