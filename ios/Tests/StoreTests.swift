import StoreKitTest
import XCTest

/// Buys the plans from Apple's pretend App Store.
@MainActor
final class StoreTests: XCTestCase {
    private var session: SKTestSession!
    private var store: Store!

    override func setUp() async throws {
        let file = try XCTUnwrap(Bundle(for: StoreTests.self).url(forResource: "Plans", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        Samples.stop()
        PassStore.shared.adopt(nil)
        store = Store()
        await store.loadOffers()
    }

    override func tearDown() async throws { session.clearTransactions() }

    private var pass: Pass? { PassStore.shared.pass }

    func testTheShelfShowsAllThreePlans() {
        guard case .ready(let offers) = store.shelf else { return XCTFail("shelf is \(store.shelf)") }
        XCTAssertEqual(offers.map(\.plan), [.monthly, .weekly, .threeDays])
        XCTAssertTrue(offers[0].price.contains("69.99"), offers[0].price)
        XCTAssertTrue(offers[1].price.contains("17.99"), offers[1].price)
        XCTAssertTrue(offers[2].price.contains("3.99"), offers[2].price)
    }

    func testASubscriptionUnlocksAndARefundLocks() async throws {
        await store.buy(.monthly)
        XCTAssertNil(store.message)
        XCTAssertTrue(PassStore.shared.isUnlocked)
        XCTAssertEqual(pass?.plan, .monthly)
        XCTAssertEqual(pass?.signed.split(separator: ".").count, 3, "Apple's signed proof goes to the server")
        let bought = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: bought.identifier)
        for _ in 0..<50 where PassStore.shared.isUnlocked { try await Task.sleep(for: .milliseconds(100)); await store.refreshPass() }
        XCTAssertFalse(PassStore.shared.isUnlocked)
    }

    func testThe3DayPassEndsAfterThreeDaysAndASubscriptionTakesOver() async throws {
        await store.buy(.threeDays)
        XCTAssertEqual(pass?.plan, .threeDays)
        XCTAssertEqual(try XCTUnwrap(pass).endsAt.timeIntervalSinceNow, 3 * 86_400, accuracy: 60)
        await store.buy(.weekly)
        XCTAssertEqual(pass?.plan, .weekly)
    }

    func testAFailedPurchaseSaysSoAndUnlocksNothing() async {
        session.failTransactionsEnabled = true
        await store.buy(.monthly)
        session.failTransactionsEnabled = false
        XCTAssertNotNil(store.message)
        XCTAssertFalse(PassStore.shared.isUnlocked)
    }
}
