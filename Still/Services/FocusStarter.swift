import Foundation
import Observation

/// Runs the checks that must pass before a session can start.
@MainActor
@Observable
final class FocusStarter {
    static let shared = FocusStarter()

    enum Phase: Equatable {
        case idle
        case locating
    }

    private(set) var phase: Phase = .idle
    private(set) var problem: String?
    private(set) var problemOffersSettings = false

    @ObservationIgnored private let cards: CardStore
    @ObservationIgnored private let focus: FocusBlockManager

    init(cards: CardStore = .shared, focus: FocusBlockManager = .shared) {
        self.cards = cards
        self.focus = focus
    }

    /// Registered cards that this profile accepts.
    func acceptedRegisteredCards(for profile: FocusProfile) -> [NFCCard] {
        cards.cards.filter { profile.acceptedCardIDs.contains($0.id) }
    }

    /// Why Start focus is unavailable, or `nil` when it can start.
    func blockingReason(for profile: FocusProfile?) -> String? {
        guard let profile else { return "Create a profile first." }
        if cards.pending != nil { return "Finish or cancel the card registration in Cards first." }
        if cards.cards.isEmpty { return "Register a card in Cards before starting." }
        if acceptedRegisteredCards(for: profile).isEmpty {
            return "\(profile.displayName) doesn't accept any registered card. Choose one in Profiles."
        }
        return nil
    }

    func clearProblem() {
        problem = nil
        problemOffersSettings = false
    }

    func start(_ profile: FocusProfile) async {
        guard phase == .idle else { return }
        clearProblem()
        cards.reload()
        focus.reload()
        guard !focus.isFocusBlockingActive else { return }
        if let reason = blockingReason(for: profile) {
            problem = reason
            return
        }
        let accepted = acceptedRegisteredCards(for: profile).map(\.id)

        var startLocation: GeoPoint?
        if profile.minimumDistanceMeters > 0 {
            phase = .locating
            defer { phase = .idle }
            switch await LocationService.shared.ensureAccess() {
            case .allowed:
                break
            case .servicesOff:
                problem = "Turn on Location Services to use a minimum distance, or set this profile's distance to Off."
                problemOffersSettings = true
                return
            case .denied, .restricted:
                problem = "Allow location While Using the App for Still, or set this profile's distance to Off."
                problemOffersSettings = true
                return
            }
            let reading = await LocationService.shared.freshReading()
            guard let reading, FinishRules.isUsable(reading) else {
                problem = "Still couldn't get a precise enough starting location. Move near a window or outdoors and try again. Focus hasn't started."
                return
            }
            startLocation = reading
        }

        if focus.activateSession(profile: profile,
                                 acceptedCardIDs: accepted,
                                 startLocation: startLocation,
                                 emergencyEndDelay: EmergencyEnd.configuredDelay()) != nil {
            Haptics.notify(.success)
        } else if !focus.isFocusBlockingActive {
            problem = "Focus couldn't start. Try again."
        }
    }
}
