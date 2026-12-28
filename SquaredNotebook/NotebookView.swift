import SwiftUI

struct NotebookView: View {
    let id: UUID
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var width
    @State private var desk = Desk()
    @State private var chat = Chat()
    @State private var removing = false

    var body: some View {
        DeskCanvas(desk: desk)
            .overlay {
                GeometryReader { Palette(desk: desk, area: $0.size) }
                    .coordinateSpace(.named("desk"))
            }
            .ignoresSafeArea(edges: .bottom)
            .background(Color.desk.ignoresSafeArea())
            .navigationTitle(store[id]?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if width != .compact {
                        Button("Undo", systemImage: "arrow.uturn.backward") { desk.undo() }.disabled(!desk.canUndo)
                        Button("Redo", systemImage: "arrow.uturn.forward") { desk.redo() }.disabled(!desk.canRedo)
                    }
                    Menu {
                        if width == .compact {
                            Button("Undo", systemImage: "arrow.uturn.backward") { desk.undo() }.disabled(!desk.canUndo)
                            Button("Redo", systemImage: "arrow.uturn.forward") { desk.redo() }.disabled(!desk.canRedo)
                        }
                        Button("Delete this page", systemImage: "trash", role: .destructive) { removing = true }
                    } label: {
                        Text("\(desk.at + 1) / \(desk.count)").monospacedDigit().contentTransition(.numericText())
                    }
                    Button("New page", systemImage: "doc.badge.plus") { desk.addPage() }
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
                if let notebook = store[id] { desk.open(notebook, in: store) }
                chat.open(id)
            }
            .onDisappear { desk.flush() }
            .onChange(of: phase) { if phase != .active { desk.flush() } }
    }
}
