import SwiftUI

/// As many beside each other as there is room for. When the room changes, each goes to its new place by itself.
struct Tiles: Layout {
    var least = 148.0
    var gap = 22.0
    var line = 30.0

    private func measure(_ width: Double, _ subviews: Subviews) -> (count: Int, wide: Double, rows: [Double]) {
        let count = max(1, Int((width + gap) / (least + gap))), wide = max(0, (width - gap * Double(count - 1)) / Double(count))
        let high = subviews.map { Double($0.sizeThatFits(ProposedViewSize(width: wide, height: nil)).height) }
        let rows = stride(from: 0, to: high.count, by: count).map { high[$0..<min($0 + count, high.count)].max() ?? 0 }
        return (count, wide, rows)
    }

    private func width(_ proposal: ProposedViewSize) -> Double {
        let width = Double(proposal.width ?? 600)
        return width.isFinite ? width : 600
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = width(proposal), rows = measure(width, subviews).rows
        return CGSize(width: width, height: rows.reduce(0, +) + line * Double(max(0, rows.count - 1)))
    }

    func placeSubviews(in box: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (count, wide, rows) = measure(box.width, subviews)
        var top = box.minY
        for (row, high) in rows.enumerated() {
            for column in 0..<count {
                let index = row * count + column
                guard index < subviews.count else { return }
                subviews[index].place(at: CGPoint(x: box.minX + Double(column) * (wide + gap), y: top), anchor: .topLeading, proposal: ProposedViewSize(width: wide, height: high))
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

/// A folder in lines, without a colour of its own.
struct FolderTile: View {
    let folder: Folder
    @Environment(Store.self) private var store
    @State private var over = false

    var body: some View {
        let count = store.folders(in: folder.id).count + store.notebooks(in: folder.id).count + store.documents(in: folder.id).count
        Stand(name: folder.name, detail: count == 0 ? "Empty" : count == 1 ? "1 item" : "\(count) items", ratio: 1.2, pinned: folder.pinned == true) {
            ZStack {
                FolderBack().fill(.primary.opacity(over ? 0.16 : 0.05))
                FolderBack().stroke(.primary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                FolderFront().stroke(.primary.opacity(0.6), lineWidth: 1.5)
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

/// The upper edge of its front.
private struct FolderFront: Shape {
    func path(in box: CGRect) -> Path {
        let round = box.width * 0.09, top = box.minY + box.height * 0.24
        return Path { path in
            path.move(to: CGPoint(x: box.minX, y: top + round))
            path.addQuadCurve(to: CGPoint(x: box.minX + round, y: top), control: CGPoint(x: box.minX, y: top))
            path.addLine(to: CGPoint(x: box.maxX - round, y: top))
            path.addQuadCurve(to: CGPoint(x: box.maxX, y: top + round), control: CGPoint(x: box.maxX, y: top))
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
        let page = notebook.pages[min(notebook.open, notebook.pages.count - 1)], size = notebook.isBoard ? CGSize(width: 5, height: 4) : notebook.area(page).size
        Stand(name: notebook.name, detail: path ?? notebook.changed.formatted(.dateTime.day().month().hour().minute()), ratio: min(max(size.width / max(size.height, 1), 0.6), 1.9), pinned: notebook.pinned == true) {
            Color.white
                .overlay { if let picture { Image(uiImage: picture).resizable().aspectRatio(contentMode: notebook.isBoard ? .fit : .fill) } }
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
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
        }
        .task(id: notebook.changed) {
            if let new = await Studio.picture(notebook, page, scale: 0.6) { picture = new }
        }
    }
}
