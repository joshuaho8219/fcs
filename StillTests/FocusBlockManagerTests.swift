import XCTest
@testable import Still

@MainActor
final class FocusBlockManagerTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private let card = UUID()

    override func setUp() async throws {
        suiteName = "StillTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func profile(minutes: Int = 0) -> FocusProfile {
        FocusProfile(name: "Study", blockMessage: "Stay here", acceptedCardIDs: [card], minimumDurationMinutes: minutes)
    }

    func testIntentReturnsFalseWhenFocusOff() {
        let manager = FocusBlockManager(defaults: defaults)
        XCTAssertFalse(manager.registerShieldRequest(profileFilter: nil))
        XCTAssertFalse(defaults.bool(forKey: FocusBlockManager.Keys.shouldShowBlockedScreen))
    }

    func testActivationPersistsAndSurvivesRelaunch() throws {
        let start = Date(timeIntervalSince1970: 2_000_000)
        let manager = FocusBlockManager(defaults: defaults)
        let session = try XCTUnwrap(manager.activateSession(profile: profile(minutes: 25), acceptedCardIDs: [card], startLocation: nil, now: start))

        XCTAssertTrue(defaults.bool(forKey: FocusBlockManager.Keys.isFocusBlockingActive))
        XCTAssertEqual(defaults.string(forKey: FocusBlockManager.Keys.customBlockMessage), "Stay here")
        XCTAssertEqual(defaults.string(forKey: FocusBlockManager.Keys.activeTriggerName), "Study")
        XCTAssertEqual(defaults.string(forKey: FocusBlockManager.Keys.activeSessionID), session.id.uuidString)
        XCTAssertEqual(defaults.double(forKey: FocusBlockManager.Keys.sessionEligibleAt), start.timeIntervalSince1970 + 1500)

        // A fresh instance (relaunch) recomputes from timestamps.
        let relaunched = FocusBlockManager(defaults: defaults)
        XCTAssertEqual(relaunched.activeSession?.id, session.id)
        XCTAssertEqual(relaunched.activeSession?.remaining(at: start.addingTimeInterval(600)), 900)
    }

    func testRefusesWithoutCards() {
        let manager = FocusBlockManager(defaults: defaults)
        XCTAssertNil(manager.activateSession(profile: profile(), acceptedCardIDs: [], startLocation: nil))
        XCTAssertFalse(manager.isFocusBlockingActive)
    }

    func testDistanceProfileNeedsStartLocation() {
        var p = profile()
        p.minimumDistanceMeters = 100
        let manager = FocusBlockManager(defaults: defaults)
        XCTAssertNil(manager.activateSession(profile: p, acceptedCardIDs: [card], startLocation: nil))
    }

    func testShieldRequestConsumedOnce() throws {
        let manager = FocusBlockManager(defaults: defaults)
        let session = try XCTUnwrap(manager.activateSession(profile: profile(), acceptedCardIDs: [card], startLocation: nil))

        XCTAssertTrue(manager.registerShieldRequest(profileFilter: nil))
        XCTAssertTrue(defaults.bool(forKey: FocusBlockManager.Keys.shouldShowBlockedScreen))

        manager.consumeShieldRequest()
        XCTAssertEqual(manager.presentedShieldSessionID, session.id)
        XCTAssertFalse(defaults.bool(forKey: FocusBlockManager.Keys.shouldShowBlockedScreen))

        // Dismissing keeps focus on; consuming again shows nothing.
        manager.dismissShield()
        manager.consumeShieldRequest()
        XCTAssertNil(manager.presentedShieldSessionID)
        XCTAssertTrue(manager.isFocusBlockingActive)

        // Opening a monitored app again redirects again.
        XCTAssertTrue(manager.registerShieldRequest(profileFilter: nil))
        manager.consumeShieldRequest()
        XCTAssertEqual(manager.presentedShieldSessionID, session.id)
    }

    func testProfileFilter() throws {
        let manager = FocusBlockManager(defaults: defaults)
        let p = profile()
        _ = try XCTUnwrap(manager.activateSession(profile: p, acceptedCardIDs: [card], startLocation: nil))
        XCTAssertFalse(manager.registerShieldRequest(profileFilter: UUID()))
        XCTAssertFalse(defaults.bool(forKey: FocusBlockManager.Keys.shouldShowBlockedScreen))
        XCTAssertTrue(manager.registerShieldRequest(profileFilter: p.id))
    }

    func testStaleRequestIgnored() throws {
        let manager = FocusBlockManager(defaults: defaults)
        _ = try XCTUnwrap(manager.activateSession(profile: profile(), acceptedCardIDs: [card], startLocation: nil))
        let then = Date()
        XCTAssertTrue(manager.registerShieldRequest(profileFilter: nil, now: then))
        manager.consumeShieldRequest(now: then.addingTimeInterval(FocusBlockManager.shieldRequestLifetime + 1))
        XCTAssertNil(manager.presentedShieldSessionID)
    }

    func testEndSessionOnceAndClearsState() throws {
        let manager = FocusBlockManager(defaults: defaults)
        var p = profile()
        p.minimumDistanceMeters = 100
        let location = GeoPoint(latitude: 1, longitude: 2, horizontalAccuracy: 5, timestamp: Date())
        let session = try XCTUnwrap(manager.activateSession(profile: p, acceptedCardIDs: [card], startLocation: location))
        XCTAssertTrue(manager.registerShieldRequest(profileFilter: nil))

        XCTAssertTrue(manager.endSession(id: session.id))
        XCTAssertFalse(manager.endSession(id: session.id), "duplicate callback must be harmless")

        XCTAssertFalse(manager.isFocusBlockingActive)
        XCTAssertFalse(defaults.bool(forKey: FocusBlockManager.Keys.isFocusBlockingActive))
        XCTAssertFalse(defaults.bool(forKey: FocusBlockManager.Keys.shouldShowBlockedScreen))
        XCTAssertNil(defaults.data(forKey: FocusBlockManager.Keys.activeSessionSnapshot), "start location discarded")
        XCTAssertFalse(manager.registerShieldRequest(profileFilter: nil))
    }
}

@MainActor
final class EmergencyEndTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private let card = UUID()
    private let start = Date(timeIntervalSince1970: 3_000_000)

    override func setUp() async throws {
        suiteName = "StillEmergencyTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func startSession(_ manager: FocusBlockManager, minutes: Int = 0, delayHours: Int = 24) throws -> ActiveSession {
        let profile = FocusProfile(name: "Study", acceptedCardIDs: [card], minimumDurationMinutes: minutes)
        return try XCTUnwrap(manager.activateSession(profile: profile, acceptedCardIDs: [card], startLocation: nil,
                                                     emergencyEndDelay: TimeInterval(delayHours * 3600), now: start))
    }

    func testRequestEndsOnlyAfterDelayAndSurvivesRelaunch() throws {
        let manager = FocusBlockManager(defaults: defaults)
        _ = try startSession(manager, delayHours: 6)
        let requestedAt = start.addingTimeInterval(60)
        let endAt = try XCTUnwrap(manager.requestEmergencyEnd(now: requestedAt))
        XCTAssertEqual(endAt, requestedAt.addingTimeInterval(6 * 3600))
        XCTAssertEqual(manager.requestEmergencyEnd(now: requestedAt.addingTimeInterval(100)), endAt, "a second request doesn't restart it")

        let relaunched = FocusBlockManager(defaults: defaults)
        XCTAssertEqual(relaunched.activeSession?.emergencyEndAt, endAt)
        XCTAssertFalse(relaunched.completeEmergencyEndIfDue(now: endAt.addingTimeInterval(-1)))
        XCTAssertTrue(relaunched.isFocusBlockingActive)
        XCTAssertTrue(relaunched.completeEmergencyEndIfDue(now: endAt))
        XCTAssertFalse(relaunched.isFocusBlockingActive)
        XCTAssertEqual(relaunched.lastCompletedSession?.endedByEmergency, true)
        XCTAssertFalse(relaunched.completeEmergencyEndIfDue(now: endAt), "ends once")
    }

    func testNeverBeforeMinimumTime() throws {
        let manager = FocusBlockManager(defaults: defaults)
        let session = try startSession(manager, minutes: 600, delayHours: 1)
        let endAt = try XCTUnwrap(manager.requestEmergencyEnd(now: start))
        XCTAssertEqual(endAt, session.eligibleAt)
    }

    func testCancel() throws {
        let manager = FocusBlockManager(defaults: defaults)
        _ = try startSession(manager)
        let endAt = try XCTUnwrap(manager.requestEmergencyEnd(now: start))
        manager.cancelEmergencyEnd()
        XCTAssertNil(manager.activeSession?.emergencyEndAt)
        XCTAssertFalse(manager.completeEmergencyEndIfDue(now: endAt.addingTimeInterval(1)))
        XCTAssertTrue(manager.isFocusBlockingActive)
    }

    func testDueEmergencyEndStopsRedirect() throws {
        let manager = FocusBlockManager(defaults: defaults)
        _ = try startSession(manager, delayHours: 1)
        let endAt = try XCTUnwrap(manager.requestEmergencyEnd(now: start))
        XCTAssertTrue(manager.registerShieldRequest(profileFilter: nil, now: endAt.addingTimeInterval(-1)))
        XCTAssertFalse(manager.registerShieldRequest(profileFilter: nil, now: endAt))
        XCTAssertFalse(manager.isFocusBlockingActive)
    }

    func testDelaySnapshotIgnoresLaterSettingChange() throws {
        let manager = FocusBlockManager(defaults: defaults)
        _ = try startSession(manager, delayHours: 48)
        defaults.set(1, forKey: EmergencyEnd.storageKey)
        let endAt = try XCTUnwrap(manager.requestEmergencyEnd(now: start))
        XCTAssertEqual(endAt, start.addingTimeInterval(48 * 3600))
    }

    func testStepper() {
        XCTAssertEqual(EmergencyEnd.stepUp(from: 24), 36)
        XCTAssertEqual(EmergencyEnd.stepDown(from: 24), 18)
        XCTAssertEqual(EmergencyEnd.stepUp(from: 168), 168)
        XCTAssertEqual(EmergencyEnd.stepDown(from: 1), 1)
        XCTAssertEqual(EmergencyEnd.configuredHours(defaults), 24)
    }
}
