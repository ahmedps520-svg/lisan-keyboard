import StoreKit
import SwiftUI

/// Sells the plans through the App Store and keeps the shared pass up to date.
@MainActor
final class Store: ObservableObject {
    struct Offer: Identifiable, Equatable {
        let plan: Plan
        let price: String
        var id: Plan { plan }

        /// "69.99 SAR a month"
        var priceAndPeriod: String {
            switch plan {
            case .monthly: return "\(price) a month"
            case .weekly: return "\(price) a week"
            case .threeDays: return "\(price) once"
            }
        }
    }

    enum Shelf: Equatable { case loading, ready([Offer]), unavailable }

    @Published private(set) var shelf = Shelf.loading
    @Published private(set) var isBuying = false
    @Published var message: String?

    private var products: [Plan: Product] = [:]
    private var updates: Task<Void, Never>?

    init() {
        // Renewals, purchases approved by a parent, and purchases made on another device arrive here.
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refreshPass()
            }
        }
    }

    deinit { updates?.cancel() }

    func loadOffers() async {
        #if DEBUG
        if Samples.on {
            shelf = .ready([Offer(plan: .monthly, price: "69.99 SAR"), Offer(plan: .weekly, price: "17.99 SAR"), Offer(plan: .threeDays, price: "3.99 SAR")])
            return
        }
        #endif
        if case .ready = shelf { return }
        shelf = .loading
        let found = (try? await Product.products(for: Plan.allCases.map(\.rawValue))) ?? []
        for product in found { if let plan = Plan(rawValue: product.id) { products[plan] = product } }
        let offers = Plan.allCases.compactMap { plan in products[plan].map { Offer(plan: plan, price: $0.displayPrice) } }
        shelf = offers.isEmpty ? .unavailable : .ready(offers)
    }

    func buy(_ plan: Plan) async {
        guard let product = products[plan], !isBuying else { return }
        isBuying = true
        defer { isBuying = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refreshPass()
            case .success(.unverified):
                message = "Apple couldn't confirm this purchase. You can try Restore Purchases."
            case .pending:
                message = "Waiting for approval. Translation unlocks as soon as the purchase is approved."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "The purchase didn't go through. \(error.localizedDescription)"
        }
    }

    func restore() async {
        isBuying = true
        defer { isBuying = false }
        do {
            try await AppStore.sync()
            await refreshPass()
            if !PassStore.shared.isUnlocked { message = "There's no active plan on this Apple Account." }
        } catch StoreKitError.userCancelled {
        } catch {
            message = "Couldn't reach the App Store. \(error.localizedDescription)"
        }
    }

    /// Finds the best purchase that still counts and hands it to the keyboard.
    func refreshPass() async {
        #if DEBUG
        if Samples.on { return }
        #endif
        var found: [Pass] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil, let plan = Plan(rawValue: t.productID) else { continue }
            let end = plan == .threeDays ? t.purchaseDate + 3 * 86_400 : t.expirationDate
            if let end { found.append(Pass(signed: result.jwsRepresentation, product: t.productID, endsAt: end)) }
        }
        // A subscription beats a pass, because its allowance starts again every day.
        let best = found.filter { !$0.isOver() }.max { ($0.renews ? 1 : 0, $0.endsAt) < ($1.renews ? 1 : 0, $1.endsAt) }
        PassStore.shared.adopt(best)
        if let best { await TranslationService.shared.check(best) }
    }
}
