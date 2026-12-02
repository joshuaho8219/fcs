import Foundation

/// A location reading reduced to what the distance rule needs.
struct GeoPoint: Codable, Equatable, Hashable {
    var latitude: Double
    var longitude: Double
    /// Radius of uncertainty in meters (CoreLocation's `horizontalAccuracy`).
    var horizontalAccuracy: Double
    var timestamp: Date
}

/// Snapshot of the rules in force for one focus session. Taken at start so that
/// editing a profile or adding cards mid-session never changes how it can end.
struct ActiveSession: Codable, Equatable, Identifiable {
    var id: UUID
    var profileID: UUID
    var triggerName: String
    var blockMessage: String
    var acceptedCardIDs: [UUID]
    var minimumDuration: TimeInterval
    var minimumDistanceMeters: Double
    var startedAt: Date
    var eligibleAt: Date
    var startLocation: GeoPoint?

    var requiresDistance: Bool { minimumDistanceMeters > 0 }
    var requiresDuration: Bool { minimumDuration > 0 }

    func remaining(at now: Date) -> TimeInterval { max(0, eligibleAt.timeIntervalSince(now)) }
    func elapsed(at now: Date) -> TimeInterval { max(0, now.timeIntervalSince(startedAt)) }
}

/// Last finished session, kept only for the success message.
struct CompletedSessionSummary: Codable, Equatable {
    var triggerName: String
    var duration: TimeInterval
    var endedAt: Date
}
