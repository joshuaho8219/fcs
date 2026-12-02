import Foundation

/// A physical NFC card paired with Still. Only the ID and name are stored.
struct NFCCard: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var registeredAt: Date
    var isPrimary: Bool

    var link: URL { StillLink.nfcURL(for: id) }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Card" : trimmed
    }
}

/// A card that has a generated link but hasn't been confirmed by a tap yet.
/// Persisted so the same link survives app switches and relaunches.
struct PendingCardRegistration: Codable, Hashable {
    var id: UUID
    var name: String
    var createdAt: Date

    var link: URL { StillLink.nfcURL(for: id) }
}
