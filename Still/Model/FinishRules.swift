import Foundation

/// Pure rule evaluation for finishing a session with a card tap.
enum FinishRules {
    /// Readings worse than this are never trusted, at start or at finish.
    static let maximumUsableAccuracy: Double = 100
    /// Accuracy Still waits for before giving up on a better reading.
    static let targetAccuracy: Double = 30

    enum CardAndTimeResult: Equatable {
        case wrongCard
        case tooEarly(remaining: TimeInterval)
        /// Card and time pass; the distance rule still needs a fresh reading.
        case needsDistanceCheck
        /// Every enabled rule passes.
        case eligible
    }

    static func evaluateCardAndTime(session: ActiveSession, cardID: UUID, now: Date) -> CardAndTimeResult {
        guard session.acceptedCardIDs.contains(cardID) else { return .wrongCard }
        if now < session.eligibleAt {
            return .tooEarly(remaining: session.eligibleAt.timeIntervalSince(now))
        }
        return session.requiresDistance ? .needsDistanceCheck : .eligible
    }

    enum DistanceResult: Equatable {
        case pass(distance: Double)
        /// Confidently closer than required.
        case tooClose(distance: Double, required: Double, margin: Double)
        /// The reading can't settle the question; the user can retry.
        case uncertain(distance: Double?, required: Double, margin: Double?, reason: UncertainReason)
    }

    enum UncertainReason: Equatable {
        case noStartLocation
        case noReading
        case poorAccuracy
        case withinMargin
    }

    /// Compares a finish reading against the session start.
    ///
    /// Both readings carry an accuracy radius. Their combined margin
    /// (root-sum-square) is subtracted before passing and added before failing,
    /// so a pass or fail is only reported when the GPS error can't flip it.
    static func evaluateDistance(start: GeoPoint?, current: GeoPoint?, required: Double) -> DistanceResult {
        guard let start else {
            return .uncertain(distance: nil, required: required, margin: nil, reason: .noStartLocation)
        }
        guard let current else {
            return .uncertain(distance: nil, required: required, margin: nil, reason: .noReading)
        }
        guard isUsable(current) else {
            return .uncertain(distance: nil, required: required, margin: nil, reason: .poorAccuracy)
        }
        let distance = haversineDistance(start, current)
        let margin = (max(0, start.horizontalAccuracy).squared + max(0, current.horizontalAccuracy).squared).squareRoot()
        if distance - margin >= required {
            return .pass(distance: distance)
        }
        if distance + margin < required {
            return .tooClose(distance: distance, required: required, margin: margin)
        }
        return .uncertain(distance: distance, required: required, margin: margin, reason: .withinMargin)
    }

    static func isUsable(_ point: GeoPoint) -> Bool {
        point.horizontalAccuracy >= 0 && point.horizontalAccuracy <= maximumUsableAccuracy
    }

    /// Great-circle distance in meters.
    static func haversineDistance(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let earthRadius = 6_371_000.0
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2).squared + cos(lat1) * cos(lat2) * sin(dLon / 2).squared
        return 2 * earthRadius * asin(min(1, h.squareRoot()))
    }
}

private extension Double {
    var squared: Double { self * self }
}
