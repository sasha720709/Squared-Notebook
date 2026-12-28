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
    @State private var copying = false

    /// On an iPhone the pages are only read.
    private var writes: Bool { !Cloud.reads }
    /// On a wide screen the answers float over the page; on a phone they come from below.
    private var wide: Bool { width != .compact }
    private var taken: UIEdgeInsets {
        let room = wide && desk.panel ? AskPanel.width + 24 : 0
        return UIEdgeInsets(top: 0, left: desk.panelLeft ? room : 0, bottom: 0, right: desk.panelLeft ? 0 : room)
    }

    var body: some View {
        ZStack {
            DeskCanvas(desk: desk).ignoresSafeArea()
            if writes {
                GeometryReader { proxy in
                    Palette(desk: desk, area: proxy.size, taken: (taken.left, taken.right))
                    SqueezeMenu(desk: desk, area: proxy.frame(in: .global))
                }
                .coordinateSpace(.named("desk"))
                .ignoresSafeArea(edges: .bottom)
            }
            if wide, desk.panel {
                GeometryReader { proxy in
                    AskPanel(id: id, desk: desk, chat: chat, room: proxy.size.height - 24)
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: desk.panelLeft ? .topLeading : .topTrailing)
                }
                .transition(.scale(scale: 0.6, anchor: desk.panelLeft ? .topLeading : .topTrailing).combined(with: .opacity))
            }
        }
        .background(Color.desk.ignoresSafeArea())
        .navigationTitle(store[id]?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Menu { others } label: {
                    HStack(spacing: 6) {
                        Text(store[id]?.name ?? "").font(.headline).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18).frame(height: 44)
                    .modifier(Glass(shape: Capsule()))
                }
                .buttonStyle(.plain)
            }
            if wide, writes {
                ToolbarItemGroup(placement: .topBarTrailing) { undoing }
                if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if writes {
                    Menu {
                        if !wide { undoing }
                        Button("Make a PDF…", systemImage: "doc.richtext") {
                            desk.flush()
                            copying = true
                        }
                        Button("Delete this page", systemImage: "trash", role: .destructive) { removing = true }
                    } label: { count }
                    Button("New page", systemImage: "doc.badge.plus") { desk.addPage() }
                } else {
                    count
                }
            }
            if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Claude", systemImage: "sparkles") { desk.togglePanel() }
            }
        }
        .sheet(isPresented: Binding(get: { !wide && desk.panel }, set: { desk.panel = $0 })) {
            AskPanel(id: id, desk: desk, chat: chat, room: nil).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $copying) { CopyView(id: id) }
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
        .task {
            // The page for the answers is ready before the first question.
            try? await Task.sleep(for: .seconds(1))
            chat.answers.show(chat.turns, busy: chat.busy)
        }
        .onChange(of: taken) { desk.strip.panel = taken }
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

    @ViewBuilder private var undoing: some View {
        Button("Undo", systemImage: "arrow.uturn.backward") { desk.undo() }.disabled(!desk.canUndo)
        Button("Redo", systemImage: "arrow.uturn.forward") { desk.redo() }.disabled(!desk.canRedo)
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
