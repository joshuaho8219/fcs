import Foundation
import Observation

/// Registered NFC cards and the in-progress registration, in `UserDefaults.standard`.
@MainActor
@Observable
final class CardStore {
    static let shared = CardStore()

    enum Keys {
        static let cards = "registeredNFCCards"
        static let pending = "pendingNFCCardRegistration"
    }

    private(set) var cards: [NFCCard] = []
    private(set) var pending: PendingCardRegistration?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    func reload() {
        if let data = defaults.data(forKey: Keys.cards),
           let decoded = try? JSONDecoder().decode([NFCCard].self, from: data) {
            cards = decoded
        } else {
            cards = []
        }
        if let data = defaults.data(forKey: Keys.pending),
           let decoded = try? JSONDecoder().decode(PendingCardRegistration.self, from: data) {
            pending = decoded
        } else {
            pending = nil
        }
    }

    func card(id: UUID) -> NFCCard? { cards.first(where: { $0.id == id }) }

    func isRegistered(_ id: UUID) -> Bool { cards.contains(where: { $0.id == id }) }

    var primaryCard: NFCCard? { cards.first(where: \.isPrimary) ?? cards.first }

    /// Generates a fresh UUID and link for a new card and persists it immediately.
    @discardableResult
    func beginRegistration(name: String, now: Date = Date()) -> PendingCardRegistration {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let registration = PendingCardRegistration(id: UUID(), name: trimmed.isEmpty ? "Card" : trimmed, createdAt: now)
        pending = registration
        persistPending()
        return registration
    }

    func cancelRegistration() {
        pending = nil
        persistPending()
    }

    /// Completes the pending registration if `id` matches it. Returns the new card.
    func completeRegistration(id: UUID, now: Date = Date()) -> NFCCard? {
        guard let pending, pending.id == id else { return nil }
        let card = NFCCard(id: pending.id, name: pending.name, registeredAt: now, isPrimary: cards.isEmpty)
        if !isRegistered(card.id) {
            cards.append(card)
        }
        persistCards()
        self.pending = nil
        persistPending()
        return card
    }

    func makePrimary(_ id: UUID) {
        guard isRegistered(id) else { return }
        for index in cards.indices {
            cards[index].isPrimary = cards[index].id == id
        }
        persistCards()
    }

    func rename(_ id: UUID, to name: String) {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[index].name = name
        persistCards()
    }

    func delete(_ id: UUID) {
        let wasPrimary = card(id: id)?.isPrimary ?? false
        cards.removeAll { $0.id == id }
        if wasPrimary, !cards.isEmpty {
            cards[0].isPrimary = true
        }
        persistCards()
    }

    private func persistCards() {
        if let data = try? JSONEncoder().encode(cards) {
            defaults.set(data, forKey: Keys.cards)
        }
    }

    private func persistPending() {
        if let pending, let data = try? JSONEncoder().encode(pending) {
            defaults.set(data, forKey: Keys.pending)
        } else {
            defaults.removeObject(forKey: Keys.pending)
        }
    }
}
