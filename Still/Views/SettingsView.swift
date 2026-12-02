import SwiftUI

struct SettingsView: View {
    @Environment(FocusBlockManager.self) private var focus
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .system
    @AppStorage(Haptics.storageKey) private var hapticsEnabled = true
    @AppStorage(EmergencyEnd.storageKey) private var emergencyHours = EmergencyEnd.defaultHours
    @State private var showRemoveSheet = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Appearance")
                    Toggle("Haptics", isOn: $hapticsEnabled)
                }

                Section {
                    NavigationLink("Shortcut and app automation") { ShortcutsSetupView() }
                } header: {
                    Text("Shortcuts")
                } footer: {
                    Text("Still redirects only through the automation you create in Shortcuts.")
                }

                Section {
                    Stepper {
                        LabeledContent("Delay", value: Formatting.hoursLabel(currentEmergencyHours))
                    } onIncrement: {
                        guard !focus.isFocusBlockingActive else { return }
                        emergencyHours = EmergencyEnd.stepUp(from: currentEmergencyHours)
                    } onDecrement: {
                        guard !focus.isFocusBlockingActive else { return }
                        emergencyHours = EmergencyEnd.stepDown(from: currentEmergencyHours)
                    }
                    .disabled(focus.isFocusBlockingActive)
                    .accessibilityValue(Formatting.hoursLabel(currentEmergencyHours))
                } header: {
                    Text("Emergency end")
                } footer: {
                    if let session = focus.activeSession, focus.isFocusBlockingActive {
                        Text("Can be changed after your focus session ends. This session uses \(Formatting.hoursLabel(Int((session.effectiveEmergencyEndDelay / 3600).rounded()))).")
                    } else {
                        Text("If you lose your card during focus, you can request an emergency end. Focus then ends on its own after this delay (1 hour to 7 days), never before the profile's minimum time.")
                    }
                }

                Section {
                    Button {
                        // Guarded here as well as by .disabled.
                        guard !focus.isFocusBlockingActive else { return }
                        showRemoveSheet = true
                    } label: {
                        Text("Remove / Uninstall Blocking")
                            .foregroundStyle(focus.isFocusBlockingActive ? Color.secondary : Color.primary)
                    }
                    .disabled(focus.isFocusBlockingActive)
                    .accessibilityHint(focus.isFocusBlockingActive ? "Available after your focus session ends." : "")
                } header: {
                    Text("Blocking")
                } footer: {
                    if focus.isFocusBlockingActive {
                        Text("Available after your focus session ends.")
                    } else {
                        Text("Shows how to delete Still's app automation in Shortcuts.")
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    Text("Still runs on a free Apple ID. It uses Shortcuts automations and App Intents instead of Screen Time, so a redirected app can appear briefly before Still opens. Lock Screen authentication and emergency calls stay under iOS control.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showRemoveSheet) {
                RemoveBlockingSheet()
            }
            // Close the sheet if a session starts while it's open.
            .onChange(of: focus.isFocusBlockingActive) { _, active in
                if active { showRemoveSheet = false }
            }
        }
    }

    private var currentEmergencyHours: Int {
        min(EmergencyEnd.hourSteps.last!, max(EmergencyEnd.hourSteps.first!, emergencyHours))
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

/// Instructions for deleting the app-opening automation. Only reachable while focus is off.
struct RemoveBlockingSheet: View {
    @Environment(FocusBlockManager.self) private var focus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if focus.isFocusBlockingActive {
                    // Route guard: never show removal steps during focus.
                    ContentUnavailableView("Available after your focus session ends",
                                           systemImage: "lock",
                                           description: Text("Finish the session with your card first."))
                        .onAppear { dismiss() }
                } else {
                    content
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .navigationTitle("Remove blocking")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Still can't change your automations. You remove them in Shortcuts.")
                        .foregroundStyle(.secondary)
                    StepList(steps: [
                        "Tap **Open Shortcuts** below.",
                        "Select the **Automation** tab.",
                        "Find the **When … is opened** automation that runs **\(ShortcutsLinks.companionShortcutName)**.",
                        "Swipe left on it and tap **Delete**. Repeat for any profile-specific copies.",
                        "Optionally delete the shortcut itself in **Shortcuts**, the NFC card automations, and then Still."
                    ])
                    Text("After that, opening those apps no longer redirects to Still.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
            }
            Button("Open Shortcuts") {
                guard !focus.isFocusBlockingActive else { return }
                ShortcutsLinks.open(ShortcutsLinks.openShortcuts, fallback: nil)
            }
            .buttonStyle(.stillPrimary)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }
}
