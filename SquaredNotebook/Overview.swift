import SwiftUI
import UniformTypeIdentifiers

/// All pages of the notebook at a glance: a tap goes to one, the ribbon marks it, and held
/// and dragged it changes its place. Nothing else.
struct Overview: View {
    static let width = 316.0
    let id: UUID
    let desk: Desk
    @Environment(Store.self) private var store
    @State private var dragged: UUID?

    var body: some View {
        let notebook = store[id], marks = Set(notebook?.marks ?? [])
        ScrollViewReader { reader in
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 18, alignment: .bottom), GridItem(.flexible(), alignment: .bottom)], spacing: 16) {
                    ForEach(Array((notebook?.pages ?? []).enumerated()), id: \.element) { index, page in
                        if let notebook {
                            tile(notebook, page, index, marked: marks.contains(page)).id(page)
                        }
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .onAppear { if let pages = notebook?.pages, pages.indices.contains(desk.at) { reader.scrollTo(pages[desk.at], anchor: .center) } }
        }
    }

    private func tile(_ notebook: Notebook, _ page: UUID, _ index: Int, marked: Bool) -> some View {
        let open = index == desk.at
        return VStack(spacing: 6) {
            Thumb(notebook: notebook, page: page, version: desk.versions[page] ?? 0)
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.accentColor, lineWidth: open ? 3 : 0) }
                .overlay(alignment: .topTrailing) {
                    if marked || !desk.reading {
                        Button { desk.mark(page) } label: {
                            Image(systemName: marked ? "bookmark.fill" : "bookmark")
                                .font(.system(size: 17))
                                .foregroundStyle(marked ? AnyShapeStyle(.red) : AnyShapeStyle(.black.opacity(0.28)))
                                .frame(width: 40, height: 40).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(desk.reading)
                        .accessibilityLabel(marked ? "Remove bookmark \(index + 1)" : "Bookmark \(index + 1)")
                    }
                }
            Text("\(index + 1)").font(.caption.weight(open ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(open ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }
        .contentShape(Rectangle())
        .onTapGesture { desk.go(to: index) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-\(index + 1)")
        .opacity(dragged == page ? 0.35 : 1)
        .onDrag {
            guard !desk.reading else { return NSItemProvider() }
            dragged = page
            return NSItemProvider(object: page.uuidString as NSString)
        } preview: {
            Thumb(notebook: notebook, page: page, version: desk.versions[page] ?? 0).frame(width: 120)
        }
        .onDrop(of: [.text], delegate: Swap(page: page, desk: desk, pages: notebook.pages, dragged: $dragged))
    }

    /// The others make room while a page is carried over them.
    private struct Swap: DropDelegate {
        let page: UUID
        let desk: Desk
        let pages: [UUID]
        @Binding var dragged: UUID?

        func validateDrop(info: DropInfo) -> Bool { dragged != nil }
        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

        func dropEntered(info: DropInfo) {
            guard let dragged, dragged != page, let place = pages.firstIndex(of: page) else { return }
            withAnimation(.snappy(duration: 0.25)) { desk.move(dragged, to: place) }
        }

        func performDrop(info: DropInfo) -> Bool {
            dragged = nil
            return true
        }
    }
}

/// A small picture of a page.
private struct Thumb: View {
    let notebook: Notebook
    let page: UUID
    /// Goes up when the page was changed.
    let version: Int
    @State private var picture: UIImage?

    var body: some View {
        let size = Paper.size(notebook.print(page))
        Color.white
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .overlay { if let picture { Image(uiImage: picture).resizable() } }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .shadow(color: .black.opacity(0.16), radius: 4, y: 1.5)
            .task(id: version) {
                let notebook = notebook, page = page
                picture = await Task.detached { Export.picture(notebook, page, scale: 0.42) }.value
            }
    }
}
