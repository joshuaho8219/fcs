import AppIntents
import Foundation

/// A Still profile as Shortcuts sees it (for the optional Profile filter).
struct ProfileEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Still Profile")
    static let defaultQuery = ProfileEntityQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }

    init(_ profile: FocusProfile) {
        self.init(id: profile.id, name: profile.displayName)
    }
}

/// Reads profiles directly from `UserDefaults.standard` on every query.
struct ProfileEntityQuery: EntityQuery {
    init() {}

    func entities(for identifiers: [UUID]) async throws -> [ProfileEntity] {
        ProfileStore.loadPersistedProfiles()
            .filter { identifiers.contains($0.id) }
            .map { ProfileEntity($0) }
    }

    func suggestedEntities() async throws -> [ProfileEntity] {
        ProfileStore.loadPersistedProfiles().map { ProfileEntity($0) }
    }
}
