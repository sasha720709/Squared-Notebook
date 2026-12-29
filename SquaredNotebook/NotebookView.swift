import SwiftUI

struct NotebookView: View {
    let id: UUID
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var width
    @AppStorage("pen.width") private var penWidth = Pen.usual
    @AppStorage("pen.pressure") private var pressure = ""
    @State private var desk = Desk()
    @State private var chat = Chat()
    @State private var removing = false
    @State private var copying = false
    @State private var importing = false
    /// “2 of 7” is there for a moment when the page changes.
    @State private var counting = false

    /// On an iPhone the pages are only read.
    private var writes: Bool { !Cloud.reads }
    /// On a wide screen the answers float over the page; on a phone they come from below.
    private var wide: Bool { width != .compact }

    var body: some View {
        ZStack {
            DeskCanvas(desk: desk).ignoresSafeArea()
            if !desk.still {
                Bar()
                floating
            }
        }
        .background((desk.still ? Color.white : .desk).ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(writes)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarVisibility(desk.still ? .hidden : .visible, for: .navigationBar)
        .statusBarHidden(desk.still)
        .persistentSystemOverlays(desk.still ? .hidden : .automatic)
        .toolbar { header }
        .sheet(isPresented: Binding(get: { !wide && desk.overview }, set: { if !$0, desk.overview { desk.toggleOverview() } })) {
            Overview(id: id, desk: desk).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $desk.tuning) { Form { PenSettings() }.presentationDetents([.height(330)]).presentationDragIndicator(.visible) }
        .onChange(of: [penWidth.description, pressure]) { desk.strip.useTool() }
        .sheet(isPresented: $copying) { CopyView(id: id).presentationSizing(.page) }
        .alert("Delete this page?", isPresented: $removing) {
            Button("Delete", role: .destructive) { desk.removePage() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("That didn't work", isPresented: Binding(get: { desk.trouble != nil }, set: { if !$0 { desk.trouble = nil } })) {
            Button("OK") {}
        } message: {
            Text(desk.trouble ?? "")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: Papers.types) { picked in
            Task { do { try await desk.addPages(picked.get()) } catch { desk.trouble = error.localizedDescription } }
        }
        .overlay { if desk.preparing { Preparing() } }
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
            guard !Task.isCancelled else { return }
            chat.answers.show(chat.turns, busy: chat.busy)
            chat.answers.warm()
        }
        .onDisappear {
            desk.close()
            chat.answers.web.removeFromSuperview()
            Task {
                await reading.read(id)
                cloud.sync()
            }
        }
        .onChange(of: phase) { if phase != .active { desk.flush() } }
    }

    // MARK: Over the page

    @ViewBuilder private var floating: some View {
        if writes {
            GeometryReader { SqueezeMenu(desk: desk, area: $0.frame(in: .global)) }.ignoresSafeArea(edges: .bottom)
        }
        corner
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
        if desk.panel {
            GeometryReader { proxy in
                AskPanel(id: id, desk: desk, chat: chat, area: proxy.size, low: !wide, typing: proxy.safeAreaInsets.bottom > 120)
            }
            .transition(wide ? .opacity.combined(with: .scale(scale: 0.95)) : .move(edge: .bottom).combined(with: .opacity))
        }
        if writes {
            GeometryReader { Hanging(desk: desk, area: $0.frame(in: .global)) }.ignoresSafeArea(edges: .bottom)
        }
    }

    /// Down on the left: the way out, which makes room for the pen, and for a moment the number of the page.
    private var corner: some View {
        HStack(spacing: 10) {
            if writes, !desk.writing {
                Menu {
                    Section {
                        ForEach(store.recent.filter { $0.id != id }.prefix(5)) { other in
                            Button { go(Route.to(other.folder, in: store) + [.notebook(other.id)]) } label: {
                                Text(other.name)
                                if let folder = store.folder(other.folder) { Text(folder.name) }
                            }
                        }
                    }
                    if let folder = store.folder(store[id]?.folder) {
                        Button(folder.name, systemImage: "folder") { go(Route.to(folder.id, in: store)) }
                    }
                    Button("Home", systemImage: "house") { go([]) }
                } label: {
                    Image(systemName: "house").font(.system(size: 20, weight: .medium)).foregroundStyle(.primary)
                        .frame(width: 54, height: 54)
                        .contentShape(Circle())
                        .modifier(Glass(shape: Circle()))
                }
                .menuOrder(.fixed)
                .buttonStyle(.plain)
                .accessibilityLabel("Home and last notebooks")
                .accessibilityIdentifier("home")
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            if counting {
                Text("\(desk.at + 1) of \(desk.count)").font(.footnote.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                    .padding(.horizontal, 13).frame(height: 32)
                    .modifier(Glass(shape: Capsule()))
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .accessibilityIdentifier("count")
            }
        }
        .frame(height: 54)
        .padding(16).padding(.leading, wide && desk.overview ? Overview.width + 12 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .ignoresSafeArea(.keyboard)
    }

    private func go(_ way: [Route]) {
        var plain = Transaction()
        // From one notebook to another without passing the folder.
        plain.disablesAnimations = !way.isEmpty
        withTransaction(plain) { path = way }
    }

    // MARK: The header

    @ToolbarContentBuilder private var header: some ToolbarContent {
        if wide, writes {
            ToolbarItemGroup(placement: .topBarLeading) { undoing }.plain
            if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarLeading) }
        }
        ToolbarItemGroup(placement: wide ? .topBarLeading : .topBarTrailing) {
            Button("Pages", systemImage: "sidebar.left") { desk.toggleOverview() }
            Button("Read", systemImage: "book") { desk.toggleStill() }
        }
        .plain
        ToolbarItem(placement: .principal) {
            if writes {
                Tools(desk: desk)
            } else {
                Menu { others } label: {
                    HStack(spacing: 4) {
                        Text(store[id]?.name ?? "").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: wide ? 360 : 92).frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .plain
        ToolbarItemGroup(placement: .topBarTrailing) {
            if writes {
                Menu {
                    if !wide { undoing }
                    Section {
                        Button("Add before", systemImage: "arrow.left") { desk.addPage(.before) }
                        Button("Add after", systemImage: "arrow.right") { desk.addPage(.after) }
                        Button("Add a PDF or slides", systemImage: "doc.richtext") { importing = true }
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
                Button("Typed, in LaTeX", systemImage: "function") {
                    desk.flush()
                    copying = true
                }
            } label: { Label("Share", systemImage: "square.and.arrow.up") }
        }
        .plain
        if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
        ToolbarItem(placement: .topBarTrailing) {
            Button { desk.togglePanel() } label: { Label { Text("Claude") } icon: { Mark() } }
        }
        .plain
    }

    /// Hands out a PDF of this page, or of all.
    private func share(_ all: Bool) {
        desk.flush()
        guard var book = store[id] else { return }
        let name = all ? book.name : "\(book.name), page \(desk.at + 1)"
        if !all { book.pages = [book.pages[desk.at]] }
        Task { [book] in
            do { try await Share.pages(book, named: name) } catch { desk.trouble = error.localizedDescription }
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

/// The ground of the header: one bar across the whole screen, with the page beginning below it.
private struct Bar: View {
    var body: some View {
        Color.clear.frame(height: 0)
            .background(.white.opacity(0.55), ignoresSafeAreaEdges: .top)
            .background(.regularMaterial, ignoresSafeAreaEdges: .top)
            .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.13)).frame(height: 0.5) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}

private extension ToolbarContent {
    /// Without glass of its own: it lies on the bar.
    @ToolbarContentBuilder var plain: some ToolbarContent {
        if #available(iOS 26, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}
