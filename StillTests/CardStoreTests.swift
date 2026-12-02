import XCTest
@testable import Still

@MainActor
final class CardStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "StillCardTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testPendingSurvivesRelaunchAndOnlyMatchingIDCompletes() throws {
        let store = CardStore(defaults: defaults)
        let pending = store.beginRegistration(name: "Front door")

        let relaunched = CardStore(defaults: defaults)
        XCTAssertEqual(relaunched.pending, pending, "same link after relaunch")

        XCTAssertNil(relaunched.completeRegistration(id: UUID()))
        XCTAssertNotNil(relaunched.pending)

        let card = try XCTUnwrap(relaunched.completeRegistration(id: pending.id))
        XCTAssertEqual(card.name, "Front door")
        XCTAssertTrue(card.isPrimary)
        XCTAssertNil(relaunched.pending)
        XCTAssertNil(relaunched.completeRegistration(id: pending.id), "duplicate callback is harmless")
        XCTAssertEqual(CardStore(defaults: defaults).cards.count, 1)
    }

    func testSpareIsNotPrimary() throws {
        let store = CardStore(defaults: defaults)
        let first = store.beginRegistration(name: "Front door")
        _ = store.completeRegistration(id: first.id)
        let second = store.beginRegistration(name: "Spare")
        let spare = try XCTUnwrap(store.completeRegistration(id: second.id))
        XCTAssertFalse(spare.isPrimary)
        XCTAssertNotEqual(first.id, second.id)
    }
}
