import StoreKit
import SwiftUI

/// Who pays for what runs on our servers. Apple takes the money and remembers who has paid: there is no account of ours
/// at that moment, and it comes after it, with one more tap.
@MainActor @Observable
final class Subscription {
    static let shared = Subscription()

    /// Nothing is sold yet: until then everybody gets in by signing in, and never sees the page. Before this becomes
    /// `true`, both subscriptions have to exist at Apple, and the cloud has to ask who pays.
    private static let open = false
    static var made: String?
    static var sold: Bool { get { open || shared.trying } set { shared.trying = newValue } }
    /// As if it were sold already, on this device alone: see `Trying`, or `-subscription YES` at the start of the app.
    var trying = UserDefaults.standard.bool(forKey: "subscription") {
        didSet {
            UserDefaults.standard.set(trying, forKey: "subscription")
            begin()
        }
    }
    /// In TestFlight, where everything is paid with play money, as long as nothing is sold. Apple isn't asked whether this
    /// is TestFlight, because it doesn't always answer there.
    static var tryable: Bool { !Edition.store && !open }
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    enum Term: String, CaseIterable, Identifiable {
        case year = "openwrite.cloud.year", month = "openwrite.cloud.month"
        var id: String { rawValue }
    }

    /// One of the two, with what Apple says it costs where the user lives.
    struct Offer: Identifiable {
        let term: Term
        let price: String
        /// What a year costs for each month.
        var monthly: String?
        /// How long it costs nothing at first, such as "7 days". Nothing if Apple has no such offer, or it was used already.
        var free: String?
        var product: Product?
        var id: Term { term }
    }

    /// Empty until Apple has answered.
    var offers: [Offer] = []
    var paid = false
    /// Apple's signed word that somebody has paid, for our cloud.
    var proof: String?
    private(set) var busy = false
    var trouble: String?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var looked = false
    @ObservationIgnored private var waited = false

    /// The last thing Apple has signed, and until when it counts. Apple's list of what somebody has can be empty for a
    /// while right after paying, or until the iPad is started anew.
    private struct Kept: Codable {
        let id: UInt64
        let proof: String
        let until: Date
    }
    @ObservationIgnored private var kept: Kept? = UserDefaults.standard.data(forKey: "subscription.kept").flatMap { try? JSONDecoder().decode(Kept.self, from: $0) } {
        didSet { UserDefaults.standard.set(kept.flatMap { try? JSONEncoder().encode($0) }, forKey: "subscription.kept") }
    }

    private func keep(_ deal: StoreKit.Transaction, _ proof: String) {
        guard let until = deal.expirationDate, deal.revocationDate == nil else { return }
        kept = Kept(id: deal.id, proof: proof, until: until)
    }

    /// Somebody wants what only subscribers get.
    var missing: Bool { Self.sold && !paid }
    /// Before our cloud or connecting Claude: the page has to come first. Who is signed in may have paid from another Apple
    /// Account, and the cloud knows it.
    var asks: Bool { missing && (Account.shared.pass == nil || Vault.shared.unpaid) }
    /// Paid, but not signed in: nothing is saved in the cloud yet.
    var waits: Bool { Self.sold && paid && Account.shared.pass == nil }

    func begin() {
        guard Self.sold, listening == nil else { return }
        listening = Task {
            await look()
            // Renewed, ended, or bought on another device.
            for await change in Transaction.updates {
                if case .verified(let one) = change {
                    await one.finish()
                    // The money was given back.
                    if one.revocationDate != nil, one.id == kept?.id { kept = nil }
                }
                await look()
            }
        }
    }

    func look() async {
        var found: String?
        found = Self.made
        if CommandLine.arguments.contains("vault") { (paid, looked) = (found != nil, true); let new = found != nil && found != proof; proof = found; if new { Vault.shared.sync() }; return }
        for await one in Transaction.currentEntitlements {
            guard case .verified(let deal) = one, Term(rawValue: deal.productID) != nil, deal.revocationDate == nil else { continue }
            found = one.jwsRepresentation
            keep(deal, one.jwsRepresentation)
        }
        if found == nil, let kept, kept.until > .now { found = kept.proof }
        let new = found != nil && found != proof
        (paid, proof, looked) = (found != nil, found, true)
        // The cloud hears of it at once.
        if new { Vault.shared.sync() }
    }

    /// What Apple has signed, for the cloud. Nothing if nobody has paid here.
    func word() async -> String? {
        // It stands before everything that is saved in the cloud, so it never holds that up for long. What Apple says later
        // goes there by itself.
        if Self.sold, !looked, !waited {
            begin()
            for _ in 0..<30 where !looked { try? await Task.sleep(for: .seconds(0.1)) }
            waited = true
        }
        return proof ?? kept.flatMap { Self.sold && $0.until > .now ? $0.proof : nil }
    }

    func load() async {
        guard offers.isEmpty else { return }
        trouble = nil
        var products: [Product] = [], why = "Apple doesn't know the subscriptions yet."
        do { products = try await Product.products(for: Term.allCases.map(\.rawValue)) } catch { why = "\(error)" }
        var all: [Offer] = []
        for term in Term.allCases {
            guard let one = products.first(where: { $0.id == term.rawValue }) else { continue }
            all.append(Offer(term: term, price: one.displayPrice, monthly: term == .year ? (one.price / 12).formatted(one.priceFormatStyle) : nil, free: await free(one), product: one))
        }
        offers = all
        if offers.isEmpty { fail(String(localized: "The App Store doesn’t answer. Try again later."), why) }
    }

    /// Who tries it sees the exact reason as well: it says whether Apple or the connection is at fault.
    private func fail(_ words: String, _ why: String) {
        trouble = Self.tryable ? "\(words)\n\(why.prefix(300))" : words
    }

    private func free(_ product: Product) async -> String? {
        guard let plan = product.subscription, let first = plan.introductoryOffer, first.paymentMode == .freeTrial, await plan.isEligibleForIntroOffer else { return nil }
        let count = first.period.value * first.periodCount
        let time = switch first.period.unit {
        case .day: DateComponents(day: count)
        case .week: DateComponents(day: count * 7)
        case .month: DateComponents(month: count)
        case .year: DateComponents(year: count)
        @unknown default: DateComponents(day: count)
        }
        return DateComponentsFormatter.localizedString(from: time, unitsStyle: .full)
    }

    func buy(_ offer: Offer, _ purchase: PurchaseAction) async {
        guard let product = offer.product, !busy else { return }
        (busy, trouble) = (true, nil)
        defer { busy = false }
        do {
            switch try await purchase(product) {
            case .success(let one):
                guard case .verified(let deal) = one else { return trouble = String(localized: "This didn’t work. Try again.") }
                keep(deal, one.jwsRepresentation)
                await deal.finish()
                await look()
            case .pending: trouble = String(localized: "Somebody has to approve this first. After that it goes on here by itself.")
            case .userCancelled: break
            @unknown default: break
            }
        } catch StoreKitError.userCancelled {} catch { fail(error.localizedDescription, "\(error)") }
    }

    /// Bought before, on another device or before the app was deleted.
    func restore() async {
        guard !busy else { return }
        (busy, trouble) = (true, nil)
        defer { busy = false }
        await look()
        guard !paid else { return }
        do {
            // Asks for the password of the Apple Account.
            try await AppStore.sync()
            await look()
            if !paid { trouble = String(localized: "This Apple Account has no subscription to Open Write.") }
        } catch StoreKitError.userCancelled {} catch { fail(error.localizedDescription, "\(error)") }
    }
}

/// Comes in place of the sign-in when somebody wants our cloud or wants to connect Claude: what it is good for, what
/// it costs, and after paying the one tap that is still missing.
struct SubscriptionPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    @Environment(\.verticalSizeClass) private var height
    @State private var term = Subscription.Term.year
    /// Paid already, and here only to get in.
    @State private var returning = false
    private var subscription: Subscription { .shared }
    private var account: Account { .shared }
    /// An iPhone on its side has no room for a part that stays.
    private var low: Bool { height == .compact }
    private var entering: Bool { subscription.paid || returning }

    var body: some View {
        Group {
            if entering { enter.transition(.opacity) } else { offer.transition(.opacity) }
        }
        .animation(.smooth(duration: 0.4), value: entering)
        .background { Color.welcome.ignoresSafeArea() }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
                    .frame(width: 32, height: 32).background(.primary.opacity(0.07), in: Circle())
                    .padding(6).contentShape(Rectangle())
            }
            .buttonStyle(Springy())
            .accessibilityLabel("Close").accessibilityIdentifier("subscription-close")
            .padding(10)
        }
        .presentationSizing(.page)
        .task { await subscription.load() }
        // Signing in chooses the cloud by itself.
        .onChange(of: account.pass?.account) { if account.pass != nil { dismiss() } }
        .onChange(of: subscription.paid) { if subscription.paid, account.pass != nil { dismiss() } }
        .onDisappear { subscription.trouble = nil }
    }

    // MARK: The offer

    private var offer: some View {
        ScrollView {
            VStack(spacing: Phone.here ? 18 : 26) {
                Solved().padding(.top, Phone.here ? 42 : 50)
                VStack(spacing: 8) {
                    Text("Your notebooks in your own AI").font((Phone.here ? Font.title : .largeTitle).bold()).accessibilityAddTraits(.isHeader)
                    Text("Connect the Claude you already talk to. It runs on your own plan, without an API key.").font(Phone.here ? .subheadline : .body).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Phone.here ? 12 : 16) {
                    row("text.bubble", "From every chat", "Ask about any page, on your phone or computer, even while Open Write is closed.")
                    row("sparkles", "It does the work too", "Write “check” and it points at the mistake. It also makes, sorts and types up notebooks.")
                    row("cloud", "Saved in the Open Write cloud", "On your iPad and iPhone, also after a reinstall. Up to 5 GB.")
                }
                .frame(maxWidth: 460, alignment: .leading)
                if low { buy }
            }
            .padding(.horizontal, 26).padding(.bottom, 16)
            .frame(maxWidth: 540).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !low {
                buy.padding(.horizontal, 26).padding(.top, 14).padding(.bottom, Phone.here ? 6 : 24)
                    .frame(maxWidth: 540).frame(maxWidth: .infinity)
                    .background { LinearGradient(stops: [.init(color: .welcome.opacity(0), location: 0), .init(color: .welcome, location: 0.06)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
            }
        }
    }

    private func row(_ sign: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: sign).font(.system(size: 21, weight: .medium)).frame(width: 32, height: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(Phone.here ? .footnote : .subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var buy: some View {
        let chosen = subscription.offers.first { $0.term == term } ?? subscription.offers.first
        VStack(spacing: 12) {
            if subscription.offers.isEmpty, subscription.trouble == nil { ProgressView().frame(height: 84) }
            HStack(spacing: 12) { ForEach(subscription.offers) { plan($0, on: $0.term == chosen?.term) } }
                .fixedSize(horizontal: false, vertical: true)
            if let trouble = subscription.trouble { Text(trouble).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }
            Button {
                Task { if let chosen { await subscription.buy(chosen, purchase) } else { await subscription.load() } }
            } label: {
                Group { if chosen == nil, subscription.trouble != nil { Text("Try again") } else if chosen?.free != nil { Text("Try for free") } else { Text("Subscribe") } }
                    .font(.title3.weight(.semibold)).foregroundStyle(Color.welcome).opacity(subscription.busy ? 0 : 1)
                    .overlay { if subscription.busy { ProgressView().tint(Color.welcome) } }
                    .frame(maxWidth: .infinity).frame(minHeight: 54)
                    .background(.primary, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(Springy(lift: 1.02))
            .disabled(subscription.busy || chosen == nil && subscription.trouble == nil)
            .accessibilityIdentifier("subscription-buy")
            if let chosen {
                // What is paid, how often, and how it ends has to stand beside the button.
                Group {
                    if let free = chosen.free {
                        if chosen.term == .year { Text("Open Write cloud: \(free) free, then \(chosen.price) every year until you cancel. You can cancel at any time in your Apple Account.") }
                        else { Text("Open Write cloud: \(free) free, then \(chosen.price) every month until you cancel. You can cancel at any time in your Apple Account.") }
                    } else if chosen.term == .year { Text("Open Write cloud, \(chosen.price) every year until you cancel. You can cancel at any time in your Apple Account.") }
                    else { Text("Open Write cloud, \(chosen.price) every month until you cancel. You can cancel at any time in your Apple Account.") }
                }
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) { links }.font(.footnote.weight(.medium))
                HStack(spacing: 12) { links }.font(.caption2.weight(.medium))
                VStack(spacing: 8) { links }.font(.footnote.weight(.medium))
            }
            .foregroundStyle(.primary)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder private var links: some View {
        Button("Already subscribed?") { returning = true }.buttonStyle(.plain).accessibilityIdentifier("subscription-returning")
        Link("Terms", destination: Subscription.terms)
        Link("Privacy", destination: SettingsView.privacy)
    }

    private func plan(_ offer: Subscription.Offer, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { withAnimation(.smooth(duration: 0.2)) { term = offer.term } } label: {
            VStack(alignment: .leading, spacing: 2) {
                Group { if offer.term == .year { Text("Yearly") } else { Text("Monthly") } }.font(.subheadline).foregroundStyle(.secondary)
                Text(verbatim: offer.price).font(.title2.bold())
                // Smaller than what is really paid: Apple wants it that way.
                if let free = offer.free { Text("\(free) free").font(.caption).foregroundStyle(.secondary) } else if let monthly = offer.monthly { Text("\(monthly) a month").font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(uiColor: .systemBackground).opacity(on ? 1 : 0.5), in: shape)
            .overlay { shape.strokeBorder(.primary, lineWidth: on ? 2 : 0) }
            .contentShape(shape)
        }
        .buttonStyle(Springy(depth: 0.97, lift: 1.02))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: The way in

    private var enter: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image("Own").resizable().scaledToFit().frame(width: 92, height: 92).accessibilityHidden(true)
                Group { if subscription.paid { Text("Thank you!") } else { Text("Already subscribed?") } }
                    .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Group {
                    if subscription.paid { Text("One more tap, and your notebooks are saved in the Open Write cloud. Then you connect Claude.") }
                    else { Text("Sign in the way you did before. If you paid on this Apple Account and never signed in, restore your purchase.") }
                }
                .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32).padding(.top, 60).padding(.bottom, 16)
            .frame(maxWidth: 460).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 14) {
                Doors()
                if let trouble = account.trouble ?? subscription.trouble { Text(trouble).foregroundStyle(.red) }
                if subscription.paid {
                    Text("We ask for no name and no email address. If you do this later, your subscription isn’t lost.").foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 28) {
                        Button("Restore purchase") { Task { await subscription.restore() } }.disabled(subscription.busy)
                        Button("Back") {
                            subscription.trouble = nil
                            returning = false
                        }
                    }
                    .buttonStyle(.plain).font(.subheadline.weight(.medium))
                }
            }
            .font(.footnote).multilineTextAlignment(.center)
            .padding(.horizontal, 26).padding(.bottom, Phone.here ? 14 : 36)
            .frame(maxWidth: 460).frame(maxWidth: .infinity)
        }
    }
}

/// In the settings, only in TestFlight and only until it is sold: the whole way, paid with play money. Nobody else sees
/// it, so it is in English.
struct Trying: View {
    @State private var page = false
    private var subscription: Subscription { .shared }

    var body: some View {
        if Subscription.tryable {
            Section {
                Button { start() } label: { Text(verbatim: "Try the subscription (no real money)") }
                    .disabled(subscription.trying && subscription.paid && Account.shared.pass != nil)
                    .sheet(isPresented: $page) { if !subscription.paid { subscription.trying = false } } content: { SubscriptionPage() }
                if subscription.trying {
                    LabeledContent { Text(verbatim: subscription.paid ? "Active" : "None") } label: { Text(verbatim: "Subscription") }
                    Button { subscription.trying = false } label: { Text(verbatim: "End the try") }
                }
            }
        }
    }

    private func start() {
        subscription.trying = true
        page = true
    }
}

/// A solution with a wrong sign in it, and what Claude says to it. The paper stays white at night too.
private struct Solved: View {
    private static let dark = Color(white: 0.07)

    var body: some View {
        Image("Solved").resizable().aspectRatio(560 / 184, contentMode: .fit)
            .background(.white).clipShape(.rect(cornerRadius: 16))
            .shadow(color: .black.opacity(0.12), radius: 13, y: 7)
            .overlay {
                GeometryReader { room in
                    Text("This is a minus.").font(.system(size: Phone.here ? 13 : 14.5, weight: .semibold))
                        .foregroundStyle(Color(uiColor: Remark.Kind.mistake.color)).fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.white, in: .rect(cornerRadius: 11))
                        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Color(uiColor: Remark.Kind.mistake.color).opacity(0.75), lineWidth: 1.3) }
                        // Right below the marked place in the picture.
                        .position(x: room.size.width * 0.66, y: room.size.height + 2)
                }
            }
            .overlay(alignment: .topTrailing) {
                said("check").background(Self.dark, in: UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 17, bottomTrailingRadius: 5, topTrailingRadius: 17))
                    // Not under the button that closes the page.
                    .offset(x: Phone.here ? -30 : 8, y: -18)
            }
            .overlay(alignment: .bottomLeading) {
                said("Sort my notes").background(Self.dark, in: UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 5, bottomTrailingRadius: 17, topTrailingRadius: 17))
                    .offset(x: -8, y: 15)
            }
            .frame(maxWidth: Phone.here ? 340 : 410)
            // Formulas are written from left to right everywhere.
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }

    /// What somebody writes in a chat.
    private func said(_ words: LocalizedStringKey) -> some View {
        Text(words).font(.system(size: Phone.here ? 14.5 : 16, weight: .medium)).foregroundStyle(Color(red: 0.969, green: 0.914, blue: 0.863))
            .padding(.horizontal, 15).padding(.vertical, 8)
    }
}
