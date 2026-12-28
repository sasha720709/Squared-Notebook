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
            .ignoresSafeArea(edges: .bottom)
            .background(Color.desk.ignoresSafeArea())
            .overlay(alignment: .top) {
                if desk.asking {
                    HStack(spacing: 14) {
                        Text("Circle what you're asking about, or tap for the whole page")
                        Button("Cancel") { desk.ask(false) }.bold()
                    }
                    .font(.callout)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(.regularMaterial, in: Capsule())
                    .padding(12)
                }
            }
            .navigationTitle(store[id]?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if width != .compact {
                        Button("Previous page", systemImage: "chevron.up") { desk.previous() }.disabled(desk.at == 0)
                    }
                    Menu {
                        if width == .compact {
                            // The palette of an iPhone has no undo.
                            Button("Undo", systemImage: "arrow.uturn.backward") { desk.view.canvas.undoManager?.undo() }
                            Button("Redo", systemImage: "arrow.uturn.forward") { desk.view.canvas.undoManager?.redo() }
                        }
                        Button("New page after this one", systemImage: "plus") { desk.insert() }
                        Button("Delete this page", systemImage: "trash", role: .destructive) { removing = true }
                    } label: {
                        Text("\(desk.at + 1) / \(desk.count)").monospacedDigit()
                    }
                    Button("Next page", systemImage: desk.at == desk.count - 1 ? "plus" : "chevron.down") { desk.next() }
                    Button("Answers", systemImage: "sidebar.trailing") { desk.panel.toggle() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { desk.ask(!desk.asking) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                            Text("Ask")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("ask")
                }
            }
            .inspector(isPresented: $desk.panel) {
                AskPanel(desk: desk, chat: chat).inspectorColumnWidth(min: 320, ideal: 380, max: 520)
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
            .onChange(of: desk.panel) { if !desk.panel { desk.view.canvas.becomeFirstResponder() } }
            .onChange(of: phase) { if phase != .active { desk.flush() } }
    }
}
