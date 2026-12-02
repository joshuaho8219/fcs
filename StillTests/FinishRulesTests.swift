import XCTest
@testable import Still

final class FinishRulesTests: XCTestCase {
    private let card = UUID()
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func session(duration: TimeInterval = 0, distance: Double = 0, location: GeoPoint? = nil) -> ActiveSession {
        ActiveSession(id: UUID(), profileID: UUID(), triggerName: "Study", blockMessage: "m",
                      acceptedCardIDs: [card], minimumDuration: duration, minimumDistanceMeters: distance,
                      startedAt: start, eligibleAt: start.addingTimeInterval(duration), startLocation: location)
    }

    private func point(_ lat: Double, _ lon: Double, accuracy: Double = 5) -> GeoPoint {
        GeoPoint(latitude: lat, longitude: lon, horizontalAccuracy: accuracy, timestamp: start)
    }

    func testWrongCard() {
        XCTAssertEqual(FinishRules.evaluateCardAndTime(session: session(), cardID: UUID(), now: start), .wrongCard)
    }

    func testTooEarlyThenEligible() {
        let s = session(duration: 600)
        XCTAssertEqual(FinishRules.evaluateCardAndTime(session: s, cardID: card, now: start.addingTimeInterval(599)),
                       .tooEarly(remaining: 1))
        XCTAssertEqual(FinishRules.evaluateCardAndTime(session: s, cardID: card, now: start.addingTimeInterval(600)), .eligible)
        XCTAssertEqual(FinishRules.evaluateCardAndTime(session: s, cardID: card, now: start.addingTimeInterval(9999)), .eligible)
    }

    func testDistanceRequiresCheck() {
        let s = session(distance: 100, location: point(0, 0))
        XCTAssertEqual(FinishRules.evaluateCardAndTime(session: s, cardID: card, now: start), .needsDistanceCheck)
    }

    func testHaversine() {
        // 0.001° latitude ≈ 111 m.
        let d = FinishRules.haversineDistance(point(0, 0), point(0.001, 0))
        XCTAssertEqual(d, 111.19, accuracy: 0.5)
    }

    func testDistancePassFailUncertain() {
        let origin = point(0, 0, accuracy: 5)
        // ~222 m away, tight accuracy → pass.
        if case .pass = FinishRules.evaluateDistance(start: origin, current: point(0.002, 0), required: 100) {} else { XCTFail("expected pass") }
        // ~11 m away → too close.
        if case .tooClose = FinishRules.evaluateDistance(start: origin, current: point(0.0001, 0), required: 100) {} else { XCTFail("expected tooClose") }
        // ~111 m with ±40 m → uncertain.
        if case .uncertain(_, _, _, .withinMargin) = FinishRules.evaluateDistance(start: origin, current: point(0.001, 0, accuracy: 40), required: 100) {} else { XCTFail("expected uncertain") }
        // Poor accuracy is never trusted.
        if case .uncertain(_, _, _, .poorAccuracy) = FinishRules.evaluateDistance(start: origin, current: point(1, 0, accuracy: 500), required: 100) {} else { XCTFail("expected poorAccuracy") }
        if case .uncertain(_, _, _, .noReading) = FinishRules.evaluateDistance(start: origin, current: nil, required: 100) {} else { XCTFail("expected noReading") }
        if case .uncertain(_, _, _, .noStartLocation) = FinishRules.evaluateDistance(start: nil, current: origin, required: 100) {} else { XCTFail("expected noStartLocation") }
    }

    func testClockFormatting() {
        XCTAssertEqual(Formatting.clock(0), "00:00")
        XCTAssertEqual(Formatting.clock(65), "01:05")
        XCTAssertEqual(Formatting.clock(3661), "1:01:01")
        XCTAssertEqual(Formatting.countdown(0.2), "00:01")
    }
}
