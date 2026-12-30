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
                LanguageSection()
                Section {
                    NavigationLink { AISettings() } label: { AIRow() }
                    if !Cloud.reads {
                        NavigationLink { Form { HandwritingSection() }.navigationTitle("Handwriting").navigationBarTitleDisplayMode(.inline) } label: {
                            LabeledContent { Text(Handwriting.names(languages)).lineLimit(1) } label: { Label("Handwriting", systemImage: "text.magnifyingglass") }
                        }
                    }
                } footer: { if !Cloud.reads { Text("Who answers and what the AI may do, and the languages you write in, to find your words. The pen and the buttons are under Customize, in the menu.") } }
                if ICloud.possible { ICloudSection() }
                if Google.ready { drive }
                if !Cloud.reads {
                    Section {
                        Button { trash = true } label: {
                            LabeledContent { Text("\(store.bin.count)") } label: { Label("Trash", systemImage: store.bin.isEmpty ? "trash" : "trash.fill") }
                        }
                        .foregroundStyle(.primary)
                    } footer: { Text("Deleted notebooks stay here for 30 days.") }
                }
                if !Cloud.reads {
                    Section { NavigationLink { GoodNotesPage { dismiss() } } label: { Label("Move from GoodNotes", systemImage: "square.and.arrow.down") } }
                }
                ExportSection(everything: everything)
                ReportSection()
                Section {
                    if !Cloud.reads { NavigationLink("What's new") { News() } }
                    Link("Privacy policy", destination: Self.privacy)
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

    static let privacy = URL(string: "https://sasha720709.github.io/open-write/privacy/")!

    @ViewBuilder private var drive: some View {
        Section {
            if cloud.signedIn {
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
