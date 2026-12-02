import SwiftUI

struct ProfilesView: View {
    @Environment(ProfileStore.self) private var profiles
    @Environment(FocusBlockManager.self) private var focus
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ForEach(profiles.profiles) { profile in
                        NavigationLink(value: profile.id) {
                            ProfileRow(profile: profile,
                                       isSelected: profile.id == profiles.selectedProfile?.id,
                                       isActive: focus.activeSession?.profileID == profile.id)
                        }
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { profiles.profiles[$0].id }
                        ids.forEach { profiles.deleteProfile(id: $0) }
                    }
                    .deleteDisabled(profiles.profiles.count <= 1)
                } footer: {
                    Text("Each profile has its own message, cards, and finish rules. Changes apply to the next session.")
                }
            }
            .navigationTitle("Profiles")
            .navigationDestination(for: UUID.self) { id in
                ProfileEditorView(profileID: id)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        let all = CardStore.shared.cards.map(\.id)
                        let profile = profiles.addProfile(named: "New profile", acceptedCardIDs: all)
                        path.append(profile.id)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add profile")
                }
            }
        }
    }
}

private struct ProfileRow: View {
    let profile: FocusProfile
    let isSelected: Bool
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(profile.displayName).font(.headline)
                if isActive {
                    Text("Active")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .overlay(Capsule().strokeBorder(Color(uiColor: .separator)))
                } else if isSelected {
                    Text("Selected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        var parts = [profile.mode.title]
        if profile.minimumDurationMinutes > 0 { parts.append(Formatting.minutesLabel(profile.minimumDurationMinutes)) }
        if profile.minimumDistanceMeters > 0 { parts.append(Formatting.distanceLabel(Double(profile.minimumDistanceMeters))) }
        let cardCount = profile.acceptedCardIDs.filter { CardStore.shared.isRegistered($0) }.count
        parts.append(cardCount == 1 ? "1 card" : "\(cardCount) cards")
        return parts.joined(separator: " · ")
    }
}
