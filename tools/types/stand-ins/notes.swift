// What typed notes need: the older way of laying out text, letters that grow with the system's, sharing words.
import Foundation

@MainActor class NSLayoutManager: NSObject {
    func addTextContainer(_ c: NSTextContainer) {}
    func characterIndex(for p: CGPoint, in c: NSTextContainer, fractionOfDistanceBetweenInsertionPoints f: UnsafeMutablePointer<CGFloat>?) -> Int { 0 }
    func boundingRect(forGlyphRange r: NSRange, in c: NSTextContainer) -> CGRect { .zero }
    func glyphRange(forCharacterRange r: NSRange, actualCharacterRange a: NSRangePointer?) -> NSRange { r }
}
extension NSTextStorage { @MainActor func addLayoutManager(_ m: NSLayoutManager) {} }
class UIFontMetrics: NSObject { init(forTextStyle s: UIFont.TextStyle) {}; func scaledFont(for f: UIFont) -> UIFont { f } }
extension ShareLink where I == Never, C == Never, D == CollectionOfOne<String> { init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> L) {} }
