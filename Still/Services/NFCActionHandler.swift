import Foundation
import Observation

/// Receives every `still://` URL (card taps via Shortcuts, or a manually opened
/// copy of the link) and decides whether it completes a registration, finishes
/// a session, or is ignored.
@MainActor
@Observable
final class NFCActionHandler {
    static let shared = NFCActionHandler()

    /// True while a finish tap is being checked (e.g. waiting for location).
    private(set) var isCheckingFinish = false

    @ObservationIgnored private let cards: CardStore
    @ObservationIgnored private let profiles: ProfileStore
    @ObservationIgnored private let focus: FocusBlockManager
    @ObservationIgnored private let ui: AppUIState
    @ObservationIgnored private var lastTap: (id: UUID, at: Date)?

    /// Shortcuts can deliver the same URL twice in quick succession.
    static let duplicateWindow: TimeInterval = 2
    /// How long "Retry" stays valid after an uncertain distance reading.
    static let retryWindow: TimeInterval = 120

    init(cards: CardStore = .shared,
         profiles: ProfileStore = .shared,
         focus: FocusBlockManager = .shared,
         ui: AppUIState = .shared) {
        self.cards = cards
        self.profiles = profiles
        self.focus = focus
        self.ui = ui
    }

    // MARK: Entry point

    func handle(url: URL, now: Date = Date()) {
        // Malformed links are ignored without any UI.
        guard let cardID = StillLink.cardID(from: url) else { return }

        if let last = lastTap, last.id == cardID, now.timeIntervalSince(last.at) < Self.duplicateWindow {
            return
        }
        lastTap = (cardID, now)

        cards.reload()
        focus.reload()

        // While registering, only the pending card's link is accepted.
        if let pending = cards.pending {
            if pending.id == cardID {
                completeRegistration(cardID)
            } else if cards.isRegistered(cardID) {
                ui.prepareForCardResult()
                ui.post(Notice(kind: .info,
                               title: "Finish registering “\(pending.name)” first",
                               message: "Tap the new card, or cancel its registration in Cards."))
            }
            return
        }

        // Unknown IDs (e.g. a card that was removed) are ignored.
        guard cards.isRegistered(cardID) else { return }

        // If the link Still copied for this card is still on the clipboard, this
        // open may have been pasted rather than tapped. Refuse it and clear the clipboard.
        if focus.isFocusBlockingActive, LinkClipboard.holdsCopiedLink(for: cardID) {
            LinkClipboard.clearCopiedLink(for: cardID)
            ui.prepareForCardResult()
            ui.post(Notice(kind: .warning,
                           title: "Tap the card itself",
                           message: "This card's link was still on your clipboard, so this may not have been a real tap. Still cleared the clipboard. Focus is still on. Tap the card again."))
            return
        }
        handleRegisteredTap(cardID)
    }

    // MARK: Registration

    private func completeRegistration(_ cardID: UUID) {
        guard let card = cards.completeRegistration(id: cardID) else { return }
        profiles.acceptCardInAllProfiles(card.id)
        // The link is no longer needed anywhere but on the card and in the automation.
        LinkClipboard.clearCopiedLink(for: card.id)
        // The registration screen shows the success state; the banner covers other screens.
        ui.post(Notice(kind: .success,
                       title: "“\(card.displayName)” is registered",
                       message: "This tap only paired the card, and Still cleared the link from your clipboard. Delete any other copy you saved."))
    }

    // MARK: Finishing

    /// The single handler for taps of registered cards.
    func handleRegisteredTap(_ cardID: UUID, now: Date = Date()) {
        guard !isCheckingFinish else { return }
        focus.reload()
        ui.prepareForCardResult()

        guard let session = focus.activeSession, focus.isFocusBlockingActive else {
            let name = cards.card(id: cardID)?.displayName ?? "Card"
            ui.post(Notice(kind: .info,
                           title: "“\(name)” recognized",
                           message: "No focus session is running."))
            return
        }

        switch FinishRules.evaluateCardAndTime(session: session, cardID: cardID, now: now) {
        case .wrongCard:
            let name = cards.card(id: cardID)?.displayName ?? "This card"
            ui.post(Notice(kind: .warning,
                           title: "\(name) can't end \(session.triggerName)",
                           message: "Focus is still on. Tap a card this profile accepts: \(acceptedNames(session))."))
        case .tooEarly(let remaining):
            ui.post(Notice(kind: .warning,
                           title: "Too early to finish",
                           message: "Focus is still on. Come back to your card in \(Formatting.spokenDuration(remaining)) and tap it again."))
        case .eligible:
            finish(session)
        case .needsDistanceCheck:
            isCheckingFinish = true // Set before the Task so a second tap can't slip in.
            Task { await checkDistanceThenFinish(session: session, cardID: cardID, tappedAt: now) }
        }
    }

    private func checkDistanceThenFinish(session: ActiveSession, cardID: UUID, tappedAt: Date) async {
        defer { isCheckingFinish = false }

        ui.post(Notice(kind: .progress, title: "Checking distance…", message: "Getting a fresh location reading."))

        let access = await LocationService.shared.ensureAccess()
        guard access == .allowed else {
            ui.post(Notice(kind: .warning,
                           title: "Location is needed to finish",
                           message: "This profile requires \(Formatting.distanceLabel(session.minimumDistanceMeters)) from where you started. Focus is still on. Allow While Using the App for Still, then tap your card again.",
                           actionTitle: "Open Settings",
                           action: { ShortcutsLinks.openAppSettings() }))
            return
        }

        let reading = await LocationService.shared.freshReading()

        // The session may have ended (or changed) while waiting.
        focus.reload()
        guard let current = focus.activeSession, current.id == session.id else {
            ui.dismissNotice()
            return
        }

        switch FinishRules.evaluateDistance(start: current.startLocation, current: reading, required: current.minimumDistanceMeters) {
        case .pass:
            finish(current)
        case let .tooClose(distance, required, _):
            ui.post(Notice(kind: .warning,
                           title: "Not far enough yet",
                           message: "You're about \(Formatting.distanceLabel(distance)) from where you started; this profile needs \(Formatting.distanceLabel(required)). Focus is still on. Bring the card farther away, then tap again."))
        case let .uncertain(distance, required, margin, reason):
            let detail: String
            switch reason {
            case .noStartLocation:
                detail = "The start location for this session is missing."
            case .noReading:
                detail = "Still couldn't get a location reading."
            case .poorAccuracy:
                detail = "The location reading wasn't precise enough."
            case .withinMargin:
                let d = distance.map(Formatting.distanceLabel) ?? "?"
                let m = margin.map { Formatting.distanceLabel($0) } ?? "?"
                detail = "You're about \(d) from the start (± \(m)), too close to \(Formatting.distanceLabel(required)) to be sure."
            }
            let retryDeadline = tappedAt.addingTimeInterval(Self.retryWindow)
            ui.post(Notice(kind: .warning,
                           title: "Distance uncertain",
                           message: "\(detail) Focus is still on. Move near a window or outdoors, or a little farther away, then retry.",
                           actionTitle: "Retry",
                           action: { [weak self] in
                               guard let self else { return }
                               if Date() <= retryDeadline {
                                   self.handleRegisteredTap(cardID)
                               } else {
                                   self.ui.post(Notice(kind: .info, title: "Tap your card again",
                                                       message: "Retry expires two minutes after a tap."))
                               }
                           }))
        }
    }

    private func finish(_ session: ActiveSession) {
        guard focus.endSession(id: session.id) else { return }
        ui.prepareForCardResult()
        let duration = focus.lastCompletedSession?.duration ?? 0
        ui.post(Notice(kind: .success,
                       title: "\(session.triggerName) complete",
                       message: "You stayed with it for \(Formatting.spokenDuration(duration))."))
    }

    private func acceptedNames(_ session: ActiveSession) -> String {
        let names = session.acceptedCardIDs.compactMap { cards.card(id: $0)?.displayName }
        return names.isEmpty ? "none are registered" : names.joined(separator: ", ")
    }
}
