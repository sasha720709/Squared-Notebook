import SwiftUI

/// The cover of a notebook: a pattern in one of a few quiet colours. It is drawn, so it is sharp in every size.
struct CoverArt: Hashable {
    enum Pattern: String, CaseIterable { case plain, stripes, dots, grid, waves, triangles, arches, diamonds }
    enum Tone: String, CaseIterable { case graphite, navy, sky, sage, sand, rose, plum }

    var pattern: Pattern
    var tone: Tone

    /// As it is kept with the notebook. One that only a newer version knows is no cover here.
    var kept: String { pattern.rawValue + "." + tone.rawValue }

    init(pattern: Pattern, tone: Tone) { (self.pattern, self.tone) = (pattern, tone) }

    init?(_ kept: String?) {
        let parts = (kept ?? "").split(separator: ".").map(String.init)
        guard parts.count == 2, let pattern = Pattern(rawValue: parts[0]), let tone = Tone(rawValue: parts[1]) else { return nil }
        self.init(pattern: pattern, tone: tone)
    }
}

extension CoverArt.Tone {
    var color: Color {
        switch self {
        case .graphite: Color(red: 0.27, green: 0.28, blue: 0.3)
        case .navy: Color(red: 0.17, green: 0.25, blue: 0.4)
        case .sky: Color(red: 0.49, green: 0.64, blue: 0.79)
        case .sage: Color(red: 0.5, green: 0.61, blue: 0.52)
        case .sand: Color(red: 0.85, green: 0.77, blue: 0.65)
        case .rose: Color(red: 0.82, green: 0.61, blue: 0.6)
        case .plum: Color(red: 0.43, green: 0.31, blue: 0.43)
        }
    }
}

extension CoverArt.Pattern {
    /// Everything goes by the short side, so that it looks the same upright and on the long side.
    func path(_ size: CGSize) -> (lines: Path, fills: Path) {
        let step = min(size.width, size.height) / 8
        var lines = Path(), fills = Path()
        guard step > 0 else { return (lines, fills) }
        let columns = Int(size.width / step) + 2, rows = Int(size.height / step) + 2
        switch self {
        case .plain: break
        case .stripes:
            for at in stride(from: -size.height, to: size.width, by: step) {
                lines.move(to: CGPoint(x: at, y: size.height))
                lines.addLine(to: CGPoint(x: at + size.height, y: 0))
            }
        case .dots:
            for row in 0..<rows {
                for column in 0..<columns {
                    let x = (Double(column) + (row % 2 == 0 ? 0.25 : 0.75)) * step, y = (Double(row) + 0.5) * step
                    fills.addEllipse(in: CGRect(x: x - step * 0.13, y: y - step * 0.13, width: step * 0.26, height: step * 0.26))
                }
            }
        case .grid:
            for column in 0..<columns {
                lines.move(to: CGPoint(x: Double(column) * step, y: 0))
                lines.addLine(to: CGPoint(x: Double(column) * step, y: size.height))
            }
            for row in 0..<rows {
                lines.move(to: CGPoint(x: 0, y: Double(row) * step))
                lines.addLine(to: CGPoint(x: size.width, y: Double(row) * step))
            }
        case .waves:
            for row in 0..<rows {
                let y = Double(row) * step
                lines.move(to: CGPoint(x: 0, y: y))
                for column in 0..<columns {
                    let x = Double(column) * step
                    lines.addQuadCurve(to: CGPoint(x: x + step, y: y), control: CGPoint(x: x + step / 2, y: y + (column % 2 == 0 ? step : -step) * 0.7))
                }
            }
        case .triangles:
            for row in 0..<rows {
                for column in 0..<columns where (row + column) % 2 == 0 {
                    let x = Double(column) * step, y = Double(row) * step
                    fills.move(to: CGPoint(x: x, y: y + step))
                    fills.addLine(to: CGPoint(x: x + step / 2, y: y))
                    fills.addLine(to: CGPoint(x: x + step, y: y + step))
                    fills.closeSubpath()
                }
            }
        case .arches:
            // The rows are closer to each other than wide.
            for row in 0..<(Int(size.height / (step * 0.7)) + 2) {
                for column in 0..<columns {
                    let middle = CGPoint(x: (Double(column) + (row % 2 == 0 ? 0 : 0.5)) * step, y: Double(row) * step * 0.7)
                    for part in [0.5, 0.28] {
                        lines.move(to: CGPoint(x: middle.x - step * part, y: middle.y))
                        lines.addArc(center: middle, radius: step * part, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    }
                }
            }
        case .diamonds:
            for row in 0..<rows {
                for column in 0..<columns {
                    let x = Double(column) * step, y = Double(row) * step, half = step * 0.3
                    guard (row + column) % 2 == 0 else { continue }
                    fills.move(to: CGPoint(x: x, y: y - half))
                    fills.addLine(to: CGPoint(x: x + half, y: y))
                    fills.addLine(to: CGPoint(x: x, y: y + half))
                    fills.addLine(to: CGPoint(x: x - half, y: y))
                    fills.closeSubpath()
                }
            }
        }
        return (lines, fills)
    }
}

/// A cover, as large as there is room.
struct CoverFace: View {
    let art: CoverArt

    var body: some View {
        SwiftUI.Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(art.tone.color))
            let (lines, fills) = art.pattern.path(size), light = GraphicsContext.Shading.color(.white.opacity(0.3))
            context.stroke(lines, with: light, lineWidth: max(0.8, min(size.width, size.height) / 110))
            context.fill(fills, with: light)
            // The back of the book.
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width * 0.06, height: size.height)), with: .color(.black.opacity(0.16)))
        }
        .accessibilityHidden(true)
    }
}

/// No cover, or a pattern and its colour.
struct CoverPicker: View {
    @Binding var art: CoverArt?
    /// The colour stays when the pattern is taken away and comes back.
    @State private var tone = CoverArt.Tone.navy

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    tile("None", on: art == nil) { art = nil } face: {
                        ZStack {
                            Color.white
                            Image(systemName: "nosign").font(.title3).foregroundStyle(.gray)
                        }
                    }
                    ForEach(CoverArt.Pattern.allCases, id: \.self) { pattern in
                        tile(pattern.rawValue.capitalized, on: art?.pattern == pattern) { art = CoverArt(pattern: pattern, tone: tone) } face: { CoverFace(art: CoverArt(pattern: pattern, tone: tone)) }
                    }
                }
                .padding(3)
            }
            .scrollClipDisabled()
            if art != nil {
                HStack(spacing: 14) {
                    ForEach(CoverArt.Tone.allCases, id: \.self) { one in
                        Button {
                            tone = one
                            art?.tone = one
                        } label: {
                            Circle().fill(one.color).frame(width: 30, height: 30)
                                .overlay { if one == tone { Circle().strokeBorder(Color.accentColor, lineWidth: 3).padding(-5) } }
                                .padding(5).contentShape(Circle())
                        }
                        .accessibilityLabel(one.rawValue.capitalized)
                        .accessibilityAddTraits(one == tone ? .isSelected : [])
                    }
                }
                .transition(.opacity)
            }
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.25), value: art == nil)
        .onAppear { if let art { tone = art.tone } }
    }

    private func tile<Face: View>(_ name: String, on: Bool, _ choose: @escaping () -> Void, @ViewBuilder face: () -> Face) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        return Button(action: choose) {
            face().frame(width: 62, height: 86).clipShape(shape)
                .overlay { shape.strokeBorder(on ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: on ? 3 : 1) }
                .contentShape(shape)
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What the last new notebook was like. The next one starts the same, and quick notes have the same pages.
enum Usual {
    private static let kept = UserDefaults.standard
    static var wide: Bool { get { kept.bool(forKey: "new.wide") } set { kept.set(newValue, forKey: "new.wide") } }
    static var down: Bool { get { kept.bool(forKey: "new.down") } set { kept.set(newValue, forKey: "new.down") } }
    static var cover: String? { get { kept.string(forKey: "new.cover") } set { kept.set(newValue, forKey: "new.cover") } }
}

/// Asks what a new notebook should be like. Everything is as it was the last time, so one tap is enough.
struct NewNotebook: View {
    /// Who names it when nobody does.
    let namer: String?
    let make: (_ name: String, _ cover: String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var wide = Usual.wide
    @State private var down = Usual.down
    @State private var art = CoverArt(Usual.cover)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview.frame(maxWidth: .infinity).frame(height: 190)
                }
                .listRowBackground(Color.clear)
                Section {
                    TextField("Name", text: $name).submitLabel(.done).onSubmit(create).accessibilityIdentifier("new-name")
                } footer: { if let namer { Text("Leave it empty, and \(namer) names it after you close it.") } }
                Section {
                    // The same words and signs as in the menu of the page button.
                    choice("Orientation", $wide, ("Portrait", "rectangle.portrait"), ("Landscape", "rectangle"))
                    choice("Scrolling", $down, ("Sideways", "arrow.left.and.right"), ("Downwards", "arrow.up.and.down"))
                } header: { Text("Pages") } footer: { Text(down ? "The next page is below, for writing and for reading." : "The next page is on the right.") }
                Section("Cover") { CoverPicker(art: $art).padding(.vertical, 6) }
            }
            .navigationTitle("New notebook").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Create", action: create) }
            }
        }
    }

    /// A segment shows words or a sign, not both: the sign stands beside them, for what is chosen.
    private func choice(_ title: String, _ on: Binding<Bool>, _ no: (name: String, sign: String), _ yes: (name: String, sign: String)) -> some View {
        LabeledContent {
            Picker(title, selection: on.animation(.snappy(duration: 0.3))) {
                Text(no.name).tag(false)
                Text(yes.name).tag(true)
            }
            .pickerStyle(.segmented).frame(maxWidth: 260)
        } label: { Label(title, systemImage: on.wrappedValue ? yes.sign : no.sign) }
    }

    /// The first page or the cover, and where the next page comes.
    private var preview: some View {
        let long = 150.0, short = long / 1.414, size = wide ? CGSize(width: long, height: short) : CGSize(width: short, height: long)
        let shape = RoundedRectangle(cornerRadius: 7)
        return ZStack {
            shape.fill(.white.opacity(0.75)).overlay { shape.strokeBorder(.primary.opacity(0.15)) }
                .frame(width: size.width, height: size.height)
                .scaleEffect(0.92)
                .offset(x: down ? 0 : 22, y: down ? 22 : 0)
            Group { if let art { CoverFace(art: art) } else { paper } }
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.black.opacity(0.1)) }
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
        .accessibilityHidden(true)
    }

    private var paper: some View {
        SwiftUI.Canvas { context, size in
            context.withCGContext { page in
                let whole = wide ? Paper.wide : Paper.size, scale = size.width / whole.width * 2
                page.scaleBy(x: scale, y: scale)
                Sheet.usual.draw(whole, in: page, gray: Sheet.grayUsual, line: 0.6 / scale)
            }
        }
        .background(.white)
    }

    private func create() {
        (Usual.wide, Usual.down, Usual.cover) = (wide, down, art?.kept)
        make(name.trimmingCharacters(in: .whitespacesAndNewlines), art?.kept)
    }
}

/// Another cover for a notebook that is there.
struct ChangeCover: View {
    let id: UUID
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CoverPicker(art: Binding { CoverArt(store[id]?.cover) } set: { new in store.update(id, quietly: true) { $0.cover = new?.kept } }).padding(.vertical, 6)
                } footer: { Text("Without a cover, you see the page that was open last.") }
            }
            .navigationTitle("Cover").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium])
    }
}
