import SwiftUI

struct CardsView: View {
    @Environment(CardStore.self) private var cards
    @Environment(ProfileStore.self) private var profiles
    @Environment(FocusBlockManager.self) private var focus
    @State private var cardToDelete: NFCCard?

    private var locked: Bool { focus.isFocusBlockingActive }

    var body: some View {
        NavigationStack {
            List {
                if let pending = cards.pending {
                    Section("Waiting for tap") {
                        NavigationLink {
                            CardRegistrationView()
                        } label: {
                            HStack(spacing: 12) {
                                ProgressView()
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pending.name)
                                    Text("Registration in progress").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section {
                    if cards.cards.isEmpty {
                        Text("No cards yet. Add a primary card for your front door, then spares if you like.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(cards.cards) { card in
                        CardRow(card: card)
                            .swipeActions(edge: .trailing) {
                                if !locked {
                                    Button("Remove", role: .destructive) { cardToDelete = card }
                                }
                            }
                            .swipeActions(edge: .leading) {
                                if !locked && !card.isPrimary {
                                    Button("Make primary") { cards.makePrimary(card.id) }
                                        .tint(.gray)
                                }
                            }
                            .contextMenu {
                                if !locked {
                                    if !card.isPrimary {
                                        Button("Make primary") { cards.makePrimary(card.id) }
                                    }
                                    Button("Remove", role: .destructive) { cardToDelete = card }
                                }
                            }
                    }
                } header: {
                    Text("Registered cards")
                } footer: {
                    Text(locked
                         ? "Cards can't be added or removed during a focus session."
                         : "Swipe a card to remove it or make it primary. Removing a card here doesn't delete its Shortcuts automation. A card's link works like the card itself, so don't keep copies of it outside the card and its automation.")
                }

                if cards.pending == nil {
                    Section {
                        NavigationLink {
                            CardRegistrationView()
                        } label: {
                            Label(cards.cards.isEmpty ? "Add primary card" : "Add spare card", systemImage: "plus")
                        }
                        .disabled(locked)
                    }
                }
            }
            .navigationTitle("Cards")
            .confirmationDialog(
                "Remove \(cardToDelete?.displayName ?? "card")?",
                isPresented: Binding(get: { cardToDelete != nil }, set: { if !$0 { cardToDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Remove card", role: .destructive) {
                    guard let card = cardToDelete, !focus.isFocusBlockingActive else { return }
                    cards.delete(card.id)
                    profiles.removeCardFromAllProfiles(card.id)
                    cardToDelete = nil
                }
            } message: {
                Text("Its link will be ignored. Also delete its NFC automation in Shortcuts.")
            }
        }
    }
}

private struct CardRow: View {
    let card: NFCCard

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(card.displayName).font(.headline)
                if card.isPrimary {
                    Text("Primary")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .overlay(Capsule().strokeBorder(Color(uiColor: .separator)))
                }
            }
            Text("Registered \(card.registeredAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}
