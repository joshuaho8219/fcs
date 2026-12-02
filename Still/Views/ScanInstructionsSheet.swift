import SwiftUI

/// Explains how to finish: Still doesn't read NFC itself. The Shortcuts NFC
/// automation opens Still's link when the iPhone touches the card.
struct ScanInstructionsSheet: View {
    let session: ActiveSession

    @Environment(\.dismiss) private var dismiss
    @Environment(CardStore.self) private var cards

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tap your card")
                            .font(.title.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Text("Your card's Shortcuts automation opens Still, which checks this session's rules.")
                            .foregroundStyle(.secondary)
                    }

                    StepList(steps: [
                        "Go to \(cardNames).",
                        "Unlock your iPhone. Automations don't run on the Lock Screen.",
                        "Hold the top edge of the iPhone against the card until it responds.",
                        "Still opens and finishes the session if every rule passes."
                    ])

                    Divider()

                    VStack(alignment: .leading, spacing: 0) {
                        Eyebrow("This session")
                            .padding(.bottom, 4)
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let remaining = session.remaining(at: context.date)
                            RuleRow(systemImage: "timer", title: "Minimum time",
                                    value: !session.requiresDuration ? "None"
                                        : (remaining > 0 ? "\(Formatting.countdown(remaining)) left" : "Reached"))
                        }
                        Divider()
                        RuleRow(systemImage: "location", title: "Minimum distance",
                                value: session.requiresDistance ? "\(Formatting.distanceLabel(session.minimumDistanceMeters)) from start" : "None")
                        Divider()
                        RuleRow(systemImage: "wave.3.right", title: "Accepted cards", value: cardNames)
                    }

                    Text("You can also tap the card from outside Still, on any screen of an unlocked iPhone. NFC range is set by the hardware, usually a few centimeters.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Got it") { dismiss() }
                    .buttonStyle(.stillPrimary)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
                    .background(.bar)
            }
        }
        .presentationDetents([.large])
    }

    private var cardNames: String {
        let names = session.acceptedCardIDs.compactMap { cards.card(id: $0)?.displayName }
        return names.isEmpty ? "your card" : names.joined(separator: " or ")
    }
}
