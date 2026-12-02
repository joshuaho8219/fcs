import Foundation
import Observation

/// Named profiles (Study, Bedtime, …), saved as JSON in `UserDefaults.standard`.
@MainActor
@Observable
final class ProfileStore {
    static let shared = ProfileStore()

    enum Keys {
        static let profiles = "focusProfiles"
        static let selectedProfileID = "selectedProfileID"
    }

    private(set) var profiles: [FocusProfile] = []
    private(set) var selectedProfileID: UUID?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loaded = ProfileStore.loadPersistedProfiles(from: defaults)
        if loaded.isEmpty {
            profiles = FocusProfile.defaults()
            persistProfiles()
        } else {
            profiles = loaded
        }
        if let raw = defaults.string(forKey: Keys.selectedProfileID),
           let id = UUID(uuidString: raw),
           profiles.contains(where: { $0.id == id }) {
            selectedProfileID = id
        } else {
            selectedProfileID = profiles.first?.id
            persistSelection()
        }
    }

    /// Reads profiles straight from storage. Safe to call from App Intents.
    nonisolated static func loadPersistedProfiles(from defaults: UserDefaults = .standard) -> [FocusProfile] {
        guard let data = defaults.data(forKey: Keys.profiles) else { return [] }
        return (try? JSONDecoder().decode([FocusProfile].self, from: data)) ?? []
    }

    var selectedProfile: FocusProfile? {
        profiles.first(where: { $0.id == selectedProfileID }) ?? profiles.first
    }

    func profile(id: UUID) -> FocusProfile? {
        profiles.first(where: { $0.id == id })
    }

    func select(_ id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        selectedProfileID = id
        persistSelection()
    }

    func update(_ profile: FocusProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        guard profiles[index] != profile else { return }
        profiles[index] = profile
        persistProfiles()
    }

    @discardableResult
    func addProfile(named name: String = "New profile", acceptedCardIDs: [UUID] = []) -> FocusProfile {
        let profile = FocusProfile(name: name, acceptedCardIDs: acceptedCardIDs)
        profiles.append(profile)
        persistProfiles()
        return profile
    }

    /// The last remaining profile can't be deleted.
    func deleteProfile(id: UUID) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == id }
        persistProfiles()
        if selectedProfileID == id {
            selectedProfileID = profiles.first?.id
            persistSelection()
        }
    }

    /// New cards are accepted everywhere by default; each profile can opt out.
    func acceptCardInAllProfiles(_ cardID: UUID) {
        for index in profiles.indices where !profiles[index].acceptedCardIDs.contains(cardID) {
            profiles[index].acceptedCardIDs.append(cardID)
        }
        persistProfiles()
    }

    func removeCardFromAllProfiles(_ cardID: UUID) {
        for index in profiles.indices {
            profiles[index].acceptedCardIDs.removeAll { $0 == cardID }
        }
        persistProfiles()
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: Keys.profiles)
        }
    }

    private func persistSelection() {
        defaults.set(selectedProfileID?.uuidString, forKey: Keys.selectedProfileID)
    }
}
