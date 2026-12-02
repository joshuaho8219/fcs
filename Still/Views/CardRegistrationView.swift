import SwiftUI
import UIKit

/// Name → link → write with NFC Tools → pair in Shortcuts → confirm with a tap.
struct CardRegistrationView: View {
    @Environment(CardStore.self) private var cards
    @Environment(FocusBlockManager.self) private var focus
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var watchingID: UUID?
    @State private var copied = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        Group {
            if let watchingID, cards.pending == nil, let card = cards.card(id: watchingID) {
                success(card)
            } else if let pending = cards.pending {
                waiting(pending)
            } else {
                nameEntry
            }
        }
        .navigationTitle("Add card")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            cards.reload()
            if let pending = cards.pending { watchingID = pending.id }
        }
        .onChange(of: cards.pending?.id) { _, newID in
            if let newID { watchingID = newID }
        }
    }

    // MARK: Step 0 – name

    private var nameEntry: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Name this card")
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Still creates a unique link for it. You'll write the link onto the card and pair it in Shortcuts.")
                        .foregroundStyle(.secondary)
                    TextField(cards.cards.isEmpty ? "Front door" : "Spare", text: $name)
                        .textInputAutocapitalization(.words)
                        .font(.title3)
                        .padding(.vertical, 12)
                        .focused($nameFocused)
                        .submitLabel(.continue)
                        .onSubmit(create)
                    Divider()
                    if focus.isFocusBlockingActive {
                        Text("Cards can be added after your focus session ends.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(24)
            }
            Button("Create NFC link", action: create)
                .buttonStyle(.stillPrimary)
                .disabled(focus.isFocusBlockingActive)
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
        }
        .onAppear { nameFocused = true }
    }

    private func create() {
        guard !focus.isFocusBlockingActive else { return }
        let fallback = cards.cards.isEmpty ? "Front door" : "Spare"
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        LinkClipboard.clearCopiedLink() // An older link copy is no longer valid.
        let pending = cards.beginRegistration(name: trimmed.isEmpty ? fallback : trimmed)
        watchingID = pending.id
        Haptics.tap()
    }

    // MARK: Steps 1–3 – waiting for tap

    private func waiting(_ pending: PendingCardRegistration) -> some View {
        let link = pending.link.absoluteString
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow("New card")
                        Text(pending.name)
                            .font(.title.weight(.semibold))
                        Text(link)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .accessibilityLabel("NFC link for \(pending.name)")
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Waiting for tap…")
                                .font(.subheadline.weight(.medium))
                        }
                        .padding(.top, 6)
                        .accessibilityElement(children: .combine)
                    }

                    Divider()

                    stepBlock(number: 1, title: "Write the card", steps: [
                        "Install the free **NFC Tools** app.",
                        "Choose **Write** → **Add a record** → **URL / URI**.",
                        "Paste the complete link (it starts with **still://**) and confirm.",
                        "Tap **Write** and hold the card near the top of your iPhone."
                    ])

                    stepBlock(number: 2, title: "Pair the tap in Shortcuts", steps: [
                        "Open Shortcuts → **Automation** → **+** → **NFC**.",
                        "Tap **Scan**, hold the same card to the iPhone, and name it “\(pending.name)”.",
                        "Choose **Run Immediately**, then **Next**.",
                        "Add a **URL** action and paste the same link.",
                        "Add **Open URLs** below it, then save."
                    ])

                    stepBlock(number: 3, title: "Confirm registration", steps: [
                        "Return here and tap the card with your unlocked iPhone.",
                        "Still saves the card when the link matches. This tap only registers it; it doesn't start or end focus."
                    ])

                    Text("The automation recognizes the physical tag by its identifier and opens the link saved in the automation. Keep this screen's link until you see the success message, even if you switch apps or relaunch Still.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    LinkPrivacyNote()

                    HStack(spacing: 12) {
                        Button("Open Shortcuts") {
                            ShortcutsLinks.open(ShortcutsLinks.openShortcuts, fallback: nil)
                        }
                        .buttonStyle(.stillSecondary)
                        Button("Cancel", role: .destructive) {
                            LinkClipboard.clearCopiedLink(for: pending.id)
                            cards.cancelRegistration()
                            watchingID = nil
                        }
                        .buttonStyle(.stillSecondary)
                    }
                }
                .padding(24)
            }

            Button(copied ? "Copied" : "Copy NFC Link") {
                LinkClipboard.copy(pending.link, cardID: pending.id)
                copied = true
                Haptics.notify(.success)
                UIAccessibility.post(notification: .announcement, argument: "Link copied")
            }
            .buttonStyle(.stillPrimary)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                copied = false
            }
        }
    }

    private func stepBlock(number: Int, title: String, steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(number). \(title)")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            StepList(steps: steps)
        }
    }

    // MARK: Success

    private func success(_ card: NFCCard) -> some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 48, weight: .ultraLight))
                    .accessibilityHidden(true)
                Text("“\(card.displayName)” is registered")
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(card.isPrimary
                     ? "It's your primary card and every profile accepts it. You can change that per profile."
                     : "It's saved as a spare and every profile accepts it. You can change that per profile.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)
            .accessibilityElement(children: .combine)
            LinkPrivacyNote()
                .padding(.horizontal, 32)
                .padding(.top, 28)
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(.stillPrimary)
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
        }
    }
}

/// Reminds the user that the link itself can end a session.
struct LinkPrivacyNote: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "lock")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Anyone who opens this card's link can end a session, just like tapping the card. Still clears the link from your clipboard (it also expires after 30 minutes). Delete any other copy you pasted into Notes, Messages or elsewhere.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
