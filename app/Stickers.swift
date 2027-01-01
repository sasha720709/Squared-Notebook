import SwiftUI

/// Stickers of the app's own, drawn for it (`art/stickers.py`). On a page each is a picture like any other, so that it
/// can be moved and gets larger, and every version of the app shows it.
enum Sticker: String, CaseIterable, Identifiable {
    case check, cross, important, question, idea, star, heart, pin, flag, arrow, trophy, fire
    case smile, wow, tired, cat, coffee, book, clock, rocket, sun, moon, cloud, flower
    var id: String { rawValue }

    /// For VoiceOver.
    var name: LocalizedStringKey {
        switch self {
        case .check: "Check mark"
        case .cross: "Cross"
        case .important: "Important"
        case .question: "Question"
        case .idea: "Idea"
        case .star: "Star"
        case .heart: "Heart"
        case .pin: "Pushpin"
        case .flag: "Flag"
        case .arrow: "Arrow"
        case .trophy: "Trophy"
        case .fire: "Fire"
        case .smile: "Smile"
        case .wow: "Wow"
        case .tired: "Tired"
        case .cat: "Cat"
        case .coffee: "Coffee"
        case .book: "Book"
        case .clock: "Alarm clock"
        case .rocket: "Rocket"
        case .sun: "Sun"
        case .moon: "Moon"
        case .cloud: "Cloud"
        case .flower: "Flower"
        }
    }

    var pdf: Data? { Bundle.main.url(forResource: "sticker-" + rawValue, withExtension: "pdf").flatMap { try? Data(contentsOf: $0) } }

    @MainActor private static var small: [Sticker: UIImage] = [:]
    /// As it is seen where one is chosen.
    @MainActor var image: UIImage? {
        if let known = Self.small[self] { return known }
        guard let pdf, let source = CGDataProvider(data: pdf as CFData), let page = CGPDFDocument(source)?.page(at: 1).map(Papers.Leaf.init) else { return nil }
        let size = CGSize(width: 56, height: 56), format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (3, false)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { Papers.draw(page, filling: size, in: $0.cgContext) }
        Self.small[self] = image
        return image
    }

    /// Puts its file beside the notebook, once for however many of them, and lays it around a point.
    func keep(in notebook: UUID, at middle: CGPoint, on page: CGSize, wide: Double) throws -> Picture {
        guard let pdf else { throw Trouble(text: "This picture is empty.") }
        let name = Papers.name(pdf), file = Papers.file(notebook, name)
        try Disk.queue.sync { if !FileManager.default.fileExists(atPath: file.path) { try Disk.write(pdf, to: file) } }
        return Picture(file: name, box: CGRect(x: min(max(middle.x - wide / 2, 0), page.width - wide), y: min(max(middle.y - wide / 2, 0), page.height - wide), width: wide, height: wide))
    }
}

struct StickerButton: View {
    let desk: Desk
    let size: Double
    @State private var open = false

    var body: some View {
        Button { open = true } label: { BarSign(item: .sticker, size: size, lit: open) }
            .buttonStyle(Springy(depth: 0.82, lift: 1)).accessibilityLabel(BarItem.sticker.name)
            .popover(isPresented: $open) {
                StickerChoices { one in
                    open = false
                    desk.stick(one)
                }
                .presentationCompactAdaptation(.popover)
            }
    }
}

struct StickerChoices: View {
    let choose: (Sticker) -> Void

    var body: some View {
        // Fewer beside each other in a narrow window.
        let across = min(max(Int(((Front.window?.bounds.width ?? 1000) - 48) / 64), 3), 6)
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(60), spacing: 4), count: across), spacing: 4) {
            ForEach(Sticker.allCases) { one in
                Button { choose(one) } label: {
                    Group { if let image = one.image { Image(uiImage: image) } else { Color.clear } }
                        .frame(width: 60, height: 60).contentShape(Rectangle())
                }
                .buttonStyle(Springy(depth: 0.85)).accessibilityLabel(one.name)
            }
        }
        .padding(14)
    }
}
