import SwiftUI

struct ProfileEditorView: View {
    let profileID: UUID

    @Environment(ProfileStore.self) private var profiles
    @Environment(CardStore.self) private var cards
    @Environment(\.dismiss) private var dismiss

    @State private var draft: FocusProfile?
    @State private var customDuration = false
    @State private var customDistance = false
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let binding = Binding($draft) {
                form(binding)
            } else {
                ContentUnavailableView("Profile not found", systemImage: "questionmark")
            }
        }
        .navigationTitle(draft?.displayName ?? "Profile")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onChange(of: draft) { _, newValue in
            if let newValue { profiles.update(newValue) }
        }
    }

    private func load() {
        guard draft == nil, let profile = profiles.profile(id: profileID) else { return }
        draft = profile
        customDuration = !RulePresets.durationMinutes.contains(profile.minimumDurationMinutes)
        customDistance = !RulePresets.distanceMeters.contains(profile.minimumDistanceMeters)
    }

    @ViewBuilder
    private func form(_ profile: Binding<FocusProfile>) -> some View {
        Form {
            Section("Name") {
                TextField("Name", text: profile.name)
                    .textInputAutocapitalization(.words)
            }

            Section {
                TextField("Message", text: profile.blockMessage, axis: .vertical)
                    .lineLimit(2...6)
            } header: {
                Text("Block message")
            } footer: {
                Text("Shown on the App Blocked screen when Still redirects you.")
            }

            modeSection(profile)
            cardsSection(profile)
            durationSection(profile)
            distanceSection(profile)

            Section {
                NavigationLink("Automation for this profile only") {
                    ProfileAutomationGuide(profileName: profile.wrappedValue.displayName)
                }
            } footer: {
                Text("Use this when Study and Bedtime should redirect different apps.")
            }

            if profiles.profiles.count > 1 {
                Section {
                    Button("Delete profile", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .confirmationDialog("Delete \(profile.wrappedValue.displayName)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete profile", role: .destructive) {
                profiles.deleteProfile(id: profileID)
                draft = nil
                dismiss()
            }
        } message: {
            Text("Automations that filter on this profile will stop matching. A running session isn't affected.")
        }
    }

    // MARK: Sections

    private func modeSection(_ profile: Binding<FocusProfile>) -> some View {
        Section {
            Picker("Mode", selection: profile.mode) {
                ForEach(BlockingMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            Text(profile.wrappedValue.mode.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            switch profile.wrappedValue.mode {
            case .selective:
                TextField("e.g. Instagram, YouTube, Safari", text: profile.redirectedAppsNote, axis: .vertical)
                    .lineLimit(1...4)
                    .accessibilityLabel("Apps you redirect, for your reference")
                NavigationLink("Choose apps in Shortcuts") { ShortcutsSetupView() }
            case .essentialsOnly:
                NavigationLink {
                    EssentialsGuideView(profile: profile)
                } label: {
                    LabeledContent("Essentials guide", value: "\(profile.wrappedValue.essentialApps.count) kept")
                }
            }
        } header: {
            Text("Redirects")
        } footer: {
            Text("Both modes cover only the apps selected in your Shortcuts automation. Still can't see that list.")
        }
    }

    private func cardsSection(_ profile: Binding<FocusProfile>) -> some View {
        Section {
            if cards.cards.isEmpty {
                Text("No cards registered yet. Add one in Cards.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(cards.cards) { card in
                    Toggle(isOn: Binding(
                        get: { profile.wrappedValue.acceptedCardIDs.contains(card.id) },
                        set: { accepted in
                            if accepted {
                                if !profile.wrappedValue.acceptedCardIDs.contains(card.id) {
                                    profile.wrappedValue.acceptedCardIDs.append(card.id)
                                }
                            } else {
                                profile.wrappedValue.acceptedCardIDs.removeAll { $0 == card.id }
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.displayName)
                            if card.isPrimary {
                                Text("Primary").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        } header: {
            Text("Accepted cards")
        } footer: {
            Text("A session can only start when at least one accepted card is registered, and only these cards can finish it.")
        }
    }

    private func durationSection(_ profile: Binding<FocusProfile>) -> some View {
        Section {
            Picker("Minimum time", selection: Binding<Int>(
                get: { customDuration ? -1 : profile.wrappedValue.minimumDurationMinutes },
                set: { value in
                    if value == -1 {
                        customDuration = true
                        if profile.wrappedValue.minimumDurationMinutes == 0 { profile.wrappedValue.minimumDurationMinutes = 40 }
                    } else {
                        customDuration = false
                        profile.wrappedValue.minimumDurationMinutes = value
                    }
                }
            )) {
                ForEach(RulePresets.durationMinutes, id: \.self) { minutes in
                    Text(minutes == 0 ? "Off" : Formatting.minutesLabel(minutes)).tag(minutes)
                }
                Text("Custom").tag(-1)
            }
            if customDuration {
                Stepper(value: profile.minimumDurationMinutes, in: 1...720) {
                    Text(Formatting.minutesLabel(profile.wrappedValue.minimumDurationMinutes))
                        .monospacedDigit()
                }
            }
        } header: {
            Text("Minimum duration")
        } footer: {
            Text("The earliest a card tap can finish. When the timer reaches zero, focus stays on until you tap an accepted card.")
        }
    }

    private func distanceSection(_ profile: Binding<FocusProfile>) -> some View {
        Section {
            Picker("Minimum distance", selection: Binding<Int>(
                get: { customDistance ? -1 : profile.wrappedValue.minimumDistanceMeters },
                set: { value in
                    if value == -1 {
                        customDistance = true
                        if profile.wrappedValue.minimumDistanceMeters == 0 { profile.wrappedValue.minimumDistanceMeters = 150 }
                    } else {
                        customDistance = false
                        profile.wrappedValue.minimumDistanceMeters = value
                    }
                }
            )) {
                ForEach(RulePresets.distanceMeters, id: \.self) { meters in
                    Text(meters == 0 ? "Off" : Formatting.distanceLabel(Double(meters))).tag(meters)
                }
                Text("Custom").tag(-1)
            }
            if customDistance {
                HStack {
                    TextField("Meters", value: Binding<Int>(
                        get: { profile.wrappedValue.minimumDistanceMeters },
                        set: { profile.wrappedValue.minimumDistanceMeters = min(50_000, max(10, $0)) }
                    ), format: .number)
                    .keyboardType(.numberPad)
                    .accessibilityLabel("Custom distance in meters")
                    Text("meters").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Minimum distance")
        } footer: {
            Text("Straight-line distance from where your iPhone was when the session started. Still asks for location While Using the App only for this rule: one reading at start and a fresh one when you tap to finish. GPS accuracy is added as a margin. Readings are discarded when the session ends.")
        }
    }
}

/// How to make a profile-specific copy of the companion shortcut and automation.
struct ProfileAutomationGuide: View {
    let profileName: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Use a separate shortcut and automation when \(profileName) should redirect a different set of apps.")
                    .foregroundStyle(.secondary)
                StepList(steps: [
                    "In Shortcuts, duplicate **\(ShortcutsLinks.companionShortcutName)** and name the copy **\(ShortcutsLinks.profileShortcutName(profileName))**.",
                    "In the copy, tap **Profile** on Check Focus Block and choose **\(profileName)**.",
                    "Create an App automation for \(profileName)'s apps: **Is Opened**, **Run Immediately**, then run the copy.",
                    "Leave Still out of the app list."
                ])
                Text("When a different profile is active, this copy's check returns false and the app stays open. A check with no profile matches every profile.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Open Shortcuts") { ShortcutsLinks.open(ShortcutsLinks.openShortcuts, fallback: nil) }
                    .buttonStyle(.stillSecondary)
            }
            .padding(24)
        }
        .navigationTitle("Profile automation")
        .navigationBarTitleDisplayMode(.inline)
    }
}
