import Foundation

/// How a profile expects the Shortcuts app automation to be configured.
/// In both modes the redirect covers exactly the apps selected in Shortcuts;
/// Still cannot see or enforce that list itself.
enum BlockingMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case selective
    case essentialsOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .selective: return "Selective"
        case .essentialsOnly: return "Essentials only"
        }
    }

    var summary: String {
        switch self {
        case .selective:
            return "Redirects the distracting apps you choose in Shortcuts."
        case .essentialsOnly:
            return "Redirects every nonessential app you select in Shortcuts. Your essentials stay open."
        }
    }
}

struct FocusProfile: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var blockMessage: String
    var mode: BlockingMode
    /// Registered cards that can finish a session for this profile.
    var acceptedCardIDs: [UUID]
    /// 0 = off.
    var minimumDurationMinutes: Int
    /// Straight-line meters from the session-start location. 0 = off.
    var minimumDistanceMeters: Int
    /// Selective mode: the apps you chose in Shortcuts, for your own reference.
    var redirectedAppsNote: String
    /// Essentials-only mode: apps you intend to leave out of the automation.
    var essentialApps: [String]

    init(
        id: UUID = UUID(),
        name: String,
        blockMessage: String = FocusProfile.defaultMessage,
        mode: BlockingMode = .selective,
        acceptedCardIDs: [UUID] = [],
        minimumDurationMinutes: Int = 0,
        minimumDistanceMeters: Int = 0,
        redirectedAppsNote: String = "",
        essentialApps: [String] = FocusProfile.defaultEssentials
    ) {
        self.id = id
        self.name = name
        self.blockMessage = blockMessage
        self.mode = mode
        self.acceptedCardIDs = acceptedCardIDs
        self.minimumDurationMinutes = minimumDurationMinutes
        self.minimumDistanceMeters = minimumDistanceMeters
        self.redirectedAppsNote = redirectedAppsNote
        self.essentialApps = essentialApps
    }

    // Tolerant decoding so older saved data keeps loading after fields are added.
    private enum CodingKeys: String, CodingKey {
        case id, name, blockMessage, mode, acceptedCardIDs, minimumDurationMinutes,
             minimumDistanceMeters, redirectedAppsNote, essentialApps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Focus"
        blockMessage = try c.decodeIfPresent(String.self, forKey: .blockMessage) ?? FocusProfile.defaultMessage
        mode = try c.decodeIfPresent(BlockingMode.self, forKey: .mode) ?? .selective
        acceptedCardIDs = try c.decodeIfPresent([UUID].self, forKey: .acceptedCardIDs) ?? []
        minimumDurationMinutes = max(0, try c.decodeIfPresent(Int.self, forKey: .minimumDurationMinutes) ?? 0)
        minimumDistanceMeters = max(0, try c.decodeIfPresent(Int.self, forKey: .minimumDistanceMeters) ?? 0)
        redirectedAppsNote = try c.decodeIfPresent(String.self, forKey: .redirectedAppsNote) ?? ""
        essentialApps = try c.decodeIfPresent([String].self, forKey: .essentialApps) ?? FocusProfile.defaultEssentials
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    var effectiveBlockMessage: String {
        let trimmed = blockMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? FocusProfile.defaultMessage : trimmed
    }

    var minimumDuration: TimeInterval { TimeInterval(minimumDurationMinutes * 60) }

    static let defaultMessage = "This can wait. Stay with what you started."

    static let defaultEssentials = ["Phone", "Messages", "Maps", "Camera", "Clock", "Wallet"]

    static let commonEssentials = [
        "Phone", "Messages", "Maps", "Camera", "Clock", "Wallet", "Calendar",
        "Notes", "Settings", "Health", "Authenticator", "Music", "Weather"
    ]

    static func defaults() -> [FocusProfile] {
        [
            FocusProfile(
                name: "Study",
                blockMessage: "You're studying. Close the loop on this before you scroll.",
                mode: .selective,
                minimumDurationMinutes: 25
            ),
            FocusProfile(
                name: "Bedtime",
                blockMessage: "It's time to wind down. The feed will be there tomorrow.",
                mode: .essentialsOnly,
                minimumDurationMinutes: 0
            )
        ]
    }
}

/// Presets offered in the profile editor.
enum RulePresets {
    static let durationMinutes = [0, 5, 10, 15, 20, 25, 30, 45, 60, 90, 120]
    static let distanceMeters = [0, 50, 100, 250, 500, 1000]
}
