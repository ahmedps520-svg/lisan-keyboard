import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var passes: PassStore
    @Environment(\.dismiss) private var dismiss
    @State private var choice = Plan.monthly

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Unlock translation").font(.system(.largeTitle, weight: .heavy).width(.expanded))
                        Text("Every message you translate costs us money at the AI company that does the work, so translation has a price. Typing on the keyboard is always free.")
                            .foregroundStyle(Paint.faint)
                    }
                    switch store.shelf {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity, minHeight: 220)
                    case .unavailable:
                        VStack(alignment: .leading, spacing: 14) {
                            Text("The plans couldn't be loaded from the App Store.")
                            WideKey(title: "Try again", colors: .plain) { Task { await store.loadOffers() } }
                        }
                        .frame(minHeight: 220)
                    case .ready(let offers):
                        plans(offers)
                    }
                    fineprint
                }
                .padding(20)
            }
            .background(Paint.body.ignoresSafeArea())
            .foregroundStyle(Paint.ink)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .task { await store.loadOffers() }
        .onChange(of: passes.isUnlocked) { _, unlocked in if unlocked { dismiss() } }
        .alert("App Store", isPresented: .init(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.message ?? "")
        }
    }

    private func plans(_ offers: [Store.Offer]) -> some View {
        VStack(spacing: 10) {
            ForEach(offers) { offer in
                let on = offer.plan == selected(offers)?.plan
                Button { choice = offer.plan } label: {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(offer.plan.title).font(.headline)
                            Text(allowance(offer.plan)).font(.subheadline).opacity(0.75)
                        }
                        Spacer(minLength: 12)
                        Text(offer.priceAndPeriod).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 72)
                }
                .buttonStyle(CapStyle(colors: on ? .signal : .plain, selected: on, depth: 5, radius: 13))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if let offer = selected(offers) {
                WideKey(title: offer.plan.renews ? "Subscribe for \(offer.priceAndPeriod)" : "Get 3 days for \(offer.price)",
                        colors: .dark, busy: store.isBuying) { Task { await store.buy(offer.plan) } }
                    .padding(.top, 10)
                Text(offer.plan.renews
                     ? "Renews automatically at \(offer.priceAndPeriod) until you cancel. Cancel at least a day before it renews, in Settings › your name › Subscriptions."
                     : "One payment. It ends by itself after three days and never renews.")
                    .font(.footnote)
                    .foregroundStyle(Paint.faint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sensoryFeedback(.selection, trigger: choice)
    }

    private func selected(_ offers: [Store.Offer]) -> Store.Offer? { offers.first { $0.plan == choice } ?? offers.first }

    private func allowance(_ plan: Plan) -> String {
        plan == .threeDays ? "A small taste: roughly 60 messages in total" : "Up to about 900 messages every day"
    }

    private var fineprint: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AI translation isn't guaranteed for the whole of your plan. If the AI company stops, changes or runs slowly, Lisan uses Apple's on-device translation where your iPhone supports it.")
            HStack(spacing: 18) {
                Button("Restore purchases") { Task { await store.restore() } }.disabled(store.isBuying)
                Link("Terms", destination: LisanConfig.terms)
                Link("Privacy", destination: LisanConfig.privacy)
            }
            .fontWeight(.medium)
        }
        .font(.footnote)
        .foregroundStyle(Paint.faint)
    }
}

extension CapColors {
    static let dark = CapColors(top: UIColor(light: 0x2E2E31, dark: 0xF7F7F4), bottom: UIColor(light: 0x1F1F22, dark: 0xE6E6E2),
                                side: UIColor(light: 0x050506, dark: 0x8F8F8A), legend: UIColor(light: 0xFFFFFF, dark: 0x17171A))
}
