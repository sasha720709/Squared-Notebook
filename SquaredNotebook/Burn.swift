import CoreGraphics
import Foundation
import PDFKit

/// In a PDF, what somebody wrote or marked in another app can lie above the page and not on it. Pages are
/// drawn here without it, so it would be missing without a word. It is made a part of the page.
enum Burn {
    /// Links and little notes stay out of it: they show nothing on the page.
    private static let seen: Set<String> = ["Ink", "Stamp", "FreeText", "Highlight", "Underline", "StrikeOut", "Squiggly", "Square", "Circle", "Line", "Polygon", "PolyLine", "Widget"]

    /// Nil if nothing lies above its pages, or if it can't be done.
    static func flat(_ data: Data) -> Data? {
        guard needed(data), let document = PDFDocument(data: data), !document.isLocked else { return nil }
        guard let new = document.dataRepresentation(options: [PDFDocumentWriteOption.burnInAnnotationsOption: true]),
              let source = CGDataProvider(data: new as CFData), CGPDFDocument(source)?.numberOfPages == document.pageCount else { return nil }
        return new
    }

    static func needed(_ data: Data) -> Bool {
        guard let source = CGDataProvider(data: data as CFData), let document = CGPDFDocument(source), document.numberOfPages > 0 else { return false }
        return (1...document.numberOfPages).contains { number in
            var list: CGPDFArrayRef?
            guard let page = document.page(at: number)?.dictionary, CGPDFDictionaryGetArray(page, "Annots", &list), let list else { return false }
            return (0..<CGPDFArrayGetCount(list)).contains { at in
                var one: CGPDFDictionaryRef?, kind: UnsafePointer<CChar>?
                guard CGPDFArrayGetDictionary(list, at, &one), let one, CGPDFDictionaryGetName(one, "Subtype", &kind), let kind else { return false }
                return seen.contains(String(cString: kind))
            }
        }
    }
}
