@_exported import Foundation
@_exported import FoundationNetworking
@_exported import FoundationXML
@_exported import Observation
@_exported import Dispatch
@_exported import Glibc

// Stand-ins for Apple's libraries, only to look at the types of the app's code without a Mac. Nothing here does anything.

func no<T>() -> T { fatalError() }

struct Selector: Equatable, Sendable { init(_ name: String) {} }
typealias CFString = NSString
typealias CFDictionary = NSDictionary
typealias CFArray = NSArray
typealias CFData = NSData
typealias CFURL = NSURL
typealias CFTypeRef = AnyObject
typealias CFTimeInterval = Double
typealias CFAbsoluteTime = Double
typealias CFIndex = Int
typealias CFStringEncoding = UInt32
enum CFStringEncodings: UInt32 { case windowsHebrew, isoLatinHebrew, dosRussian, windowsCyrillic }
func CFStringConvertEncodingToNSStringEncoding(_ some: CFStringEncoding) -> UInt { 0 }
typealias CFOptionFlags = UInt
class CFRunLoop {}
class CFRunLoopObserver {}
struct CFRunLoopMode { static let commonModes = CFRunLoopMode(), defaultMode = CFRunLoopMode() }
struct CFRunLoopActivity: OptionSet, Sendable { let rawValue: CFOptionFlags; static let entry = Self(rawValue: 1), beforeTimers = Self(rawValue: 2), beforeSources = Self(rawValue: 4), beforeWaiting = Self(rawValue: 32), afterWaiting = Self(rawValue: 64), exit = Self(rawValue: 128) }
func CFRunLoopGetMain() -> CFRunLoop! { no() }
func CFRunLoopGetCurrent() -> CFRunLoop! { no() }
func CFRunLoopObserverCreateWithHandler(_ a: AnyObject?, _ activities: CFOptionFlags, _ repeats: Bool, _ order: CFIndex, _ block: ((CFRunLoopObserver?, CFRunLoopActivity) -> Void)!) -> CFRunLoopObserver! { no() }
func CFRunLoopAddObserver(_ loop: CFRunLoop!, _ one: CFRunLoopObserver!, _ mode: CFRunLoopMode!) {}
func CFRunLoopRemoveObserver(_ loop: CFRunLoop!, _ one: CFRunLoopObserver!, _ mode: CFRunLoopMode!) {}
struct CFRange { var location = 0, length = 0; init() {}; init(location: Int, length: Int) {} }

// MARK: Words

struct LocalizedStringResource: ExpressibleByStringInterpolation, Hashable, Sendable, Codable {
    typealias StringInterpolation = String.LocalizationValue.StringInterpolation
    struct BundleDescription: Sendable { static let main = BundleDescription(); static func atURL(_ url: URL) -> Self { no() } }
    init(stringLiteral value: String) {}
    init(stringInterpolation: StringInterpolation) {}
    init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current) {}
    init(_ key: String.LocalizationValue, table: String? = nil, locale: Locale = .current, comment: StaticString? = nil) {}
    var key: String { no() }
    var locale: Locale { get { no() } set {} }
}
extension String {
    struct LocalizationValue: ExpressibleByStringInterpolation, Hashable, Sendable, Codable {
        struct StringInterpolation: StringInterpolationProtocol {
            init(literalCapacity: Int, interpolationCount: Int) {}
            mutating func appendLiteral(_ literal: String) {}
            mutating func appendInterpolation(_ string: String) {}
            mutating func appendInterpolation(_ string: Substring) {}
            mutating func appendInterpolation(_ resource: LocalizedStringResource) {}
            mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) {}
            mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) {}
            mutating func appendInterpolation<F: FormatStyle>(_ value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {}
        }
        init(stringLiteral value: String) {}
        init(stringInterpolation: StringInterpolation) {}
        init(_ value: String) {}
    }
    init(localized key: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) { self = "" }
    init(localized resource: LocalizedStringResource) { self = "" }
    init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) { self = "" }
}
protocol _FormatSpecifiable: Equatable {}
extension Int: _FormatSpecifiable {}
extension Int64: _FormatSpecifiable {}
extension UInt64: _FormatSpecifiable {}
extension Double: _FormatSpecifiable {}
extension Float: _FormatSpecifiable {}
extension CGFloat: _FormatSpecifiable {}

// MARK: Files and the system

class UndoManager: NSObject, @unchecked Sendable { func undoNestedGroup() {};
    func registerUndo<T: AnyObject>(withTarget target: T, handler: @escaping @MainActor @Sendable (T) -> Void) {}
    func undo() {}
    func redo() {}
    func beginUndoGrouping() {}
    func endUndoGrouping() {}
    func removeAllActions() {}
    func removeAllActions(withTarget target: Any) {}
    func disableUndoRegistration() {}
    func enableUndoRegistration() {}
    func setActionName(_ name: String) {}
    var canUndo: Bool { no() }
    var canRedo: Bool { no() }
    var isUndoing: Bool { no() }
    var isRedoing: Bool { no() }
    var groupsByEvent = true
    var groupingLevel = 0
    var levelsOfUndo = 0
    var isUndoRegistrationEnabled: Bool { no() }
}
class NSItemProvider: NSObject, @unchecked Sendable {
    override init() {}
    init(object: Any) {}
    init?(contentsOf url: URL?) {}
    init(item: Any?, typeIdentifier: String?) {}
    var registeredTypeIdentifiers: [String] { no() }
    var suggestedName: String?
    func registeredContentTypes(conformingTo type: UTType) -> [UTType] { no() }
    var registeredContentTypes: [UTType] { no() }
    func hasItemConformingToTypeIdentifier(_ type: String) -> Bool { no() }
    func canLoadObject(ofClass type: AnyClass) -> Bool { no() }
    func canLoadObject<T>(ofClass type: T.Type) -> Bool { no() }
    @discardableResult func loadObject(ofClass type: UIImage.Type, completionHandler: @escaping @Sendable (Any?, Error?) -> Void) -> Progress { no() }
    @discardableResult func loadObject<T>(ofClass type: T.Type, completionHandler: @escaping @Sendable (T?, Error?) -> Void) -> Progress { no() }
    @discardableResult func loadDataRepresentation(forTypeIdentifier type: String, completionHandler: @escaping @Sendable (Data?, Error?) -> Void) -> Progress { no() }
    @discardableResult func loadDataRepresentation(for type: UTType, completionHandler: @escaping @Sendable (Data?, Error?) -> Void) -> Progress { no() }
    @discardableResult func loadFileRepresentation(forTypeIdentifier type: String, completionHandler: @escaping @Sendable (URL?, Error?) -> Void) -> Progress { no() }
    @discardableResult func loadFileRepresentation(for type: UTType, openInPlace: Bool = false, completionHandler: @escaping @Sendable (URL?, Bool, Error?) -> Void) -> Progress { no() }
    @discardableResult func loadInPlaceFileRepresentation(forTypeIdentifier type: String, completionHandler: @escaping @Sendable (URL?, Bool, Error?) -> Void) -> Progress { no() }
    func registerDataRepresentation(forTypeIdentifier type: String, visibility: Int = 0, loadHandler: @escaping @Sendable (@escaping (Data?, Error?) -> Void) -> Progress?) {}
}
class NSFileCoordinator: NSObject {
    struct ReadingOptions: OptionSet { let rawValue: UInt; static let withoutChanges = ReadingOptions(rawValue: 1), forUploading = ReadingOptions(rawValue: 2), immediatelyAvailableMetadataOnly = ReadingOptions(rawValue: 4) }
    struct WritingOptions: OptionSet { let rawValue: UInt; static let forReplacing = WritingOptions(rawValue: 1), forDeleting = WritingOptions(rawValue: 2), forMoving = WritingOptions(rawValue: 4), forMerging = WritingOptions(rawValue: 8) }
    override init() {}
    init(filePresenter: Any?) {}
    func coordinate(readingItemAt url: URL, options: ReadingOptions = [], error: UnsafeMutablePointer<NSError?>?, byAccessor: (URL) -> Void) {}
    func coordinate(writingItemAt url: URL, options: WritingOptions = [], error: UnsafeMutablePointer<NSError?>?, byAccessor: (URL) -> Void) {}
    func coordinate(readingItemAt one: URL, options: ReadingOptions = [], writingItemAt two: URL, options more: WritingOptions = [], error: UnsafeMutablePointer<NSError?>?, byAccessor: (URL, URL) -> Void) {}
}
class NSFileVersion: NSObject {
    class func currentVersionOfItem(at url: URL) -> NSFileVersion? { nil }
    class func otherVersionsOfItem(at url: URL) -> [NSFileVersion]? { nil }
    class func unresolvedConflictVersionsOfItem(at url: URL) -> [NSFileVersion]? { nil }
    class func removeOtherVersionsOfItem(at url: URL) throws {}
    var url: URL { no() }
    var modificationDate: Date?
    var isConflict: Bool { no() }
    var isResolved = false
    func remove() throws {}
    @discardableResult func replaceItem(at url: URL, options: Int = 0) throws -> URL { no() }
}
class NSMetadataItem: NSObject { func value(forAttribute key: String) -> Any? { nil } }
class NSMetadataQuery: NSObject, @unchecked Sendable {
    var searchScopes: [Any] = []
    var predicate: NSPredicate?
    var results: [Any] { no() }
    var resultCount: Int { no() }
    var operationQueue: OperationQueue?
    var notificationBatchingInterval = 0.0
    func result(at index: Int) -> Any { no() }
    @discardableResult func start() -> Bool { no() }
    func stop() {}
    func disableUpdates() {}
    func enableUpdates() {}
}
extension NSNotification.Name {
    static let NSMetadataQueryDidFinishGathering = Self("a"), NSMetadataQueryDidUpdate = Self("b"), NSUbiquityIdentityDidChange = Self("c")
}
let NSMetadataQueryUbiquitousDataScope = "", NSMetadataQueryUbiquitousDocumentsScope = "", NSMetadataItemFSNameKey = "", NSMetadataItemURLKey = "", NSMetadataUbiquitousItemUploadingErrorKey = "", NSMetadataItemFSContentChangeDateKey = "", NSMetadataUbiquitousItemDownloadingStatusKey = "", NSMetadataUbiquitousItemDownloadingStatusCurrent = "", NSMetadataUbiquitousItemIsUploadedKey = "", NSMetadataUbiquitousItemHasUnresolvedConflictsKey = ""
extension FileManager {
    func url(forUbiquityContainerIdentifier name: String?) -> URL? { nil }
    func containerURL(forSecurityApplicationGroupIdentifier name: String) -> URL? { nil }
    func startDownloadingUbiquitousItem(at url: URL) throws {}
    func evictUbiquitousItem(at url: URL) throws {}
    func isUbiquitousItem(at url: URL) -> Bool { false }
    var ubiquityIdentityToken: (any NSCoding & NSCopying & NSObjectProtocol)? { nil }
}
extension NSPredicate { convenience init(format: String, _ args: Any...) { self.init(value: true) } }
extension URL {
    func startAccessingSecurityScopedResource() -> Bool { false }
    func stopAccessingSecurityScopedResource() {}
}
enum CFNotificationSuspensionBehavior { case deliverImmediately, coalesce, drop, hold }
struct CFNotificationName { init(_ name: CFString) {}; var rawValue: CFString { no() } }
class CFNotificationCenter {}
func CFNotificationCenterGetDarwinNotifyCenter() -> CFNotificationCenter! { nil }
func CFNotificationCenterPostNotification(_ a: CFNotificationCenter!, _ b: CFNotificationName!, _ c: UnsafeRawPointer!, _ d: CFDictionary!, _ e: Bool) {}
func CFNotificationCenterAddObserver(_ a: CFNotificationCenter!, _ b: UnsafeRawPointer!, _ c: ((CFNotificationCenter?, UnsafeMutableRawPointer?, CFNotificationName?, UnsafeRawPointer?, CFDictionary?) -> Void)!, _ d: CFString!, _ e: UnsafeRawPointer!, _ f: CFNotificationSuspensionBehavior) {}

/// Apple's own lock, and its log.
struct OSAllocatedUnfairLock<State>: @unchecked Sendable {
    init(initialState: State) {}
    init(uncheckedState: State) {}
    func withLock<R: Sendable>(_ body: @Sendable (inout State) throws -> R) rethrows -> R { no() }
    func withLockUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R { no() }
}
extension OSAllocatedUnfairLock where State == Void { init() {}; func lock() {}; func unlock() {}; func withLock<R: Sendable>(_ body: @Sendable () throws -> R) rethrows -> R { no() } }
func os_proc_available_memory() -> Int { 0 }
struct Logger: Sendable { init(subsystem: String, category: String) {}; func log(_ s: String) {}; func error(_ s: String) {}; func info(_ s: String) {} }

// MARK: Secrets

enum Insecure { struct MD5 { static func hash<D: DataProtocol>(data: D) -> Digest { no() }; init() {}; mutating func update<D: DataProtocol>(data: D) {}; func finalize() -> Digest { no() } }; typealias SHA1 = MD5 }
struct Digest: Sequence, Hashable, ContiguousBytes, Sendable { func makeIterator() -> Array<UInt8>.Iterator { no() }; func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { no() } }
struct SHA256 { static func hash<D: DataProtocol>(data: D) -> Digest { no() }; init() {}; mutating func update<D: DataProtocol>(data: D) {}; mutating func update(bufferPointer: UnsafeRawBufferPointer) {}; func finalize() -> Digest { no() } }
struct SymmetricKey: ContiguousBytes, Sendable, Equatable { struct Size { static let bits256 = Size(), bits128 = Size() }; init(size: Size) {}; init<D: ContiguousBytes>(data: D) {}; func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { no() } }
enum AES { enum GCM { struct Nonce { init() {}; init<D: DataProtocol>(data: D) throws {} }; struct SealedBox { var combined: Data?; init<D: DataProtocol>(combined: D) throws {} }
    static func seal<P: DataProtocol>(_ data: P, using key: SymmetricKey, nonce: Nonce? = nil) throws -> SealedBox { no() }
    static func open(_ box: SealedBox, using key: SymmetricKey) throws -> Data { no() } } }
struct HMAC<H> { init(key: SymmetricKey) {}; mutating func update<D: DataProtocol>(data: D) {}; func finalize() -> Digest { no() }; static func authenticationCode<D: DataProtocol>(for data: D, using key: SymmetricKey) -> Digest { no() } }
struct HKDF<H> { static func deriveKey(inputKeyMaterial: SymmetricKey, salt: Data = Data(), info: Data = Data(), outputByteCount: Int) -> SymmetricKey { no() } }
enum CryptoKitError: Error { case authenticationFailure, incorrectKeySize, incorrectParameterSize }
let kSecClass = "" as NSString, kSecClassGenericPassword = "" as NSString, kSecAttrService = "" as NSString, kSecAttrAccount = "" as NSString, kSecValueData = "" as NSString, kSecReturnData = "" as NSString, kSecMatchLimit = "" as NSString, kSecMatchLimitOne = "" as NSString, kSecAttrAccessible = "" as NSString, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly = "" as NSString, kSecAttrAccessibleWhenUnlockedThisDeviceOnly = "" as NSString, kSecAttrAccessibleAfterFirstUnlock = "" as NSString, kSecAttrSynchronizable = "" as NSString, kSecReturnAttributes = "" as NSString, kSecAttrSynchronizableAny = "" as NSString, kSecMatchLimitAll = "" as NSString
typealias OSStatus = Int32
let errSecSuccess: OSStatus = 0, errSecItemNotFound: OSStatus = 1, errSecDuplicateItem: OSStatus = 2, errSecInteractionNotAllowed: OSStatus = 3
@discardableResult func SecItemCopyMatching(_ q: CFDictionary, _ r: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus { 0 }
@discardableResult func SecItemAdd(_ q: CFDictionary, _ r: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus { 0 }
@discardableResult func SecItemDelete(_ q: CFDictionary) -> OSStatus { 0 }
@discardableResult func SecItemUpdate(_ q: CFDictionary, _ r: CFDictionary) -> OSStatus { 0 }
final class SecRandom {}
let kSecRandomDefault: SecRandom? = nil
@discardableResult func SecRandomCopyBytes(_ r: SecRandom?, _ n: Int, _ p: UnsafeMutableRawPointer) -> Int32 { 0 }

// MARK: Kinds of files

struct UTType: Hashable, Codable, Sendable {
    init?(_ name: String) {}
    init?(filenameExtension: String, conformingTo: UTType = .data) {}
    init?(mimeType: String) {}
    init(exportedAs: String, conformingTo: UTType? = nil) {}
    init(importedAs: String, conformingTo: UTType? = nil) {}
    private init(own: Int) {}
    var identifier: String { no() }
    var preferredFilenameExtension: String? { nil }
    var preferredMIMEType: String? { nil }
    var localizedDescription: String? { nil }
    func conforms(to type: UTType) -> Bool { no() }
    static let data = UTType(own: 0), pdf = UTType(own: 0), image = UTType(own: 0), png = UTType(own: 0), jpeg = UTType(own: 0), heic = UTType(own: 0), fileURL = UTType(own: 0), url = UTType(own: 0), text = UTType(own: 0), plainText = UTType(own: 0), item = UTType(own: 0), zip = UTType(own: 0), movie = UTType(own: 0), audio = UTType(own: 0), folder = UTType(own: 0), presentation = UTType(own: 0), html = UTType(own: 0), rtf = UTType(own: 0), json = UTType(own: 0), content = UTType(own: 0), utf8PlainText = UTType(own: 0), sourceCode = UTType(own: 0), gif = UTType(own: 0), tiff = UTType(own: 0), webP = UTType(own: 0), svg = UTType(own: 0), bmp = UTType(own: 0), spreadsheet = UTType(own: 0), archive = UTType(own: 0), directory = UTType(own: 0), commaSeparatedText = UTType(own: 0), package = UTType(own: 0)
}
let COMPRESSION_ZLIB = compression_algorithm(rawValue: 1), COMPRESSION_LZFSE = compression_algorithm(rawValue: 2)
struct compression_algorithm { init(rawValue: Int) {} }
func compression_decode_buffer(_ a: UnsafeMutablePointer<UInt8>, _ b: Int, _ c: UnsafePointer<UInt8>, _ d: Int, _ e: UnsafeMutableRawPointer?, _ f: compression_algorithm) -> Int { 0 }
func compression_encode_buffer(_ a: UnsafeMutablePointer<UInt8>, _ b: Int, _ c: UnsafePointer<UInt8>, _ d: Int, _ e: UnsafeMutableRawPointer?, _ f: compression_algorithm) -> Int { 0 }

extension URL { static var documentsDirectory: URL { no() }; static var applicationSupportDirectory: URL { no() }; static var cachesDirectory: URL { no() }; static var homeDirectory: URL { no() }; static var libraryDirectory: URL { no() } }
extension URLRequest { var allowsExpensiveNetworkAccess: Bool { get { no() } set {} }; var allowsConstrainedNetworkAccess: Bool { get { no() } set {} } }
extension ProcessInfo { enum ThermalState: Int, Sendable { case nominal, fair, serious, critical }; var thermalState: ThermalState { no() }; var isLowPowerModeEnabled: Bool { no() } }
extension NotificationCenter { func addObserver(_ o: Any, selector: Selector, name: Notification.Name?, object: Any?) {} }
extension URLSession {
    struct AsyncBytes: AsyncSequence, Sendable { typealias Element = UInt8; struct AsyncIterator: AsyncIteratorProtocol { mutating func next() async throws -> UInt8? { nil } }; func makeAsyncIterator() -> AsyncIterator { no() }; var lines: AsyncLines { no() } }
    struct AsyncLines: AsyncSequence, Sendable { typealias Element = String; struct AsyncIterator: AsyncIteratorProtocol { mutating func next() async throws -> String? { nil } }; func makeAsyncIterator() -> AsyncIterator { no() } }
    func bytes(for: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (AsyncBytes, URLResponse) { no() }
    func bytes(from: URL, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (AsyncBytes, URLResponse) { no() }
    func download(resumeFrom: Data, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (URL, URLResponse) { no() }
    func download(for: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (URL, URLResponse) { no() }
}
extension URLResourceKey { static let volumeAvailableCapacityForImportantUsageKey = Self(rawValue: "") }
extension URLResourceValues { var volumeAvailableCapacityForImportantUsage: Int64? { nil } }
extension URLError { enum NetworkUnavailableReason: Int { case cellular, expensive, constrained }; var networkUnavailableReason: NetworkUnavailableReason? { nil }; var downloadTaskResumeData: Data? { nil } }
extension NSData { enum CompressionAlgorithm: Int { case lzfse, lz4, lzma, zlib }; func decompressed(using: CompressionAlgorithm) throws -> NSData { no() }; func compressed(using: CompressionAlgorithm) throws -> NSData { no() } }
extension CFStringEncodings { static var windowsGreek: Self { no() }; static var windowsArabic: Self { no() }; static var windowsLatin2: Self { no() }; static var macVT100: Self { no() } }
struct _LengthStyle { enum Width { case abbreviated, narrow, wide }; enum Usage { case asProvided, general, person, road } ; static func measurement(width: Width, usage: Usage = .general, numberFormatStyle: FloatingPointFormatStyle<Double>? = nil) -> Self { no() } }
extension Measurement where UnitType == UnitLength { func formatted(_ s: _LengthStyle) -> String { no() } }
extension Notification.Name { static let NSUndoManagerDidCloseUndoGroup = Self("") }
func autoreleasepool<T>(invoking body: () throws -> T) rethrows -> T { try body() }
extension Notification.Name { static let NSUndoManagerDidUndoChange = Self(""), NSUndoManagerDidRedoChange = Self("") }
enum FilterOperation { case compress, decompress }
final class InputFilter<D: DataProtocol> { init(_ o: FilterOperation, using: Algorithm, bufferCapacity: Int = 65536, readingFrom: @escaping (Int) throws -> D?) throws {}; func readData(ofLength: Int) throws -> Data? { nil } }
struct Algorithm { static let zlib = Self(), lzfse = Self(), lz4 = Self(), lzma = Self() }

public let NSURLErrorNetworkUnavailableReasonKey = "NSURLErrorNetworkUnavailableReasonKey"
