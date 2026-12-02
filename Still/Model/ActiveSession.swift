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
    /// Emergency end delay in force for this session (snapshotted at start).
    var emergencyEndDelay: TimeInterval?
    /// Set when an emergency end was requested; the session ends at this time.
    var emergencyEndAt: Date?

    var effectiveEmergencyEndDelay: TimeInterval { emergencyEndDelay ?? EmergencyEnd.defaultDelay }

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
    var endedByEmergency: Bool?
}

/// The lost-card fallback: a cooling-off delay after which focus ends on its own.
enum EmergencyEnd {
    static let storageKey = "emergencyEndDelayHours"
    static let defaultHours = 24
    static var defaultDelay: TimeInterval { TimeInterval(defaultHours * 3600) }

    /// Values the Settings stepper moves through, 1 hour to 7 days.
    static let hourSteps = [1, 2, 3, 4, 6, 8, 12, 18, 24, 36, 48, 72, 96, 120, 144, 168]

    static func configuredHours(_ defaults: UserDefaults = .standard) -> Int {
        let stored = defaults.integer(forKey: storageKey)
        guard stored > 0 else { return defaultHours }
        return min(hourSteps.last!, max(hourSteps.first!, stored))
    }

    static func configuredDelay(_ defaults: UserDefaults = .standard) -> TimeInterval {
        TimeInterval(configuredHours(defaults) * 3600)
    }

    static func stepUp(from hours: Int) -> Int {
        hourSteps.first(where: { $0 > hours }) ?? hourSteps.last!
    }

    static func stepDown(from hours: Int) -> Int {
        hourSteps.last(where: { $0 < hours }) ?? hourSteps.first!
    }

    /// The session ends after the delay, but never before its minimum time.
    static func endDate(for session: ActiveSession, requestedAt now: Date) -> Date {
        max(now.addingTimeInterval(session.effectiveEmergencyEndDelay), session.eligibleAt)
    }
}
