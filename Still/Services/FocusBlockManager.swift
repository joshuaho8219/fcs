import Foundation
import Observation

/// Source of truth for focus sessions and shield requests.
///
/// Everything lives in `UserDefaults.standard`, which the App Intent shares
/// because it runs inside the main app target. Every transition is written
/// immediately, and every entry point (`CheckFocusBlockIntent`, launch,
/// foreground, card tap) calls `reload()` first so it acts on persisted state.
@MainActor
@Observable
final class FocusBlockManager {
    static let shared = FocusBlockManager()

    enum Keys {
        static let isFocusBlockingActive = "isFocusBlockingActive"
        static let shouldShowBlockedScreen = "shouldShowBlockedScreen"
        static let customBlockMessage = "customBlockMessage"
        static let activeTriggerName = "activeTriggerName"
        static let activeSessionID = "activeSessionID"
        static let sessionStartedAt = "sessionStartedAt"
        static let sessionEligibleAt = "sessionEligibleAt"
        static let activeSessionSnapshot = "activeSessionSnapshot"
        static let shieldRequestSessionID = "shieldRequestSessionID"
        static let shieldRequestedAt = "shieldRequestedAt"
        static let lastCompletedSession = "lastCompletedSession"
    }

    /// A shield request older than this is stale (the Open App step never ran).
    static let shieldRequestLifetime: TimeInterval = 120

    // MARK: Persisted state (mirrored)

    private(set) var isFocusBlockingActive = false
    private(set) var shouldShowBlockedScreen = false
    private(set) var customBlockMessage = ""
    private(set) var activeTriggerName = ""
    private(set) var activeSession: ActiveSession?
    private(set) var lastCompletedSession: CompletedSessionSummary?

    // MARK: In-memory UI state

    /// Session whose blocked screen is on screen. Never persisted: a request is consumed once.
    private(set) var presentedShieldSessionID: UUID?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var shieldRequestSessionID: UUID?
    @ObservationIgnored private var shieldRequestedAt: Date?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    // MARK: Loading

    /// Re-reads every key from storage.
    func reload() {
        let isActive = defaults.bool(forKey: Keys.isFocusBlockingActive)
        shouldShowBlockedScreen = defaults.bool(forKey: Keys.shouldShowBlockedScreen)
        shieldRequestSessionID = defaults.string(forKey: Keys.shieldRequestSessionID).flatMap(UUID.init(uuidString:))
        let requestedAt = defaults.double(forKey: Keys.shieldRequestedAt)
        shieldRequestedAt = requestedAt > 0 ? Date(timeIntervalSince1970: requestedAt) : nil

        if let data = defaults.data(forKey: Keys.lastCompletedSession) {
            lastCompletedSession = try? JSONDecoder().decode(CompletedSessionSummary.self, from: data)
        } else {
            lastCompletedSession = nil
        }

        guard isActive else {
            isFocusBlockingActive = false
            activeSession = nil
            customBlockMessage = ""
            activeTriggerName = ""
            presentedShieldSessionID = nil
            return
        }

        var session: ActiveSession?
        if let data = defaults.data(forKey: Keys.activeSessionSnapshot) {
            session = try? JSONDecoder().decode(ActiveSession.self, from: data)
        }
        if session == nil {
            session = recoverSessionFromScalarKeys()
        }
        isFocusBlockingActive = true
        activeSession = session
        customBlockMessage = defaults.string(forKey: Keys.customBlockMessage) ?? session?.blockMessage ?? FocusProfile.defaultMessage
        activeTriggerName = defaults.string(forKey: Keys.activeTriggerName) ?? session?.triggerName ?? "Focus"
        if let presented = presentedShieldSessionID, presented != session?.id {
            presentedShieldSessionID = nil
        }
    }

    /// If the snapshot is unreadable, rebuild a session from the individual keys so
    /// the timer still works and any registered card can finish it.
    private func recoverSessionFromScalarKeys() -> ActiveSession? {
        guard let id = defaults.string(forKey: Keys.activeSessionID).flatMap(UUID.init(uuidString:)) else { return nil }
        let start = defaults.double(forKey: Keys.sessionStartedAt)
        let eligible = defaults.double(forKey: Keys.sessionEligibleAt)
        let startedAt = start > 0 ? Date(timeIntervalSince1970: start) : Date()
        let eligibleAt = eligible > 0 ? Date(timeIntervalSince1970: eligible) : startedAt
        let cards = CardStore.shared.cards.map(\.id)
        return ActiveSession(
            id: id,
            profileID: UUID(),
            triggerName: defaults.string(forKey: Keys.activeTriggerName) ?? "Focus",
            blockMessage: defaults.string(forKey: Keys.customBlockMessage) ?? FocusProfile.defaultMessage,
            acceptedCardIDs: cards,
            minimumDuration: eligibleAt.timeIntervalSince(startedAt),
            minimumDistanceMeters: 0,
            startedAt: startedAt,
            eligibleAt: eligibleAt,
            startLocation: nil
        )
    }

    // MARK: Starting

    /// Builds the session snapshot and persists it. Callers have already checked
    /// cards and obtained the start location when the profile needs one.
    @discardableResult
    func activateSession(
        profile: FocusProfile,
        acceptedCardIDs: [UUID],
        startLocation: GeoPoint?,
        emergencyEndDelay: TimeInterval = EmergencyEnd.defaultDelay,
        now: Date = Date()
    ) -> ActiveSession? {
        reload()
        guard !isFocusBlockingActive, !acceptedCardIDs.isEmpty else { return nil }
        if profile.minimumDistanceMeters > 0, startLocation == nil { return nil }

        let session = ActiveSession(
            id: UUID(),
            profileID: profile.id,
            triggerName: profile.displayName,
            blockMessage: profile.effectiveBlockMessage,
            acceptedCardIDs: acceptedCardIDs,
            minimumDuration: profile.minimumDuration,
            minimumDistanceMeters: Double(profile.minimumDistanceMeters),
            startedAt: now,
            eligibleAt: now.addingTimeInterval(profile.minimumDuration),
            startLocation: profile.minimumDistanceMeters > 0 ? startLocation : nil,
            emergencyEndDelay: emergencyEndDelay,
            emergencyEndAt: nil
        )
        guard let snapshot = try? JSONEncoder().encode(session) else { return nil }

        // Details first, the active flag last, so a reader never sees a half-written session.
        defaults.set(snapshot, forKey: Keys.activeSessionSnapshot)
        defaults.set(session.id.uuidString, forKey: Keys.activeSessionID)
        defaults.set(session.triggerName, forKey: Keys.activeTriggerName)
        defaults.set(session.blockMessage, forKey: Keys.customBlockMessage)
        defaults.set(session.startedAt.timeIntervalSince1970, forKey: Keys.sessionStartedAt)
        defaults.set(session.eligibleAt.timeIntervalSince1970, forKey: Keys.sessionEligibleAt)
        clearShieldRequestStorage()
        defaults.set(true, forKey: Keys.isFocusBlockingActive)

        reload()
        return activeSession
    }

    // MARK: Shield requests

    /// Called by `CheckFocusBlockIntent`. Returns `true` when the caller should open Still.
    /// - Parameter profileFilter: `nil` matches every profile.
    func registerShieldRequest(profileFilter: UUID?, now: Date = Date()) -> Bool {
        reload()
        // A due emergency end finishes the session first, so the app stays open.
        if completeEmergencyEndIfDue(now: now) { return false }
        guard isFocusBlockingActive, let session = activeSession else { return false }
        if let profileFilter, profileFilter != session.profileID { return false }

        defaults.set(session.id.uuidString, forKey: Keys.shieldRequestSessionID)
        defaults.set(now.timeIntervalSince1970, forKey: Keys.shieldRequestedAt)
        defaults.set(true, forKey: Keys.shouldShowBlockedScreen)
        reload()
        return true
    }

    /// Consumes a pending shield request once and presents the blocked screen
    /// if the request belongs to the session that's still active.
    func consumeShieldRequest(now: Date = Date()) {
        reload()
        guard shouldShowBlockedScreen else { return }
        let requestSessionID = shieldRequestSessionID
        let requestedAt = shieldRequestedAt

        clearShieldRequestStorage()
        shouldShowBlockedScreen = false
        shieldRequestSessionID = nil
        shieldRequestedAt = nil

        guard isFocusBlockingActive,
              let session = activeSession,
              requestSessionID == session.id,
              let requestedAt,
              now.timeIntervalSince(requestedAt) <= Self.shieldRequestLifetime,
              now.timeIntervalSince(requestedAt) >= -5 else { return }
        presentedShieldSessionID = session.id
    }

    /// "Return to dashboard". Focus stays active; the next monitored app open redirects again.
    func dismissShield() {
        presentedShieldSessionID = nil
    }

    private func clearShieldRequestStorage() {
        defaults.set(false, forKey: Keys.shouldShowBlockedScreen)
        defaults.removeObject(forKey: Keys.shieldRequestSessionID)
        defaults.removeObject(forKey: Keys.shieldRequestedAt)
    }

    // MARK: Emergency end

    /// Starts the cooling-off countdown. Returns when the session will end.
    @discardableResult
    func requestEmergencyEnd(now: Date = Date()) -> Date? {
        reload()
        guard isFocusBlockingActive, var session = activeSession else { return nil }
        if let existing = session.emergencyEndAt { return existing }
        let endAt = EmergencyEnd.endDate(for: session, requestedAt: now)
        session.emergencyEndAt = endAt
        persistSnapshot(session)
        return endAt
    }

    /// For when the card turns up again.
    func cancelEmergencyEnd() {
        reload()
        guard isFocusBlockingActive, var session = activeSession, session.emergencyEndAt != nil else { return }
        session.emergencyEndAt = nil
        persistSnapshot(session)
    }

    /// Ends the session if its emergency end time has passed. Safe to call any time.
    @discardableResult
    func completeEmergencyEndIfDue(now: Date = Date()) -> Bool {
        reload()
        guard isFocusBlockingActive,
              let session = activeSession,
              let endAt = session.emergencyEndAt,
              now >= endAt else { return false }
        return endSession(id: session.id, now: now, byEmergency: true)
    }

    private func persistSnapshot(_ session: ActiveSession) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        defaults.set(data, forKey: Keys.activeSessionSnapshot)
        reload()
    }

    // MARK: Ending

    /// Ends the session with `sessionID` exactly once. Returns `false` if it was
    /// already ended or a different session is active.
    @discardableResult
    func endSession(id sessionID: UUID, now: Date = Date(), byEmergency: Bool = false) -> Bool {
        reload()
        guard isFocusBlockingActive, let session = activeSession, session.id == sessionID else { return false }

        defaults.set(false, forKey: Keys.isFocusBlockingActive)
        clearShieldRequestStorage()
        // Discards the start location along with the rest of the snapshot.
        defaults.removeObject(forKey: Keys.activeSessionSnapshot)
        defaults.removeObject(forKey: Keys.activeSessionID)
        defaults.removeObject(forKey: Keys.activeTriggerName)
        defaults.removeObject(forKey: Keys.customBlockMessage)
        defaults.removeObject(forKey: Keys.sessionStartedAt)
        defaults.removeObject(forKey: Keys.sessionEligibleAt)

        let summary = CompletedSessionSummary(
            triggerName: session.triggerName,
            duration: session.elapsed(at: now),
            endedAt: now,
            endedByEmergency: byEmergency
        )
        if let data = try? JSONEncoder().encode(summary) {
            defaults.set(data, forKey: Keys.lastCompletedSession)
        }

        presentedShieldSessionID = nil
        reload()
        return true
    }
}
