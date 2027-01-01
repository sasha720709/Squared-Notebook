import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A picture that lies on a page, under the ink. Its file is a PDF beside the notebook, just
/// like the PDFs that whole pages came from, so it goes to iCloud with them.
struct Picture: Codable, Identifiable, Hashable {
    var id = UUID()
    var file: String
    /// Where it lies, in points of the page.
    var box: CGRect

    /// Draws the pictures of a page, with the origin at the top left.
    static func draw(_ pictures: [Picture], _ notebook: UUID, in context: CGContext) {
        for picture in pictures {
            guard let page = picture.page(notebook) else { continue }
            context.saveGState()
            context.translateBy(x: picture.box.minX, y: picture.box.minY)
            Papers.draw(page, filling: picture.box.size, in: context)
            context.restoreGState()
        }
    }

    var print: Print { Print(file: file, page: 0, tall: 1) }
    func page(_ notebook: UUID) -> Papers.Leaf? { Papers.page(notebook, print) }

    /// The picture alone, sharp enough to be looked at from close by.
    func image(_ notebook: UUID) -> UIImage? {
        guard let page = page(notebook) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(4, 2400 / max(box.width, box.height, 1))
        format.opaque = false
        return UIGraphicsImageRenderer(size: box.size, format: format).image { Papers.draw(page, filling: box.size, in: $0.cgContext) }
    }

    /// Puts a photo beside the notebook, not larger than it can be seen, and lays it around a point.
    static func keep(_ image: UIImage, in notebook: UUID, at middle: CGPoint, on page: CGSize) throws -> Picture {
        let long = max(image.size.width, image.size.height) * image.scale, part = min(1, 2400 / max(long, 1))
        let size = CGSize(width: image.size.width * image.scale * part, height: image.size.height * image.scale * part)
        guard size.width >= 1, size.height >= 1 else { throw Trouble(text: "This picture is empty.") }
        let alpha = image.cgImage?.alphaInfo, clear = alpha.map { ![.none, .noneSkipFirst, .noneSkipLast].contains($0) } ?? false
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = !clear
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        // As a JPEG inside the PDF it takes a tenth of the room.
        let small = clear ? drawn : drawn.jpegData(compressionQuality: 0.85).flatMap(UIImage.init) ?? drawn
        let sheet = CGRect(x: 0, y: 0, width: 600, height: 600 * size.height / size.width)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            context.beginPage()
            small.draw(in: sheet)
        }
        let name = Papers.name(pdf)
        try Disk.queue.sync { try Disk.write(pdf, to: Papers.file(notebook, name)) }
        let fit = min(page.width * 0.6 / size.width, page.height * 0.5 / size.height, 1.2)
        let box = CGSize(width: size.width * fit, height: size.height * fit)
        return Picture(file: name, box: CGRect(x: min(max(middle.x - box.width / 2, 0), page.width - box.width), y: min(max(middle.y - box.height / 2, 0), max(0, page.height - box.height)), width: box.width, height: box.height))
    }
}

/// A page that was copied, with everything that is on it.
struct Copied: Codable {
    static let type = "com.sasha720709.squarednotebook.page"
    var ink: Data?
    var print: Print?
    var sheet: Sheet?
    var gray: Bool?
    var dark: Bool?
    var wide: Bool?
    var pictures: [Picture]?
    var things: [Thing]?
    var papers: [String: Data] = [:]

    init(_ notebook: Notebook, _ page: UUID) {
        ink = Disk.queue.sync { try? Data(contentsOf: Disk.ink(notebook.id, page)) }
        print = notebook.print(page)
        sheet = notebook.sheets?[page.uuidString]
        (gray, dark) = (notebook.tint(page) == .gray, notebook.tint(page) == .dark)
        wide = notebook.wide(page)
        pictures = notebook.pictures?[page.uuidString]
        things = notebook.things?[page.uuidString]
        for file in Set((pictures ?? []).map(\.file) + [print?.file].compactMap { $0 }) { papers[file] = try? Data(contentsOf: Papers.file(notebook.id, file)) }
    }

    /// Puts its files beside a notebook, as a new page that still has to be put into it.
    func place(in notebook: UUID) throws -> UUID {
        let page = UUID()
        try Disk.queue.sync {
            for (file, data) in papers { try Disk.write(data, to: Papers.file(notebook, file)) }
            if let ink { try Disk.write(ink, to: Disk.ink(notebook, page)) }
        }
        return page
    }
}

/// A picture in the hand: it moves with the finger or the Pencil, and grows at its corner.
final class Holder: UIView {
    /// The new place, in points of the screen inside the canvas, and whether that is the last word.
    var moved: (CGRect, Bool) -> Void = { _, _ in }
    var thrown: () -> Void = {}
    /// A tap on what is held: where, as parts of it.
    var tapped: (CGPoint) -> Void = { _ in }
    /// On dark paper its edge is lighter.
    var dark = false {
        didSet {
            guard dark != oldValue else { return }
            edge.layer.borderColor = Ink.mark(dark).cgColor
        }
    }
    /// Its shape may change too.
    var free = false
    /// The menu beside the bin, for what has one.
    var choices: UIMenu? {
        didSet {
            more.menu = choices
            more.isHidden = choices == nil
        }
    }
    private let more = UIButton(type: .system)
    private var start = CGRect.zero
    private let edge = UIView(), corner = UIView(), bin = UIButton(type: .system)

    init() {
        super.init(frame: .zero)
        layer.zPosition = 20
        accessibilityIdentifier = "holder"
        corner.backgroundColor = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1)
        corner.layer.cornerRadius = 11
        corner.layer.borderColor = UIColor.white.cgColor
        corner.layer.borderWidth = 2.5
        corner.isAccessibilityElement = true
        corner.accessibilityLabel = String(localized: "Size of the picture")
        bin.setImage(UIImage(systemName: "trash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)), for: .normal)
        bin.tintColor = .white
        bin.backgroundColor = .systemRed
        bin.layer.cornerRadius = 17
        bin.accessibilityLabel = String(localized: "Delete the picture")
        bin.addAction(UIAction { [weak self] _ in self?.thrown() }, for: .touchUpInside)
        // A view of its own: a border lies over everything inside, also over the bin.
        edge.layer.borderColor = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1).cgColor
        edge.layer.borderWidth = 2
        edge.isUserInteractionEnabled = false
        more.setImage(UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)), for: .normal)
        more.tintColor = .white
        more.backgroundColor = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1)
        more.layer.cornerRadius = 17
        more.showsMenuAsPrimaryAction = true
        more.isHidden = true
        more.accessibilityLabel = String(localized: "More")
        for view in [edge, corner, bin, more] { addSubview(view) }
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan)))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch)))
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func layoutSubviews() {
        super.layoutSubviews()
        corner.frame = CGRect(x: bounds.maxX - 11, y: bounds.maxY - 11, width: 22, height: 22)
        edge.frame = bounds
        // Beside the picture, above it or, at the top of the page, below.
        bin.frame = CGRect(x: bounds.maxX - 34, y: frame.minY < 46 ? bounds.maxY + 16 : -44, width: 34, height: 34)
        more.frame = bin.frame.offsetBy(dx: -42, dy: 0)
    }

    @objc private func tap(_ tap: UITapGestureRecognizer) {
        let here = tap.location(in: self)
        tapped(CGPoint(x: here.x / max(bounds.width, 1), y: here.y / max(bounds.height, 1)))
    }

    override var frame: CGRect { didSet { setNeedsLayout() } }

    /// The corner and the bin stick out.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.insetBy(dx: -24, dy: -24).contains(point) || bin.frame.insetBy(dx: -6, dy: -6).contains(point) || !more.isHidden && more.frame.insetBy(dx: -2, dy: -6).contains(point) }

    private var pulls = false

    @objc private func pan(_ pan: UIPanGestureRecognizer) {
        if pan.state == .began {
            let way = pan.translation(in: superview), here = pan.location(in: self), from = CGPoint(x: here.x - way.x, y: here.y - way.y)
            start = frame
            pulls = hypot(from.x - bounds.maxX, from.y - bounds.maxY) < 36
        }
        let way = pan.translation(in: superview)
        if pulls, free {
            moved(CGRect(origin: start.origin, size: CGSize(width: max(start.width + way.x, 12), height: max(start.height + way.y, 12))), pan.state == .ended || pan.state == .cancelled)
        } else if pulls {
            // Along its diagonal, so that it keeps its shape.
            let long = start.width * start.width + start.height * start.height, part = max(44 / max(start.width, 1), 1 + (way.x * start.width + way.y * start.height) / max(long, 1))
            moved(CGRect(origin: start.origin, size: CGSize(width: start.width * part, height: start.height * part)), pan.state == .ended || pan.state == .cancelled)
        } else {
            moved(start.offsetBy(dx: way.x, dy: way.y), pan.state == .ended || pan.state == .cancelled)
        }
    }

    @objc private func pinch(_ pinch: UIPinchGestureRecognizer) {
        if pinch.state == .began { start = frame }
        let part = max(pinch.scale, 44 / max(start.width, 1))
        moved(start.insetBy(dx: start.width * (1 - part) / 2, dy: start.height * (1 - part) / 2), pinch.state == .ended || pinch.state == .cancelled)
    }
}

/// The camera of the system.
struct Camera: UIViewControllerRepresentable {
    static var there: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    let taken: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Eye { Eye(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ camera: UIImagePickerController, context: Context) {}

    final class Eye: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: Camera
        init(_ camera: Camera) { self.camera = camera }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { camera.taken(image) }
            camera.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { camera.dismiss() }
    }
}
