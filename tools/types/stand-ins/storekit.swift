// What the app asks of StoreKit: written down by hand from Apple's documentation, so that the types can be checked without a Mac.
import Foundation



enum VerificationResult<SignedType> {
    case unverified(SignedType, VerificationError)
    case verified(SignedType)
    enum VerificationError: Error { case invalidSignature, revokedCertificate, invalidCertificateChain }
    var payloadValue: SignedType { get throws { fatalError() } }
    var unsafePayloadValue: SignedType { fatalError() }
}
extension VerificationResult: Sendable where SignedType: Sendable {}
extension VerificationResult where SignedType == StoreTransaction { var jwsRepresentation: String { fatalError() } }
extension VerificationResult where SignedType == AppTransaction { var jwsRepresentation: String { fatalError() } }

/// StoreKit's `Transaction`. SwiftUI has one of the same name, for movements: `prepare.py` tells them apart as Swift does.
struct StoreTransaction: Sendable, Identifiable {
    struct Transactions: AsyncSequence, Sendable {
        typealias Element = VerificationResult<StoreTransaction>
        struct AsyncIterator: AsyncIteratorProtocol { mutating func next() async -> Element? { fatalError() } }
        func makeAsyncIterator() -> AsyncIterator { fatalError() }
    }
    static var updates: Transactions { fatalError() }
    static var currentEntitlements: Transactions { fatalError() }
    static var all: Transactions { fatalError() }
    static var unfinished: Transactions { fatalError() }
    var id: UInt64 { fatalError() }
    var productID: String { fatalError() }
    var revocationDate: Date? { fatalError() }
    var expirationDate: Date? { fatalError() }
    var purchaseDate: Date { fatalError() }
    func finish() async { fatalError() }
}

struct AppTransaction: Sendable {
    static var shared: VerificationResult<AppTransaction> { get async throws { fatalError() } }
    static func refresh() async throws -> VerificationResult<AppTransaction> { fatalError() }
    var environment: AppStore.Environment { fatalError() }
    var originalAppVersion: String { fatalError() }
}

enum AppStore {
    struct Environment: RawRepresentable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
        static let production = Environment(rawValue: "Production"), sandbox = Environment(rawValue: "Sandbox"), xcode = Environment(rawValue: "Xcode")
    }
    static func sync() async throws { fatalError() }
    static var canMakePayments: Bool { fatalError() }
}

enum StoreKitError: Error { case unknown, userCancelled, networkError(URLError), systemError(any Error), notAvailableInStorefront, notEntitled, unsupported }

struct Product: Identifiable, Hashable, Sendable {
    static func products<Identifiers: Collection>(for identifiers: Identifiers) async throws -> [Product] where Identifiers.Element == String { fatalError() }
    let id: String
    let displayName: String
    let description: String
    let price: Decimal
    let displayPrice: String
    var priceFormatStyle: Decimal.FormatStyle.Currency { fatalError() }
    var subscription: SubscriptionInfo? { fatalError() }

    struct SubscriptionPeriod: Hashable, Sendable {
        enum Unit: Hashable, Sendable { case day, week, month, year }
        let unit: Unit
        let value: Int
    }
    struct SubscriptionOffer: Hashable, Sendable {
        struct PaymentMode: RawRepresentable, Hashable, Sendable {
            let rawValue: String
            init(rawValue: String) { self.rawValue = rawValue }
            static let freeTrial = PaymentMode(rawValue: "FreeTrial"), payAsYouGo = PaymentMode(rawValue: "PayAsYouGo"), payUpFront = PaymentMode(rawValue: "PayUpFront")
        }
        let period: SubscriptionPeriod
        let periodCount: Int
        let paymentMode: PaymentMode
        let price: Decimal
        let displayPrice: String
    }
    struct SubscriptionInfo: Hashable, Sendable {
        let introductoryOffer: SubscriptionOffer?
        let subscriptionPeriod: SubscriptionPeriod
        let subscriptionGroupID: String
        var isEligibleForIntroOffer: Bool { get async { fatalError() } }
    }
    enum PurchaseResult: Sendable { case success(VerificationResult<StoreTransaction>), userCancelled, pending }
    struct PurchaseOption: Hashable, Sendable {}
}

@MainActor struct PurchaseAction {
    func callAsFunction(_ product: Product, options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult { fatalError() }
}
extension EnvironmentValues { @MainActor var purchase: PurchaseAction { fatalError() } }
extension View {
    @MainActor func manageSubscriptionsSheet(isPresented: Binding<Bool>) -> some View { self }
}
