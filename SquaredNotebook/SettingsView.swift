import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("model") private var model = Model.opus.rawValue
    @State private var key = ""
    @State private var saved = Key.saved != nil
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if saved {
                        LabeledContent("Claude API key", value: "Saved")
                        Button("Remove the key", role: .destructive) {
                            Key.save(nil)
                            saved = false
                        }
                    } else {
                        SecureField("Paste your key (sk-ant-…)", text: $key).accessibilityIdentifier("key")
                        Button("Save") {
                            saved = Key.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
                            failed = !saved
                            key = ""
                        }
                        .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Link("Get a key at platform.claude.com", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                    }
                } footer: {
                    Text("It stays in this device's Keychain and is sent only to Claude. Questions are paid from your API credit.")
                }
                Section("Model") {
                    Picker("Model", selection: $model) {
                        ForEach(Model.allCases) { Text($0.name).tag($0.rawValue) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section {
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .alert("The key wasn't saved. Try again.", isPresented: $failed) { Button("OK") {} }
        }
    }
}
