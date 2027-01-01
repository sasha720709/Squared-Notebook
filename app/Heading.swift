import SwiftUI

/// The letters of a header: like neat handwriting, in Latin, Cyrillic, Hebrew and Arabic. What they lack, such as
/// Chinese, comes from Apple's font.
struct Heading: ViewModifier {
    /// The name of a page, and not of a part of it.
    var large = false
    @ScaledMetric(relativeTo: .largeTitle) private var title = 33.0
    @ScaledMetric(relativeTo: .subheadline) private var part = 14.5

    func body(content: Content) -> some View { content.font(Self.font(large ? title : part, large)) }

    private static let ready: Void = {
        for name in ["", "Hebrew", "Arabic"].flatMap({ ["SqHead\($0)-Bold", "SqHead\($0)-Semibold"] }) {
            if let file = Bundle.main.url(forResource: name, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) }
        }
    }()

    @MainActor private static var made: [String: Font] = [:]

    @MainActor private static func font(_ size: Double, _ bold: Bool) -> Font {
        _ = ready
        let weight = bold ? "Bold" : "Semibold", key = "\(weight) \(size)"
        if let font = made[key] { return font }
        let others = ["Hebrew", "Arabic"].map { CTFontDescriptorCreateWithNameAndSize("SqHead\($0)-\(weight)" as CFString, size) }
        let whole = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: "SqHead-\(weight)", kCTFontCascadeListAttribute: others] as [CFString: Any] as CFDictionary)
        let font = Font(CTFontCreateWithFontDescriptor(whole, size, nil))
        made[key] = font
        return font
    }
}
