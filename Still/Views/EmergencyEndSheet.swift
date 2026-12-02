import SwiftUI

/// "Lost your card?" — spare card and Shortcuts options, plus the emergency end countdown.
struct EmergencyEndSheet: View {
    @Environment(FocusBlockManager.self) private var focus
    @Environment(CardStore.self) private var cards
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRequest = false

    var body: some View {
        NavigationStack {
            Group {
                if let session = focus.activeSession, focus.isFocusBlockingActive {
                    content(session)
                } else {
                    ContentUnavailableView("No focus session", systemImage: "circle.dashed")
                }
            }
            .navigationTitle("Lost your card?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onChange(of: focus.isFocusBlockingActive) { _, active in
            if !active { dismiss() }
        }
    }

    private func content(_ session: ActiveSession) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 14) {
                        Eyebrow("First, try")
                        StepList(steps: [
                            "**A spare card.** \(spareText(session))",
                            "**The card's link.** In Shortcuts → Automation, open the card's NFC automation, copy the link from its URL action, and open it in Safari. The usual rules still apply."
                        ])
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 14) {
                        Eyebrow("Emergency end")
                        if let endAt = session.emergencyEndAt {
                            pending(endAt: endAt)
                        } else {
                            Text("Focus ends on its own \(Formatting.hoursLabel(Int((session.effectiveEmergencyEndDelay / 3600).rounded()))) after you ask. Redirects keep working until then, and you can cancel if you find your card.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if session.requiresDuration {
                                Text("It never ends before this session's minimum time.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(24)
            }

            Group {
                if session.emergencyEndAt == nil {
                    Button("Request emergency end") { confirmRequest = true }
                        .buttonStyle(.stillPrimary)
                } else {
                    Button("Cancel emergency end") {
                        focus.cancelEmergencyEnd()
                        Haptics.tap()
                    }
                    .buttonStyle(.stillSecondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .confirmationDialog("Request emergency end?", isPresented: $confirmRequest, titleVisibility: .visible) {
            Button("Start \(Formatting.hoursLabel(Int((session.effectiveEmergencyEndDelay / 3600).rounded()))) countdown") {
                focus.requestEmergencyEnd()
                Haptics.notify(.warning)
            }
        } message: {
            Text("Focus stays on until the countdown ends. Tapping an accepted card still finishes it sooner.")
        }
    }

    private func pending(endAt: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, endAt.timeIntervalSince(context.date))
            VStack(alignment: .leading, spacing: 8) {
                Text("Ends in")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Formatting.countdown(remaining))
                    .font(.system(.largeTitle, design: .monospaced).weight(.light))
                    .monospacedDigit()
                Text("At \(endAt.formatted(date: .abbreviated, time: .shortened)). Redirects continue until then.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Emergency end in \(Formatting.spokenDuration(remaining))")
        }
    }

    private func spareText(_ session: ActiveSession) -> String {
        let names = session.acceptedCardIDs.compactMap { cards.card(id: $0)?.displayName }
        if names.count > 1 {
            return "This session accepts \(names.joined(separator: ", "))."
        }
        return "This session accepts only \(names.first ?? "one card"). Register a spare after this session."
    }
}

enum EmergencyEndNotice {
    static func ended() -> Notice {
        Notice(kind: .info,
               title: "Focus ended by emergency end",
               message: "If the card is lost, remove it in Cards and delete its NFC automation in Shortcuts.")
    }
}
