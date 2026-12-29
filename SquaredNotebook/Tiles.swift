import SwiftUI

/// As many beside each other as there is room for. When the room changes, each goes to its new place by itself.
/// They keep their size, so that only their places move: that is light enough to stay smooth.
struct Tiles: Layout {
    var size = 156.0
    var gap = 16.0
    var line = 30.0

    /// How high each is at a width, so that they aren't measured again for every frame.
    struct Heights {
        var wide = -1.0
        var all: [Double] = []
    }

    func makeCache(subviews: Subviews) -> Heights { Heights() }
    func updateCache(_ cache: inout Heights, subviews: Subviews) { cache = Heights() }

    private func measure(_ width: Double, _ subviews: Subviews, _ cache: inout Heights) -> (count: Int, wide: Double, rows: [Double]) {
        // Two beside each other also on a small screen.
        let wide = min(size, max(60, (width - gap) / 2)), count = max(1, Int((width + gap + 0.5) / (wide + gap)))
        if cache.wide != wide || cache.all.count != subviews.count {
            cache = Heights(wide: wide, all: subviews.map { Double($0.sizeThatFits(ProposedViewSize(width: wide, height: nil)).height) })
        }
        let high = cache.all
        let rows = stride(from: 0, to: high.count, by: count).map { high[$0..<min($0 + count, high.count)].max() ?? 0 }
        return (count, wide, rows)
    }

    private func width(_ proposal: ProposedViewSize) -> Double {
        let width = Double(proposal.width ?? 600)
        return width.isFinite ? width : 600
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Heights) -> CGSize {
        let width = width(proposal), rows = measure(width, subviews, &cache).rows
        return CGSize(width: width, height: rows.reduce(0, +) + line * Double(max(0, rows.count - 1)))
    }

    func placeSubviews(in box: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Heights) {
        let (count, wide, rows) = measure(Double(box.width), subviews, &cache), step = (Double(box.width) + gap) / Double(count)
        var top = Double(box.minY)
        for (row, high) in rows.enumerated() {
            for column in 0..<count {
                let index = row * count + column
                guard index < subviews.count else { return }
                let left = Double(box.minX) + Double(column) * step + (step - gap - wide) / 2
                subviews[index].place(at: CGPoint(x: left, y: top), anchor: .topLeading, proposal: ProposedViewSize(width: wide, height: high))
            }
            top += high + line
        }
    }
}

/// What every tile has: a picture that stands on one line with those beside it, the name, and a word below.
struct Stand<Content: View>: View {
    let name: String
    var detail = ""
    /// Width through height of the picture.
    var ratio = 0.707
    var pinned = false
    @ViewBuilder let picture: Content

    var body: some View {
        VStack(spacing: 5) {
            Color.clear
                .aspectRatio(0.88, contentMode: .fit)
                .overlay(alignment: .bottom) {
                    picture
                        .aspectRatio(ratio, contentMode: .fit)
                        .overlay(alignment: .topTrailing) {
                            if pinned { Image(systemName: "pin.fill").font(.system(size: 13)).foregroundStyle(.gray).padding(9).accessibilityLabel("Pinned") }
                        }
                }
                .padding(.bottom, 7)
            Text(name).font(.subheadline.weight(.semibold)).lineLimit(2)
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }
}

/// A folder, solid and without a loud colour.
struct FolderTile: View {
    let folder: Folder
    @Environment(Store.self) private var store
    @State private var over = false

    var body: some View {
        let count = store.folders(in: folder.id).count + store.notebooks(in: folder.id).count + store.documents(in: folder.id).count
        Stand(name: folder.name, detail: count == 0 ? "Empty" : count == 1 ? "1 item" : "\(count) items", ratio: 1.2, pinned: folder.pinned == true) {
            ZStack {
                FolderBack().fill(Color.folderBack)
                // Something is in it.
                if count > 0 {
                    GeometryReader { box in
                        Rectangle().fill(.white).frame(width: box.size.width * 0.84, height: box.size.height * 0.3)
                            .position(x: box.size.width / 2, y: box.size.height * 0.31)
                    }
                }
                FolderFront().fill(over ? AnyShapeStyle(Color.accentColor.opacity(0.8)) : AnyShapeStyle(LinearGradient(colors: [Color.folder, Color.folder, Color.folderBack], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 1.25))))
                FolderFront().stroke(.white.opacity(0.35), lineWidth: 1)
            }
            .padding(1)
        }
        .scaleEffect(over ? 1.05 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.4), value: over)
        .modifier(Dropping(folder: folder.id, over: $over))
    }
}

/// The whole of a folder, with its tab.
private struct FolderBack: Shape {
    func path(in box: CGRect) -> Path {
        let round = box.width * 0.09, tab = box.minX + box.width * 0.4, bend = box.width * 0.07, top = box.minY + box.height * 0.09
        return Path { path in
            path.move(to: CGPoint(x: box.minX, y: box.minY + round))
            path.addQuadCurve(to: CGPoint(x: box.minX + round, y: box.minY), control: CGPoint(x: box.minX, y: box.minY))
            path.addLine(to: CGPoint(x: tab - bend, y: box.minY))
            path.addCurve(to: CGPoint(x: tab + bend, y: top), control1: CGPoint(x: tab, y: box.minY), control2: CGPoint(x: tab, y: top))
            path.addLine(to: CGPoint(x: box.maxX - round, y: top))
            path.addQuadCurve(to: CGPoint(x: box.maxX, y: top + round), control: CGPoint(x: box.maxX, y: top))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - round))
            path.addQuadCurve(to: CGPoint(x: box.maxX - round, y: box.maxY), control: CGPoint(x: box.maxX, y: box.maxY))
            path.addLine(to: CGPoint(x: box.minX + round, y: box.maxY))
            path.addQuadCurve(to: CGPoint(x: box.minX, y: box.maxY - round), control: CGPoint(x: box.minX, y: box.maxY))
            path.closeSubpath()
        }
    }
}

/// Its front, which covers most of the back.
private struct FolderFront: Shape {
    func path(in box: CGRect) -> Path {
        let round = box.width * 0.09, top = box.minY + box.height * 0.24
        return Path { path in
            path.move(to: CGPoint(x: box.minX, y: top + round))
            path.addQuadCurve(to: CGPoint(x: box.minX + round, y: top), control: CGPoint(x: box.minX, y: top))
            path.addLine(to: CGPoint(x: box.maxX - round, y: top))
            path.addQuadCurve(to: CGPoint(x: box.maxX, y: top + round), control: CGPoint(x: box.maxX, y: top))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - round))
            path.addQuadCurve(to: CGPoint(x: box.maxX - round, y: box.maxY), control: CGPoint(x: box.maxX, y: box.maxY))
            path.addLine(to: CGPoint(x: box.minX + round, y: box.maxY))
            path.addQuadCurve(to: CGPoint(x: box.minX, y: box.maxY - round), control: CGPoint(x: box.minX, y: box.maxY))
            path.closeSubpath()
        }
    }
}

/// A file that isn't a notebook, or not yet.
struct DocumentTile: View {
    let document: Document
    let busy: Bool

    private var symbol: String {
        switch document.type {
        case "application/pdf": "doc.richtext"
        case let type where type.hasPrefix("image/"): "photo"
        case "application/vnd.google-apps.spreadsheet": "tablecells"
        case "application/vnd.google-apps.presentation", "application/vnd.openxmlformats-officedocument.presentationml.presentation": "play.rectangle"
        default: document.isText ? "doc.text" : "doc"
        }
    }

    var body: some View {
        // What becomes a notebook when it is opened is called like one.
        Stand(name: document.type == "application/pdf" ? (document.name as NSString).deletingPathExtension : document.name, detail: document.waiting ? "Waiting for Drive" : "") {
            RoundedRectangle(cornerRadius: 8).fill(Color.card)
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.1)) }
                .overlay { if busy { ProgressView() } else { Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(.secondary) } }
        }
    }
}

/// The page of a notebook that was open last.
struct Cover: View {
    let notebook: Notebook
    var path: String?
    @State private var picture: UIImage?

    var body: some View {
        let page = notebook.pages[min(notebook.open, notebook.pages.count - 1)], drawn = picture ?? Covers.ready(notebook), size = notebook.isBoard ? CGSize(width: 5, height: 4) : notebook.area(page).size
        Stand(name: notebook.name, detail: path ?? notebook.changed.formatted(.dateTime.day().month().hour().minute()), ratio: min(max(size.width / max(size.height, 1), 0.6), 1.9), pinned: notebook.pinned == true) {
            Color.white
                .overlay { if let drawn { Image(uiImage: drawn).resizable().aspectRatio(contentMode: notebook.isBoard ? .fit : .fill) } }
                .overlay(alignment: .bottomTrailing) {
                    // An empty whiteboard would look like an empty notebook.
                    if notebook.isBoard {
                        Image(systemName: "scribble.variable").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 28, height: 28).background(.black.opacity(0.6), in: Circle()).padding(7)
                            .accessibilityLabel("Whiteboard")
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.black.opacity(0.08), lineWidth: 0.5) }
                // The shadow of a plain shape costs next to nothing.
                .background { RoundedRectangle(cornerRadius: 8).fill(.white.shadow(.drop(color: .black.opacity(0.16), radius: 5, y: 2))) }
        }
        .task(id: notebook.changed) {
            if let new = await Covers.draw(notebook) { picture = new }
        }
    }
}
