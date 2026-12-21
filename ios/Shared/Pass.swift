import Foundation

/// What Lisan sells. The raw values are the product IDs in App Store Connect and in worker/src/passes.js.
enum Plan: String, CaseIterable, Identifiable {
    case monthly = "site.mamar.lisan.monthly"
    case weekly = "site.mamar.lisan.weekly"
    case threeDays = "site.mamar.lisan.pass3d"

    var id: String { rawValue }
    var renews: Bool { self != .threeDays }

    var title: String {
        switch self {
        case .monthly: return "Monthly"
        case .weekly: return "Weekly"
        case .threeDays: return "3-Day Pass"
        }
    }
}

/// A purchase as the keyboard needs it: Apple's signed proof, and what the server last said about it.
struct Pass: Codable, Equatable {
    /// The transaction signed by Apple. The server checks it with every translation.
    let signed: String
    let product: String
    var endsAt: Date
    /// Share of the AI allowance used, 0 to 1.
    var used: Double = 0
    var checkedAt: Date?

    var plan: Plan? { Plan(rawValue: product) }
    var renews: Bool { plan?.renews ?? false }

    /// A subscription can renew without this iPhone knowing yet, so it only counts as over once the server agrees.
    func isOver(at now: Date = .now) -> Bool {
        guard now >= endsAt else { return false }
        return !renews || (checkedAt.map { $0 >= endsAt } ?? false)
    }

    /// Daily allowances start again at midnight in Saudi Arabia; the 3-Day Pass has one allowance for all three days.
    func used(at now: Date = .now) -> Double {
        guard renews else { return used }
        guard let checkedAt, Self.saudi.isDate(checkedAt, inSameDayAs: now) else { return 0 }
        return used
    }

    private static let saudi: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .gmt
        return c
    }()
}

/// The current pass, shared between the app (which sells it) and the keyboard (which uses it).
@MainActor
final class PassStore: ObservableObject {
    static let shared = PassStore()
    private static let key = "pass"

    @Published private(set) var pass: Pass?

    init() { reload() }

    var isUnlocked: Bool { pass.map { !$0.isOver() } ?? false }

    func reload() {
        let saved = AppGroup.defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Pass.self, from: $0) }
        if saved != pass { pass = saved }
    }

    /// Takes over the pass StoreKit found, keeping what the server said about it earlier.
    func adopt(_ new: Pass?) {
        var new = new
        if let old = pass, old.signed == new?.signed {
            new?.used = old.used
            new?.checkedAt = old.checkedAt
            new?.endsAt = old.endsAt
        }
        save(new)
    }

    /// The server's answer about the pass that was sent with `signed`.
    func report(for signed: String, endsAt: Date, used: Double) {
        guard var current = pass, current.signed == signed else { return }
        current.endsAt = endsAt
        current.used = used
        current.checkedAt = .now
        save(current)
    }

    private func save(_ new: Pass?) {
        guard new != pass else { return }
        pass = new
        AppGroup.defaults.set(new.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key)
    }
}
