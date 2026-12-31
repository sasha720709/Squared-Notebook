import SwiftUI

/// As many beside each other as there is room for. Each has a place that is worked out from the room alone, and
/// an animation of its own that takes it there: when there is room for fewer in a row, they move down one by one.
/// While they move, nothing is laid out: they lie over the whole width, and the menu is only a part of their place.
struct Tiles<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.room) private var room
    @Environment(\.lead) private var lead
    @Environment(\.aside) private var way
    @Environment(\.unseen) private var unseen
    @State private var sight = TileSight()
    /// Where nobody says how much room there is.
    @State private var measured = 0.0
    /// The name in two lines, and what is below it.
    @ScaledMetric(relativeTo: .subheadline) private var words = 62.0

    var body: some View {
        let aside = unseen ? nil : way
        // Without the margins of the page.
        let width = room.map { $0 - 52 } ?? measured, plan = TilePlan(lead: lead, width: width, words: words), high = plan.high
        // How it is once the menu is opened or closed.
        let next = aside.map { TilePlan(lead: $0.lead, width: $0.room - 52, words: words) } ?? plan, glide: Animation? = unseen ? nil : aside?.home.glide ?? .glide
        ZStack(alignment: .topLeading) {
            // Before the room is known there are no tiles: they would fly in from a wrong place.
            if width > 0 {
                Group(subviews: content) { all in
                    let tall = plan.tall(all.count), later = next.tall(all.count), before: Int = sight.count > 0 ? sight.count : plan.count
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(all.enumerated()), id: \.element.id) { index, tile in
                            let place = plan.place(index), was = Double(index / before) * (high + TilePlan.line)
                            let seen = sight.meets(was, place.height, 2 * high)
                            tile
.background { if CommandLine.arguments.contains("beside") { Behind(name: "tile") } }
                                .frame(width: plan.wide, height: high, alignment: .top)
                                .modifier(TileOnWay(aside: aside, sight: sight, here: place, there: next.place(index), more: 2 * high))
                                // One that can't be seen, neither before nor after, is there at once: every one that
                                // moves costs time in every picture.
                                .animation(seen ? glide : nil, value: place)
                        }
                    }
                    // Whatever the height does, they aren't measured again.
                    .fixedSize()
                    .modifier(TilesHeight(aside: aside, sight: sight, here: tall, there: later, more: high, glide: sight.meets(sight.tall, tall, high) ? glide : nil))
                    .onChange(of: plan.count, initial: true) { sight.count = plan.count }
                    .onChange(of: tall, initial: true) { sight.tall = tall }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { if room == nil { measured = $0 } }
        .onGeometryChange(for: CGRect?.self) { $0.bounds(of: .scrollView) } action: { seen in sight.span = seen.map { Double($0.minY)...Double(max($0.minY, $0.maxY)) } }
    }
}

/// Where everything is when there is so much room.
private struct TilePlan {
    private static let size = 156.0, gap = 16.0
    static let line = 18.0
    let lead: Double
    let wide: Double
    let high: Double
    let count: Int
    let step: Double

    init(lead: Double, width: Double, words: Double) {
        self.lead = lead
        // Two beside each other also on a small screen.
        wide = min(Self.size, max(60, (width - Self.gap) / 2))
        count = max(1, Int((width + Self.gap + 0.5) / (wide + Self.gap)))
        high = wide / 0.88 + 12 + words
        step = (width + Self.gap) / Double(count)
    }

    func place(_ index: Int) -> CGSize {
        CGSize(width: lead + Double(index % count) * step + (step - Self.gap - wide) / 2, height: Double(index / count) * (high + Self.line))
    }

    func tall(_ all: Int) -> Double { max(0, Double((all + count - 1) / count) * (high + Self.line) - Self.line) }
}

/// What can be seen of the tiles, and how they stood before. Nothing is made anew when this changes.
private final class TileSight {
    var span: ClosedRange<Double>?
    var count = 0
    var tall = 0.0
    /// Whether something that goes from one height to another passes what can be seen.
    func meets(_ one: Double, _ other: Double, _ more: Double) -> Bool {
        guard let span else { return true }
        return max(one, other) + more > span.lowerBound && min(one, other) - more < span.upperBound
    }
}

/// Where a tile is. While a finger pulls the menu, it is on its way to where it will be then. Only this is made anew at
/// every step, and only for tiles near what can be seen.
private struct TileOnWay: ViewModifier {
    let aside: MenuWay?
    let sight: TileSight
    let here: CGSize
    let there: CGSize
    let more: Double

    func body(content: Content) -> some View {
        let goes = aside?.home.pulls == true && sight.meets(here.height, there.height, more), part = goes ? aside?.home.part ?? 0 : 0
        content.offset(x: here.width + (there.width - here.width) * part, y: here.height + (there.height - here.height) * part)
    }
}

/// How high all of them are, in the same way.
private struct TilesHeight: ViewModifier {
    let aside: MenuWay?
    let sight: TileSight
    let here: Double
    let there: Double
    let more: Double
    /// Not while it goes along with a finger.
    let glide: Animation?

    func body(content: Content) -> some View {
        let goes = here != there && aside?.home.pulls == true && sight.meets(here, there, more)
        content.animation(goes ? nil : glide) { $0.frame(height: here + (there - here) * (goes ? aside?.home.part ?? 0 : 0), alignment: .topLeading) }
    }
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
    @State private var renaming = false

    var body: some View {
        VStack(spacing: 5) {
            if let touch { Button(action: touch.open) { stood }.buttonStyle(Springy()).accessibilityLabel(name) } else { stood }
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
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head).modifier(Opens(touch: touch)) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }

    private var title: some View { Text(name).font(.subheadline.weight(.semibold)).lineLimit(2) }

    private var stood: some View {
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
        Stand(name: document.type == "application/pdf" ? (document.name as NSString).deletingPathExtension : document.name, detail: document.waiting ? "" : String(localized: "On Google Drive")) {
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

    var body: some View {
        let page = notebook.pages[min(notebook.open, notebook.pages.count - 1)], drawn = picture ?? Covers.ready(notebook), art = notebook.isBoard ? nil : CoverArt(notebook.cover)
        // A book with a cover has the shape of its first page.
        let size = notebook.isBoard ? CGSize(width: 5, height: 4) : art != nil ? (notebook.wide(notebook.pages[0]) ? Paper.wide : Paper.size) : notebook.area(page).size
        Stand(name: notebook.name, detail: path ?? notebook.changed.formatted(.dateTime.day().month().hour().minute()), ratio: min(max(size.width / max(size.height, 1), 0.6), 1.9), pinned: notebook.pinned == true) {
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
