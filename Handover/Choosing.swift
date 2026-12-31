import SwiftUI

/// What is being chosen for the files that come in.
@MainActor @Observable
final class Choice {
    struct File: Identifiable, Hashable {
        let id: String
        var name: String
    }
    let rack: Rack
    var files: [File]
    var goal: Wish.Goal
    /// The folders whose own folders are shown.
    var unfolded: Set<UUID>

    init(_ rack: Rack, _ files: [File] = []) {
        let goal = rack.usual
        (self.rack, self.files, self.goal) = (rack, files, goal)
        // A few folders are simply all there. Of many, the way to the chosen one.
        if rack.folders.count <= 10 { unfolded = Set(rack.folders.map(\.id)) } else if case .folder(let id) = goal { unfolded = Set(rack.way(id).dropFirst()) } else { unfolded = [] }
    }

    /// Whether files get a name here. Pages that go into a notebook have none.
    var named: Bool { if case .book = goal { false } else { true } }

    func wish(_ file: File) -> Wish {
        let name = file.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return Wish(goal: goal, name: name.isEmpty ? nil : name)
    }

    /// Without a name only the AI can go on.
    var ready: Bool { !files.isEmpty && (goal == .ai || !named || files.allSatisfy { wish($0).name != nil }) }
}

/// The names of the files, and below them where they go: the AI decides, into the notebook that was opened last, or a
/// folder. The same in the share menu and in the app.
struct Choosing: View {
    @Bindable var choice: Choice
    /// How high the list may get. Without a limit it takes what there is.
    var most: Double?
    @State private var tall = 0.0
    @Environment(\.layoutDirection) private var way
    /// A name is not cut off by a tap on it.
    @FocusState private var typing: String?

    private struct Branch: Identifiable {
        let folder: Rack.Folder
        let depth: Int
        let holds: Bool
        var id: UUID { folder.id }
    }

    private var tree: [Branch] {
        var rows: [Branch] = []
        func add(_ parent: UUID?, _ depth: Int) {
            for folder in choice.rack.folders(in: parent) {
                let holds = choice.rack.folders.contains { $0.parent == folder.id }
                rows.append(Branch(folder: folder, depth: depth, holds: holds))
                if holds, choice.unfolded.contains(folder.id) { add(folder.id, depth + 1) }
            }
        }
        add(nil, 1)
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if choice.named { names.transition(.opacity) }
            ScrollView {
                goals.onGeometryChange(for: Double.self) { $0.size.height.rounded(.up) } action: { tall = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: most.map { min(max(tall, 48), $0) })
        }
        .animation(.snappy(duration: 0.25), value: choice.named)
    }

    @ViewBuilder private var names: some View {
        let fields = VStack(spacing: 8) { ForEach($choice.files) { field($0) } }
        // Several are a list of their own.
        if choice.files.count > 3 { ScrollView { fields }.frame(height: 156) } else { fields }
    }

    private func field(_ file: Binding<Choice.File>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.text").foregroundStyle(.secondary).accessibilityHidden(true)
            // Left empty, the AI thinks of a name.
            TextField(choice.goal == .ai ? "\(choice.rack.ai ?? "") thinks of a name" : "Name", text: file.name)
                .focused($typing, equals: file.id).submitLabel(.done).autocorrectionDisabled()
            if typing == file.id, !file.wrappedValue.name.isEmpty {
                Button("Clear the name", systemImage: "xmark.circle.fill") { file.wrappedValue.name = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 46)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let ai = choice.rack.ai { row(.ai, Text("Let \(ai) decide"), "wand.and.stars") }
            if let book = choice.rack.book { row(.book(book.id), Text("Add to “\(book.name)”"), "book.closed") }
            if choice.rack.ai != nil || choice.rack.book != nil { Divider().padding(.vertical, 6) }
            row(.folder(nil), Text("Main"), "house")
            ForEach(tree) { branch in
                row(.folder(branch.id), Text(verbatim: branch.folder.name), "folder", depth: branch.depth, folds: branch.holds ? branch.id : nil).transition(.opacity)
            }
        }
    }

    private func row(_ goal: Wish.Goal, _ name: Text, _ sign: String, depth: Int = 0, folds: UUID? = nil) -> some View {
        let on = choice.goal == goal
        return HStack(spacing: 0) {
            Button {
                typing = nil
                choice.goal = goal
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: sign).frame(width: 26).foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).accessibilityHidden(true)
                    name.lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint).accessibilityHidden(true) }
                }
                .padding(.leading, 10 + Double(max(min(depth, 6) - 1, 0)) * 22).padding(.trailing, folds == nil ? 14 : 4)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            if let folds {
                let out = choice.unfolded.contains(folds)
                Button(out ? "Hide what is in it" : "Show what is in it", systemImage: "chevron.forward") {
                    withAnimation(.snappy(duration: 0.25)) { if choice.unfolded.remove(folds) == nil { choice.unfolded.insert(folds) } }
                }
                .labelStyle(.iconOnly).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                .rotationEffect(.degrees(!out ? 0 : way == .rightToLeft ? -90 : 90)).frame(width: 44, height: 44).contentShape(Rectangle())
                .buttonStyle(.plain)
            }
        }
        .background(.tint.opacity(on ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
