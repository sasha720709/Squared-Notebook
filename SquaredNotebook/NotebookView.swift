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
    @State private var importing = false
    /// Where the button for sharing is.
    @State private var corner = CGRect.zero
    /// “2 of 7” is there for a moment when the page changes.
    @State private var counting = false

    /// On an iPhone the pages are only read.
    private var writes: Bool { !Cloud.reads }
    /// On a wide screen the answers float over the page; on a phone they come from below.
    private var wide: Bool { width != .compact }
    private var taken: UIEdgeInsets {
        let room = wide && desk.panel ? desk.panelSize.width + 24 : 0
        return UIEdgeInsets(top: 0, left: wide && desk.overview ? Overview.width + 24 : desk.panelLeft ? room : 0, bottom: 0, right: desk.panelLeft ? 0 : room)
    }

    var body: some View {
        ZStack {
            DeskCanvas(desk: desk).ignoresSafeArea()
            if writes {
                GeometryReader { SqueezeMenu(desk: desk, area: $0.frame(in: .global)) }.ignoresSafeArea(edges: .bottom)
            }
            if counting {
                Text("\(desk.at + 1) of \(desk.count)").font(.footnote.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                    .padding(.horizontal, 13).frame(height: 32)
                    .modifier(Glass(shape: Capsule()))
                    .padding(16).padding(.leading, wide && desk.overview ? Overview.width + 12 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .accessibilityIdentifier("count")
            }
            if wide, desk.overview {
                let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
                Overview(id: id, desk: desk)
                    .frame(width: Overview.width)
                    .clipShape(shape)
                    .modifier(Glass(shape: shape))
                    .shadow(color: .black.opacity(0.13), radius: 22, y: 8)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            if wide, desk.panel {
                GeometryReader { proxy in
                    AskPanel(id: id, desk: desk, chat: chat, room: CGSize(width: proxy.size.width - 24, height: proxy.size.height - 24))
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: desk.panelLeft ? .topLeading : .topTrailing)
                }
                .transition(.scale(scale: 0.6, anchor: desk.panelLeft ? .topLeading : .topTrailing).combined(with: .opacity))
            }
            if writes {
                GeometryReader { Hanging(desk: desk, area: $0.frame(in: .global)) }.ignoresSafeArea(edges: .bottom)
            }
        }
        .background(Color.desk.ignoresSafeArea())
        .navigationTitle(store[id]?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if writes {
                    Tools(desk: desk)
                } else {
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
            }
            ToolbarItem(placement: wide ? .topBarLeading : .topBarTrailing) {
                Button("Pages", systemImage: "sidebar.left") { desk.toggleOverview() }
            }
            if wide, writes {
                ToolbarItemGroup(placement: .topBarTrailing) { undoing }
                if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if writes {
                    Menu {
                        if !wide { undoing }
                        Section {
                            Button("Add before", systemImage: "arrow.left") { desk.addPage(.before) }
                            Button("Add after", systemImage: "arrow.right") { desk.addPage(.after) }
                            Button("Add a PDF", systemImage: "doc.richtext") { importing = true }
                        }
                        Section {
                            Button("Clear", systemImage: "eraser.line.dashed") { desk.clearPage() }
                            Button("Delete", systemImage: "trash", role: .destructive) { if desk.blank { desk.removePage() } else { removing = true } }
                        }
                    } label: { Label("Page", systemImage: "doc.badge.plus") }
                }
                Menu {
                    Button("This page", systemImage: "doc") { share(false) }
                    Button("Whole notebook", systemImage: "book.closed") { share(true) }
                    if writes {
                        Button("Typed, in LaTeX", systemImage: "function") {
                            desk.flush()
                            copying = true
                        }
                    }
                } label: { Label("Share", systemImage: "square.and.arrow.up") }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { corner = $0 }
            }
            if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Claude", systemImage: "sparkles") { desk.togglePanel() }
            }
        }
        .sheet(isPresented: Binding(get: { !wide && desk.panel }, set: { desk.panel = $0 })) {
            AskPanel(id: id, desk: desk, chat: chat, room: nil).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: Binding(get: { !wide && desk.overview }, set: { if !$0, desk.overview { desk.toggleOverview() } })) {
            Overview(id: id, desk: desk).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $copying) { CopyView(id: id) }
        .alert("Delete this page?", isPresented: $removing) {
            Button("Delete", role: .destructive) { desk.removePage() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("That didn't work", isPresented: Binding(get: { desk.trouble != nil }, set: { if !$0 { desk.trouble = nil } })) {
            Button("OK") {}
        } message: {
            Text(desk.trouble ?? "")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { picked in
            do { try desk.addPDF(picked.get()) } catch { desk.trouble = error.localizedDescription }
        }
        .task(id: [desk.at, desk.count]) {
            // Not when the notebook is opened.
            guard desk.turns else { return }
            withAnimation(.easeOut(duration: 0.15)) { counting = true }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.4)) { counting = false } }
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
        .onChange(of: taken) { if !desk.sizing { desk.strip.panel = taken } }
        .onChange(of: desk.sizing) { if !desk.sizing { desk.strip.panel = taken } }
        .onDisappear {
            desk.close()
            Task {
                await reading.read(id)
                cloud.sync()
            }
        }
        .onChange(of: phase) { if phase != .active { desk.flush() } }
    }

    /// Hands out a PDF of this page, or of all.
    private func share(_ all: Bool) {
        desk.flush()
        guard var book = store[id] else { return }
        let name = all ? book.name : "\(book.name), page \(desk.at + 1)"
        if !all { book.pages = [book.pages[desk.at]] }
        Task { [book] in
            do { try await Share.pages(book, named: name, from: corner) } catch { desk.trouble = error.localizedDescription }
        }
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
