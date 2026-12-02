import SwiftUI

/// Full-screen redirect target. Dismissing it leaves focus on; opening a
/// monitored app again triggers another redirect.
struct BlockedShieldView: View {
    @Environment(FocusBlockManager.self) private var focus

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 32)

            VStack(spacing: 20) {
                Image(systemName: "hand.raised")
                    .font(.system(size: 40, weight: .ultraLight))
                    .accessibilityHidden(true)

                Text("App Blocked")
                    .font(.largeTitle.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                Text(focus.customBlockMessage.isEmpty ? FocusProfile.defaultMessage : focus.customBlockMessage)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)

            Divider()
                .padding(.horizontal, 48)
                .padding(.vertical, 32)

            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Eyebrow("Focus")
                    Text(focus.activeTriggerName)
                        .font(.headline)
                }
                .accessibilityElement(children: .combine)
                if let session = focus.activeSession {
                    SessionClock(session: session, compact: true)
                }
            }

            Spacer(minLength: 32)

            Button("Return to dashboard") {
                focus.dismissShield()
            }
            .buttonStyle(.stillPrimary)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .overlay(alignment: .top) { NoticeBanner() }
        .accessibilityAction(.escape) { focus.dismissShield() }
    }
}
