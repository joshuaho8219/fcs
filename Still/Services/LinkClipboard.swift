import Foundation
import UIKit
import UniformTypeIdentifiers

/// Copies a card link for registration and keeps it from lingering on the clipboard.
///
/// Still never reads clipboard contents, which would trigger iOS's paste prompt.
/// It only compares `UIPasteboard.changeCount` with the value recorded right
/// after copying: if they match, nothing else has been copied since, so the
/// clipboard still holds Still's link.
@MainActor
enum LinkClipboard {
    /// The copied link expires from the clipboard after this, even if Still never clears it.
    static let lifetime: TimeInterval = 30 * 60

    static let storageKey = "copiedNFCLinkRecord"

    struct Record: Codable, Equatable {
        var cardID: UUID
        var changeCount: Int
        var copiedAt: Date
    }

    /// Copies `link` on this iPhone only (no Universal Clipboard), with an expiry.
    static func copy(_ link: URL,
                     cardID: UUID,
                     pasteboard: UIPasteboard = .general,
                     defaults: UserDefaults = .standard,
                     now: Date = Date()) {
        pasteboard.setItems(
            [[UTType.plainText.identifier: link.absoluteString]],
            options: [.localOnly: true, .expirationDate: now.addingTimeInterval(lifetime)]
        )
        save(Record(cardID: cardID, changeCount: pasteboard.changeCount, copiedAt: now), defaults: defaults)
    }

    /// True when the clipboard still holds the link Still copied for `cardID`.
    static func holdsCopiedLink(for cardID: UUID,
                                pasteboard: UIPasteboard = .general,
                                defaults: UserDefaults = .standard,
                                now: Date = Date()) -> Bool {
        guard let record = load(defaults: defaults),
              record.cardID == cardID,
              now.timeIntervalSince(record.copiedAt) < lifetime else { return false }
        return pasteboard.changeCount == record.changeCount
    }

    /// Clears the clipboard if it still holds Still's copied link (for `cardID`,
    /// or for any card when `nil`). Anything copied later is left alone.
    static func clearCopiedLink(for cardID: UUID? = nil,
                                pasteboard: UIPasteboard = .general,
                                defaults: UserDefaults = .standard) {
        guard let record = load(defaults: defaults) else { return }
        guard cardID == nil || record.cardID == cardID else { return }
        if pasteboard.changeCount == record.changeCount {
            pasteboard.items = []
        }
        defaults.removeObject(forKey: storageKey)
    }

    private static func load(defaults: UserDefaults) -> Record? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(Record.self, from: data)
    }

    private static func save(_ record: Record, defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
