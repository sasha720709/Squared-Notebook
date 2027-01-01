import SwiftUI

/// Everything about AI, behind one row of the settings: first what it is good for, then the two places where it can be
/// used. Each place has its page. On an iPhone nobody writes: there it is about the files, and Claude comes first.
struct YourAI: View {
    @Doer(.answers) private var doer

    var body: some View {
        Sheeted {
            Section {
                VStack(spacing: 8) {
                    if !Phone.here { Marked().padding(.bottom, 24) }
                    Text("More than another AI feature").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(Phone.here ? "Claude manages your notes and files on your phone. Or your own private AI." : "It searches, checks, organizes and answers. Feels like magic.").font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
            if Phone.here {
                claude
                own
            } else {
                own
                claude
            }
        }
        .listSectionSpacing(14)
        .navigationTitle("Your AI").navigationBarTitleDisplayMode(.inline)
        .onAppear { First.shared.found(.ai) }
    }

    private var own: some View {
        Section {
            NavigationLink { AISettings() } label: {
                Way(sign: Phone.here ? "iphone" : "pencil.line", name: Phone.here ? "In Open Write" : "In your notebook", text: doer.local ? "The private one on this \(LocalAI.device)" : "The one with your own API key", state: doer.ready ? doer.name : nil)
            }
            .accessibilityIdentifier("ai.notebook")
        }
    }

    @ViewBuilder private var claude: some View {
        if Remote.home != nil {
            Section {
                NavigationLink { RemoteSettings() } label: {
                    Way(sign: "text.bubble", name: "In your Claude app", text: "The one you use every day", state: Remote.shared.on && Remote.shared.linked ? String(localized: "Connected") : nil)
                }
                .accessibilityIdentifier("ai.app")
            } footer: { Text(Phone.here ? "Ask Claude to find, read or tidy up what is here." : "Write “check” in Claude, and it sees the page you have open here.") }
        }
    }
}

/// One of the places, with what one does there, and whether it is set up.
private struct Way: View {
    let sign: String
    let name: LocalizedStringKey
    let text: LocalizedStringKey
    let state: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: sign).font(.system(size: 20, weight: .medium)).foregroundStyle(Color.sign)
                .frame(width: 42, height: 42).background(.primary.opacity(0.06), in: .rect(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name).font(.headline)
                    Spacer(minLength: 8)
                    if let state { Text(state).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
                Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// A solution with a wrong sign in it, and what the AI says to it. The paper stays white at night too.
private struct Marked: View {
    var body: some View {
        let red = Color(uiColor: Remark.Kind.mistake.color)
        Image("Solved").resizable().aspectRatio(560 / 184, contentMode: .fit)
            .background(.white).clipShape(.rect(cornerRadius: 16))
            .overlay {
                GeometryReader { room in
                    Text("This is a minus.").font(.system(size: 14, weight: .semibold)).foregroundStyle(red).fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.white, in: .rect(cornerRadius: 11))
                        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(red.opacity(0.75), lineWidth: 1.3) }
                        // Right below the marked place in the picture.
                        .position(x: room.size.width * 0.66, y: room.size.height + 4)
                }
            }
            // A picture of mathematics has no other direction.
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: 460)
            .accessibilityHidden(true)
    }
}
