import SwiftUI

struct HomeView: View {
    @Environment(FocusBlockManager.self) private var focus

    var body: some View {
        NavigationStack {
            Group {
                if focus.isFocusBlockingActive, let session = focus.activeSession {
                    ActiveFocusView(session: session)
                } else {
                    IdleHomeView()
                }
            }
            .navigationTitle("Still")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: Idle

private struct IdleHomeView: View {
    @Environment(FocusBlockManager.self) private var focus
    @Environment(ProfileStore.self) private var profiles
    @Environment(CardStore.self) private var cards
    @Environment(FocusStarter.self) private var starter
    @Environment(AppUIState.self) private var ui
    @AppStorage(SetupFlags.shortcutSetupConfirmed) private var shortcutSetupConfirmed = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let profile = profiles.selectedProfile {
                        header(profile)
                        Divider()
                        summary(profile)
                    }
                    if let last = focus.lastCompletedSession,
                       last.endedByEmergency == true,
                       Date().timeIntervalSince(last.endedAt) < 24 * 3600 {
                        Text("Your last session ended with an emergency end. If your card is lost, remove it in Cards and register a new one.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if !shortcutSetupConfirmed || cards.cards.isEmpty {
                        Divider()
                        setupChecklist
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 16)
            }

            VStack(spacing: 12) {
                if let problem = starter.problem {
                    VStack(spacing: 8) {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        if starter.problemOffersSettings {
                            Button("Open Settings") { ShortcutsLinks.openAppSettings() }
                                .font(.footnote.weight(.semibold))
                        }
                    }
                } else if let reason = starter.blockingReason(for: profiles.selectedProfile) {
                    Text(reason)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Button {
                    guard let profile = profiles.selectedProfile else { return }
                    Haptics.tap()
                    Task { await starter.start(profile) }
                } label: {
                    if starter.phase == .locating {
                        HStack(spacing: 10) {
                            ProgressView().tint(Color(uiColor: .systemBackground))
                            Text("Getting starting location…")
                        }
                    } else {
                        Text("Start focus")
                    }
                }
                .buttonStyle(.stillPrimary)
                .disabled(starter.blockingReason(for: profiles.selectedProfile) != nil || starter.phase != .idle)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .padding(.top, 8)
        }
        .onChange(of: profiles.selectedProfileID) { _, _ in starter.clearProblem() }
    }

    private func header(_ profile: FocusProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow("Profile")
            Menu {
                Picker("Profile", selection: Binding(
                    get: { profiles.selectedProfile?.id ?? profile.id },
                    set: { profiles.select($0) }
                )) {
                    ForEach(profiles.profiles) { item in
                        Text(item.displayName).tag(item.id)
                    }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(profile.displayName)
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Profile: \(profile.displayName)")
            .accessibilityHint("Double-tap to choose another profile")

            Text(profile.mode.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func summary(_ profile: FocusProfile) -> some View {
        let accepted = starter.acceptedRegisteredCards(for: profile)
        return VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Rules")
                .padding(.bottom, 4)
            RuleRow(systemImage: "timer", title: "Minimum time",
                    value: profile.minimumDurationMinutes > 0 ? Formatting.minutesLabel(profile.minimumDurationMinutes) : "None")
            Divider()
            RuleRow(systemImage: "location", title: "Minimum distance",
                    value: profile.minimumDistanceMeters > 0 ? "\(Formatting.distanceLabel(Double(profile.minimumDistanceMeters))) from start" : "None")
            Divider()
            RuleRow(systemImage: "wave.3.right", title: "Finish with",
                    value: accepted.isEmpty ? "No card" : accepted.map(\.displayName).joined(separator: ", "))
            Divider()
            Text("“\(profile.effectiveBlockMessage)”")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 14)
                .accessibilityLabel("Block message: \(profile.effectiveBlockMessage)")
        }
    }

    private var setupChecklist: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow("Before your first session")
            NavigationLink {
                ShortcutsSetupView()
            } label: {
                checklistRow(done: shortcutSetupConfirmed, title: "Add the shortcut and app automation")
            }
            Button {
                ui.selectedTab = .cards
            } label: {
                checklistRow(done: !cards.cards.isEmpty, title: "Register an NFC card")
            }
        }
        .buttonStyle(.plain)
    }

    private func checklistRow(done: Bool, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle" : "circle")
                .foregroundStyle(done ? Color.primary : Color.secondary)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityLabel("\(title), \(done ? "done" : "not done")")
    }
}

// MARK: Active

struct ActiveFocusView: View {
    let session: ActiveSession

    @Environment(AppUIState.self) private var ui
    @Environment(NFCActionHandler.self) private var handler
    @Environment(FocusBlockManager.self) private var focus
    @State private var showEmergency = false

    var body: some View {
        @Bindable var ui = ui

        VStack(spacing: 0) {
            Spacer(minLength: 24)

            VStack(spacing: 28) {
                VStack(spacing: 8) {
                    Eyebrow("Focusing")
                    Text(session.triggerName)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                SessionClock(session: session)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(spacing: 10) {
                        statusLine(now: context.date)
                        if let endAt = session.emergencyEndAt {
                            Text("Emergency end in \(Formatting.countdown(max(0, endAt.timeIntervalSince(context.date))))")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Emergency end in \(Formatting.spokenDuration(max(0, endAt.timeIntervalSince(context.date))))")
                        }
                    }
                }
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 24)

            VStack(spacing: 12) {
                if handler.isCheckingFinish {
                    ProgressView("Checking your card…")
                        .font(.footnote)
                }
                Button("Scan card to finish") {
                    Haptics.tap()
                    ui.showScanInstructions = true
                }
                .buttonStyle(.stillPrimary)

                Button(session.emergencyEndAt == nil ? "Lost your card?" : "Emergency end requested") {
                    showEmergency = true
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .sheet(isPresented: $ui.showScanInstructions) {
            ScanInstructionsSheet(session: session)
        }
        .sheet(isPresented: $showEmergency) {
            EmergencyEndSheet()
        }
        // End on time while Still is open; launch and foreground are handled in RootView.
        .task(id: session.emergencyEndAt) {
            guard let endAt = session.emergencyEndAt else { return }
            let wait = endAt.timeIntervalSinceNow
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            }
            guard !Task.isCancelled else { return }
            if focus.completeEmergencyEndIfDue() {
                ui.post(EmergencyEndNotice.ended())
            }
        }
    }

    private func statusLine(now: Date) -> some View {
        let remaining = session.remaining(at: now)
        let text: String
        if remaining > 0 {
            text = "You can finish once the timer reaches zero."
        } else if session.requiresDistance {
            text = "Take your card at least \(Formatting.distanceLabel(session.minimumDistanceMeters)) from where you started, then tap it."
        } else {
            text = "Tap your card whenever you're ready to finish."
        }
        return Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum SetupFlags {
    static let shortcutSetupConfirmed = "shortcutSetupConfirmed"
}
