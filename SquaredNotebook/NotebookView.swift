import SwiftUI

struct NotebookView: View {
    let id: UUID
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var width
    @State private var desk = Desk()
    @State private var chat = Chat()
    @State private var removing = false

    private var writes: Bool { !Cloud.reads }

    var body: some View {
        DeskCanvas(desk: desk)
            .overlay {
                if writes {
                    GeometryReader { Palette(desk: desk, area: $0.size) }
                        .coordinateSpace(.named("desk"))
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .background(Color.desk.ignoresSafeArea())
            .navigationTitle(store[id]?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarTitleMenu { others }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if writes, width != .compact {
                        Button("Undo", systemImage: "arrow.uturn.backward") { desk.undo() }.disabled(!desk.canUndo)
                        Button("Redo", systemImage: "arrow.uturn.forward") { desk.redo() }.disabled(!desk.canRedo)
                    }
                    if writes {
                        Menu {
                            if width == .compact {
                                Button("Undo", systemImage: "arrow.uturn.backward") { desk.undo() }.disabled(!desk.canUndo)
                                Button("Redo", systemImage: "arrow.uturn.forward") { desk.redo() }.disabled(!desk.canRedo)
                            }
                            Button("Delete this page", systemImage: "trash", role: .destructive) { removing = true }
                        } label: { count }
                        Button("New page", systemImage: "doc.badge.plus") { desk.addPage() }
                    } else {
                        count
                    }
                    Button("Claude", systemImage: "sparkles") { desk.panel.toggle() }
                }
            }
            .inspector(isPresented: $desk.panel) {
                AskPanel(id: id, desk: desk, chat: chat).inspectorColumnWidth(min: 320, ideal: 380, max: 520)
            }
            .alert("Delete this page?", isPresented: $removing) {
                Button("Delete", role: .destructive) { desk.removePage() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("This page wasn't saved", isPresented: Binding(get: { desk.trouble != nil }, set: { if !$0 { desk.trouble = nil } })) {
                Button("OK") {}
            } message: {
                Text(desk.trouble ?? "")
            }
            .onAppear {
                desk.open(id, in: store, reading: !writes)
                chat.open(id)
            }
            .onDisappear {
                desk.close()
                Task {
                    await reading.read(id)
                    cloud.sync()
                }
            }
            .onChange(of: phase) { if phase != .active { desk.flush() } }
    }

    private var count: some View {
        Text("\(desk.at + 1) / \(desk.count)").monospacedDigit().contentTransition(.numericText())
    }

    /// The other notebooks of this folder, one tap away behind the title.
    @ViewBuilder private var others: some View {
        let folder = store.parent(.notebook(id))
        ForEach(store.notebooks(in: folder).filter { $0.id != id }.prefix(12)) { other in
            Button(other.name, systemImage: "book.closed") { path = path.dropLast() + [.notebook(other.id)] }
        }
        if let folder {
            Button("Show “\(store.folder(folder)?.name ?? "")”", systemImage: "folder") { path = Route.to(folder, in: store) }
        }
    }
}
