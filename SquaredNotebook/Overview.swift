import SwiftUI

/// All pages of the notebook at a glance: a tap goes to one, the ribbon marks it, and held
/// and dragged it changes its place. The plus adds one.
struct Overview: View {
    static let width = 316.0
    let id: UUID
    let desk: Desk
    @Environment(Store.self) private var store
    /// On an iPhone that lies on its side the pages fill the screen, without the handle that closes them.
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dismiss) private var dismiss
    /// Only pages with a bookmark.
    @State private var marked = false

    var body: some View {
        let marks = Set(store[id]?.marks ?? []), some = marked && !marks.isEmpty
        Shelves(id: id, desk: desk, pages: (store[id]?.pages ?? []).filter { !some || marks.contains($0) }, whole: !some)
            .overlay(alignment: .bottom) {
                HStack(spacing: 12) {
                    if !desk.reading {
                        round("plus", "Add a page") {
                            marked = false
                            desk.addPage(.last)
                        }
                    }
                    if !marks.isEmpty { round(some ? "bookmark.fill" : "bookmark", some ? "All pages" : "Only bookmarks", some ? .red : .primary) { marked.toggle() } }
                    if height == .compact { round("xmark", "Close") { dismiss() } }
                }
                .padding(.bottom, 14)
            }
    }

    private func round(_ symbol: String, _ name: LocalizedStringKey, _ color: Color = .primary, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(color)
                .frame(width: 46, height: 46)
                .contentShape(Circle())
                .modifier(Glass(shape: Circle(), lively: true))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

private struct Shelves: UIViewRepresentable {
    let id: UUID
    let desk: Desk
    let pages: [UUID]
    /// All of them are there, so that they can change places.
    let whole: Bool
    @Environment(Store.self) private var store

    func makeCoordinator() -> Shelf { Shelf(id, desk, store) }
    func makeUIView(context: Context) -> UICollectionView { context.coordinator.view }
    func updateUIView(_ view: UICollectionView, context: Context) {
        context.coordinator.whole = whole
        context.coordinator.show(pages)
    }

    /// A collection view, because it knows how to let things be dragged to another place.
    @MainActor final class Shelf: NSObject, UICollectionViewDelegate {
        let view = UICollectionView(frame: .zero, collectionViewLayout: Grid())
        var whole = true
        private let id: UUID
        private let desk: Desk
        private let store: Store
        private var source: UICollectionViewDiffableDataSource<Int, UUID>?
        /// From the finger to the middle of the page it holds.
        private var grip = CGPoint.zero

        init(_ id: UUID, _ desk: Desk, _ store: Store) {
            (self.id, self.desk, self.store) = (id, desk, store)
            super.init()
            view.backgroundColor = .clear
            view.showsVerticalScrollIndicator = false
            view.alwaysBounceVertical = true
            view.delegate = self
            let cell = UICollectionView.CellRegistration<UICollectionViewCell, UUID> { cell, _, page in
                cell.contentConfiguration = UIHostingConfiguration { Tile(id: id, page: page, desk: desk).environment(store) }.margins(.all, 0)
                cell.backgroundConfiguration = .clear()
            }
            let source = UICollectionViewDiffableDataSource<Int, UUID>(collectionView: view) { view, place, page in
                view.dequeueConfiguredReusableCell(using: cell, for: place, item: page)
            }
            source.reorderingHandlers.canReorderItem = { [weak self] _ in !desk.reading && self?.whole == true }
            source.reorderingHandlers.didReorder = { desk.order($0.finalSnapshot.itemIdentifiers) }
            self.source = source
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
            hold.minimumPressDuration = 0.25
            view.addGestureRecognizer(hold)
        }

        func show(_ pages: [UUID]) {
            guard let source, case let old = source.snapshot().itemIdentifiers, old != pages else { return }
            let first = old.isEmpty, more = pages.count == old.count + 1
            let end = !more ? nil : pages.last.map(old.contains) == false ? pages.count - 1 : pages.first.map(old.contains) == false ? 0 : nil
            var new = NSDiffableDataSourceSnapshot<Int, UUID>()
            new.appendSections([0])
            new.appendItems(pages)
            source.apply(new, animatingDifferences: !first) { [view] in
                // By now there may be fewer again, and a place behind the last one would close the app.
                if let end, !first, end < view.numberOfItems(inSection: 0) { view.scrollToItem(at: IndexPath(item: end, section: 0), at: end == 0 ? .top : .bottom, animated: true) }
            }
            guard first else { return }
            DispatchQueue.main.async { [view, desk] in
                if pages.count > desk.at, desk.at < view.numberOfItems(inSection: 0) { view.scrollToItem(at: IndexPath(item: desk.at, section: 0), at: .centeredVertically, animated: false) }
            }
        }

        func collectionView(_ view: UICollectionView, didSelectItemAt place: IndexPath) {
            view.deselectItem(at: place, animated: false)
            if let page = source?.itemIdentifier(for: place), let index = store[id]?.pages.firstIndex(of: page) { desk.go(to: index) }
        }

        @objc private func held(_ hold: UILongPressGestureRecognizer) {
            let point = hold.location(in: view)
            switch hold.state {
            case .began:
                guard let place = view.indexPathForItem(at: point), let cell = view.cellForItem(at: place), view.beginInteractiveMovementForItem(at: place) else { return }
                grip = CGPoint(x: cell.center.x - point.x, y: cell.center.y - point.y)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                view.updateInteractiveMovementTargetPosition(cell.center)
            case .changed: view.updateInteractiveMovementTargetPosition(CGPoint(x: point.x + grip.x, y: point.y + grip.y))
            case .ended: view.endInteractiveMovement()
            default: view.cancelInteractiveMovement()
            }
        }
    }

    /// Two pages in a row, more where there is room. One that is held comes a little nearer.
    private final class Grid: UICollectionViewFlowLayout {
        override init() {
            super.init()
            let wide = (Overview.width - 54) / 2
            itemSize = CGSize(width: wide, height: (wide * Paper.size.height / Paper.size.width).rounded() + 24)
            minimumInteritemSpacing = 18
            minimumLineSpacing = 14
            sectionInset = UIEdgeInsets(top: 18, left: 18, bottom: 70, right: 18)
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        override func layoutAttributesForInteractivelyMovingItem(at place: IndexPath, withTargetPosition position: CGPoint) -> UICollectionViewLayoutAttributes {
            let held = super.layoutAttributesForInteractivelyMovingItem(at: place, withTargetPosition: position)
            held.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
            return held
        }
    }
}

/// One page in small, with its ribbon and its number.
private struct Tile: View {
    let id: UUID
    let page: UUID
    let desk: Desk
    @Environment(Store.self) private var store

    var body: some View {
        if let notebook = store[id], let index = notebook.pages.firstIndex(of: page) {
            let open = index == desk.at, marked = notebook.marks?.contains(page) == true
            VStack(spacing: 6) {
                Thumb(notebook: notebook, page: page, version: desk.versions[page] ?? 0)
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.vivid, lineWidth: open ? 3 : 0) }
                    .overlay(alignment: .topTrailing) {
                        if marked || !desk.reading {
                            Button { desk.mark(page) } label: {
                                Image(systemName: marked ? "bookmark.fill" : "bookmark")
                                    .font(.system(size: 17))
                                    .foregroundStyle(marked ? AnyShapeStyle(.red) : AnyShapeStyle((notebook.dark(page) ? Color.white : .black).opacity(0.28)))
                                    .frame(width: 40, height: 40).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(desk.reading)
                            .accessibilityLabel(marked ? "Remove bookmark \(index + 1)" : "Bookmark \(index + 1)")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                Text("\(index + 1)").font(.system(size: 12, weight: open ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(open ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(height: 18)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("overview-\(index + 1)")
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
        // How much of a whiteboard is used is known only once its ink was read, and that isn't done here.
        let size = notebook.isBoard ? picture?.size ?? CGSize(width: 900, height: 640) : notebook.area(page).size
        Color((notebook.dark(page) ? Tint.dark : .blue).ground)
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .overlay { if let picture { Image(uiImage: picture).resizable() } }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .shadow(color: .black.opacity(0.16), radius: 4, y: 1.5)
            .task(id: version) {
                if let new = await Studio.picture(notebook, page, scale: 0.42) { picture = new }
            }
    }
}
