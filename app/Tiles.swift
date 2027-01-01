import SwiftUI

/// As many beside each other as there is room for. Each has a place that is worked out from the room alone, and
/// an animation of its own that takes it there: when there is room for fewer in a row, they move down one by one.
/// While they move, nothing is laid out: they lie over the whole width, and the menu is only a part of their place.
/// A row is only as high as what is in it, and what comes after the folders begins a row of its own.
struct Tiles<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.room) private var room
    @Environment(\.lead) private var lead
    @Environment(\.home) private var home
    @Environment(\.unseen) private var unseen
    @State private var sight = Sight()
    /// Where nobody says how much room there is.
    @State private var measured = 0.0
    /// A line of a name, and the word below it.
    @ScaledMetric(relativeTo: .subheadline) private var name = 18.0
    @ScaledMetric(relativeTo: .caption) private var word = 16.0
    private static var gap: Double { 12 }
    private static var line: Double { 15 }

    /// What can be seen of them, and how they stood before. Nothing is made anew when this changes.
    private final class Sight {
        var span: ClosedRange<Double>?
        var count = 0
        var tall = 0.0
        /// Whether something that goes from one height to another passes what can be seen.
        func meets(_ one: Double, _ other: Double, _ more: Double) -> Bool {
            guard let span else { return true }
            return max(one, other) + more > span.lowerBound && min(one, other) - more < span.upperBound
        }
    }

    var body: some View {
        let glide: Animation? = unseen ? nil : home?.glide ?? .glide
        // Without the margins of the page.
        let width = room.map { $0 - 52 } ?? measured
        // Two beside each other also on a small screen. The menu changes nothing about the size.
        let wide = min(Shape.wide(room.map { $0 + lead } ?? 0), max(60, (width - Self.gap) / 2)), count = max(1, Int((width + Self.gap + 0.5) / (wide + Self.gap)))
        let step = (width + Self.gap) / Double(count)
        ZStack(alignment: .topLeading) {
            // Before the room is known there are no tiles: they would fly in from a wrong place.
            if width > 0 {
                Group(subviews: content) { all in
                    let shapes = all.map(\.containerValues.shape), now = stand(shapes, wide, count), before = sight.count > 0 && sight.count != count ? stand(shapes, wide, sight.count) : now
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(all.enumerated()), id: \.element.id) { index, tile in
                            let one = now.places[index], place = CGSize(width: lead + Double(one.column) * step + (step - Self.gap - wide) / 2, height: one.top)
                            tile
.background { if CommandLine.arguments.contains("beside") { Behind(name: "tile") } }
                                // As high as it likes: should a name need more than was thought, it isn't cut.
                                .frame(width: wide).fixedSize(horizontal: false, vertical: true)
                                .offset(place)
                                // One that can't be seen, neither before nor after, is there at once: every one that
                                // moves costs time in every picture.
                                .animation(sight.meets(before.places[index].top, place.height, 2 * (wide / Shape.slim + 60)) ? glide : nil, value: place)
                        }
                    }
                    // Whatever the height does, they aren't measured again.
                    .fixedSize()
                    .animation(sight.meets(sight.tall, now.tall, wide / Shape.slim + 60) ? glide : nil) { $0.frame(height: now.tall, alignment: .topLeading) }
                    .onChange(of: count, initial: true) { sight.count = count }
                    .onChange(of: now.tall, initial: true) { sight.tall = now.tall }
                }
                // Said here: a tile doesn't hear what is said to its stand-in above.
                .environment(\.tile, wide)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { if room == nil { measured = $0 } }
        .onGeometryChange(for: CGRect?.self) { $0.bounds(of: .scrollView) } action: { seen in sight.span = seen.map { Double($0.minY)...Double(max($0.minY, $0.maxY)) } }
    }

    /// Where each of them is with so many in a row, and how high all of it is. Their pictures end on one line.
    private func stand(_ shapes: [Shape], _ wide: Double, _ count: Int) -> (places: [(column: Int, top: Double)], tall: Double) {
        var places: [(column: Int, top: Double)] = [], top = 0.0, first = 0
        places.reserveCapacity(shapes.count)
        while first < shapes.count {
            var end = first + 1
            while end < shapes.count, end - first < count, shapes[end].folder == shapes[first].folder { end += 1 }
            let row = shapes[first..<end], high = row.map { wide / $0.box }.max() ?? 0
            for (column, shape) in row.enumerated() { places.append((column, top + high - wide / shape.box)) }
            top += high + (row.map { Shape.space + Double(Shape.fit($0.name, wide).lines) * name + ($0.detail ? word : 0) }.max() ?? 0) + Self.line
            first = end
        }
        return (places, max(0, top - Self.line))
    }

    /// What has to be known of a tile before it is laid out.
    typealias Shape = TileShape
}

struct TileShape {
    var name = ""
    /// Something is written below the name.
    var detail = true
    /// Width through height of the picture.
    var ratio = 0.707
    var folder = false

    /// An upright page fills nearly the whole width of its tile.
    static let slim = 0.73
    /// Between the picture and the name.
    static let space = 5.0
    /// Width through height of the place for the picture.
    var box: Double { max(Self.slim, ratio) }

    /// How wide tiles are in a window: about 130, so that little is left over between them with the menu and without
    /// it. An iPhone and the library over a page have larger ones, two in a row.
    @MainActor static func wide(_ window: Double) -> Double {
        guard window > 500 else { return 156 }
        if let known = widths[window] { return known }
        let gap = 12.0, rooms = [window - 52, window - 332].filter { $0 > 250 }
        var best = 130.0, least = Double.infinity
        for wide in stride(from: 118.0, through: 136, by: 1) {
            var lost = 0.35 * abs(wide - 130)
            for room in rooms {
                let count = ((room + gap + 0.5) / (wide + gap)).rounded(.down)
                lost += (room + gap) / count - wide - gap
            }
            if lost < least { (best, least) = (wide, lost) }
        }
        widths[window] = best
        return best
    }
    @MainActor private static var widths: [Double: Double] = [:]

    /// How many lines a name needs. A word that is a little too long for the tile makes it smaller, so that it
    /// isn't torn in two.
    @MainActor static func fit(_ name: String, _ wide: Double) -> (lines: Int, size: Double?) {
        let base = Double(UIFont.preferredFont(forTextStyle: .subheadline).pointSize), key = "\(base) \(wide) \(name)"
        if let known = fits[key] { return known }
        // Measured at every size: small letters stand further apart.
        func long(_ text: String, _ size: Double) -> Double { Double((text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold)]).width) }
        // What is drawn can be a little longer than what was measured.
        let room = wide - 3
        var size: Double?
        if long(name, base) > room {
            // A line may also end after a hyphen.
            let words = name.replacingOccurrences(of: "-", with: "- ").split(whereSeparator: \.isWhitespace).map(String.init)
            func whole(_ size: Double) -> Bool { words.allSatisfy { long($0, size) <= room } }
            if !whole(base) { size = stride(from: base - 0.5, through: base * 0.75, by: -0.5).first(where: whole) }
        }
        let fit = (lines: long(name, size ?? base) > room || name.contains("\n") ? 2 : 1, size: size)
        if fits.count > 4000 { fits = [:] }
        fits[key] = fit
        return fit
    }
    @MainActor private static var fits: [String: (lines: Int, size: Double?)] = [:]
}

extension ContainerValues {
    @Entry var shape = TileShape()
}

extension EnvironmentValues {
    /// Every picture has the same place, however flat it is: in a row that scrolls sideways, and in the bin.
    @Entry var even = false
    /// How wide a tile is, where that is known.
    @Entry var tile: Double?
}

/// What a tap on a tile does: on the picture it opens, on the name it lets that be written anew.
struct Touch {
    let open: () -> Void
    /// Nil where names can't be changed. A tap on the name opens too, then.
    let rename: ((String) -> Void)?
}

extension EnvironmentValues {
    @Entry var touch: Touch?
}

/// What every tile has: a picture that stands on one line with those beside it, the name, and a word below.
struct Stand<Content: View>: View {
    let name: String
    var detail = ""
    /// Width through height of the picture.
    var ratio = 0.707
    var pinned = false
    @ViewBuilder let picture: Content
    @Environment(\.touch) private var touch
    @Environment(\.even) private var even
    @Environment(\.tile) private var tile
    @Environment(\.dynamicTypeSize) private var type
    @State private var renaming = false

    var body: some View {
        VStack(spacing: 0) {
            if let touch { Button(action: touch.open) { stood }.buttonStyle(Springy()).accessibilityLabel(name) } else { stood }
            Color.clear.frame(height: TileShape.space)
            if let rename = touch?.rename {
                if renaming {
                    NameField(name: name) { new in
                        renaming = false
                        if let new { rename(new) }
                    }
                } else {
                    title.contentShape(Rectangle()).onTapGesture { renaming = true }.accessibilityAddTraits(.isButton).accessibilityHint("Changes the name")
                }
            } else { title.modifier(Opens(touch: touch)) }
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head).padding(.top, 1).modifier(Opens(touch: touch)) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }

    /// A long one gets a little smaller before a word is torn or anything is left out.
    private var title: some View {
        // Read here so that it is made anew when the letters of the whole iPad change their size.
        _ = type
        let size = tile.flatMap { TileShape.fit(name, $0).size }
        return Text(name).font(size.map { Font.system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(size == nil ? 0.8 : 1)
    }

    private var stood: some View {
        Color.clear
            .aspectRatio(even ? 0.88 : max(TileShape.slim, ratio), contentMode: .fit)
            .overlay(alignment: .bottom) {
                picture
                    .aspectRatio(ratio, contentMode: .fit)
                    .overlay(alignment: .topTrailing) {
                        if pinned { Image(systemName: "pin.fill").font(.system(size: 13)).foregroundStyle(.gray).padding(9).accessibilityLabel("Pinned") }
                    }
            }
            .contentShape(Rectangle())
    }
}

/// Words that open their tile. Where the tile has no taps of its own, they are left to what is around it.
private struct Opens: ViewModifier {
    let touch: Touch?
    func body(content: Content) -> some View { if let touch { content.onTapGesture(perform: touch.open) } else { content } }
}

/// A name that is being written anew in its place, all of it selected. Return or a tap elsewhere keeps it.
private struct NameField: View {
    let name: String
    /// Nil if it stays as it was.
    let done: (String?) -> Void
    @State private var text = ""
    @State private var selection: TextSelection?
    @State private var over = false
    @FocusState private var typing: Bool

    var body: some View {
        TextField("Name", text: $text, selection: $selection)
            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            .textFieldStyle(.plain).submitLabel(.done).autocorrectionDisabled()
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.vivid, lineWidth: 1.5) }
            .focused($typing)
            .onAppear {
                text = name
                typing = true
            }
            .onChange(of: typing) {
                if typing { selection = TextSelection(range: text.startIndex..<text.endIndex) } else { finish() }
            }
            .onSubmit(finish)
            .onDisappear(perform: finish)
    }

    private func finish() {
        guard !over else { return }
        over = true
        let new = text.trimmingCharacters(in: .whitespacesAndNewlines)
        done(new.isEmpty || new == name ? nil : new)
    }
}

/// A folder, solid, in the colour of the theme.
struct FolderTile: View {
    let folder: Folder
    @Environment(Store.self) private var store
    @State private var over = false

    var body: some View {
        let count = store.folders(in: folder.id).count + store.notebooks(in: folder.id).count + store.documents(in: folder.id).count
        Stand(name: folder.name, detail: count == 0 ? String(localized: "Empty") : count == 1 ? String(localized: "1 item") : String(localized: "\(count) items"), ratio: 1.2, pinned: folder.pinned == true) {
            ZStack {
                FolderBack().fill(Color.folderBack)
                // Something is in it.
                if count > 0 {
                    GeometryReader { box in
                        Rectangle().fill(.white).frame(width: box.size.width * 0.84, height: box.size.height * 0.3)
                            .position(x: box.size.width / 2, y: box.size.height * 0.31)
                    }
                }
                FolderFront().fill(over ? AnyShapeStyle(Color.vivid.opacity(0.8)) : AnyShapeStyle(LinearGradient(colors: [Color.folder, Color.folder, Color.folderBack], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 1.25))))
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
struct FolderBack: Shape {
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
struct FolderFront: Shape {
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
    var path: String?

    /// What becomes a notebook when it is opened is called like one.
    static func name(_ document: Document) -> String { document.type == "application/pdf" ? (document.name as NSString).deletingPathExtension : document.name }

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
        Stand(name: Self.name(document), detail: path ?? (document.waiting ? "" : String(localized: "On Google Drive"))) {
            RoundedRectangle(cornerRadius: 8).fill(Color.card)
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.1)) }
                .overlay { if busy { ProgressView() } else { Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(Color.sign.opacity(0.65)) } }
        }
    }
}

/// The page of a notebook that was open last.
struct Cover: View {
    let notebook: Notebook
    var path: String?
    @State private var picture: UIImage?

    /// Width through height. A book with a cover has the shape of its first page.
    static func ratio(_ notebook: Notebook) -> Double {
        let size = notebook.isBoard ? CGSize(width: 5, height: 4) : CoverArt(notebook.cover) != nil ? (notebook.wide(notebook.pages[0]) ? Paper.wide : Paper.size) : notebook.area(notebook.pages[min(notebook.open, notebook.pages.count - 1)]).size
        return min(max(size.width / max(size.height, 1), 0.6), 1.9)
    }

    var body: some View {
        let page = notebook.pages[min(notebook.open, notebook.pages.count - 1)], drawn = picture ?? Covers.ready(notebook), art = notebook.isBoard ? nil : CoverArt(notebook.cover)
        Stand(name: notebook.name, detail: path ?? notebook.changed.formatted(.dateTime.day().month().hour().minute()), ratio: Self.ratio(notebook), pinned: notebook.pinned == true) {
            Color((art == nil && notebook.dark(page) ? Tint.dark : .blue).ground)
                .overlay { if let art { CoverFace(art: art) } else if let drawn { Image(uiImage: drawn).resizable().aspectRatio(contentMode: notebook.isBoard ? .fit : .fill) } }
                .overlay(alignment: .bottomTrailing) {
                    // An empty one would look like an empty notebook.
                    if notebook.isBoard || notebook.isCanvas {
                        Image(systemName: notebook.isBoard ? "scribble.variable" : "paintpalette").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 28, height: 28).background(.black.opacity(0.6), in: Circle()).padding(7)
                            .accessibilityLabel(notebook.isBoard ? "Whiteboard" : "Canvas")
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.black.opacity(0.08), lineWidth: 0.5) }
                // The shadow of a plain shape costs next to nothing.
                .background { RoundedRectangle(cornerRadius: 8).fill(.white.shadow(.drop(color: .black.opacity(0.16), radius: 5, y: 2))) }
        }
        .task(id: [notebook.changed.description, notebook.cover ?? ""]) {
            guard CoverArt(notebook.cover) == nil || notebook.isBoard else { return }
            if let new = await Covers.draw(notebook) { picture = new }
        }
    }
}
