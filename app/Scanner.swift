import SwiftUI
import VisionKit

/// The camera that finds paper and straightens it. What it saw comes back as a PDF, to become a notebook.
struct Scanner: UIViewControllerRepresentable {
    let done: (Result<URL, Error>) -> Void
    @Environment(\.dismiss) private var dismiss

    nonisolated static let name = String(localized: "Scan")
    static var works: Bool { VNDocumentCameraViewController.isSupported }

    func makeCoordinator() -> Eye { Eye(self) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}

    @MainActor final class Eye: NSObject, VNDocumentCameraViewControllerDelegate {
        private let scanner: Scanner

        init(_ scanner: Scanner) { self.scanner = scanner }

        func documentCameraViewController(_ camera: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            scanner.dismiss()
            let done = scanner.done
            Task { @MainActor in
                Tally.did("scan")
                let result = await Studio.make { Result { try Scanner.pdf(scan) } }
                done(result)
            }
        }

        func documentCameraViewControllerDidCancel(_ camera: VNDocumentCameraViewController) { scanner.dismiss() }

        func documentCameraViewController(_ camera: VNDocumentCameraViewController, didFailWithError error: Error) {
            scanner.dismiss()
            scanner.done(.failure(error))
        }
    }

    /// Every sheet as a page, as wide as A4. Sharp enough to read, and small enough for iCloud.
    nonisolated private static func pdf(_ scan: VNDocumentCameraScan) throws -> URL {
        let data = UIGraphicsPDFRenderer(bounds: Export.sheet).pdfData { context in
            for number in 0..<scan.pageCount {
                autoreleasepool {
                    let seen = scan.imageOfPage(at: number), pixels = max(seen.size.width, seen.size.height) * seen.scale
                    guard pixels > 0 else { return }
                    let part = min(1, 2600 / pixels) * seen.scale
                    let size = CGSize(width: (seen.size.width * part).rounded(), height: (seen.size.height * part).rounded())
                    let format = UIGraphicsImageRendererFormat()
                    (format.scale, format.opaque) = (1, true)
                    let small = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.75) { _ in seen.draw(in: CGRect(origin: .zero, size: size)) }
                    let page = CGRect(x: 0, y: 0, width: Export.sheet.width, height: Export.sheet.width * size.height / size.width)
                    context.beginPage(withBounds: page, pageInfo: [:])
                    UIImage(data: small)?.draw(in: page)
                }
            }
        }
        let name = Self.name + " " + Date.now.formatted(.dateTime.day().month().hour().minute()).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name + ".pdf")
        try Disk.write(data, to: file)
        return file
    }
}
