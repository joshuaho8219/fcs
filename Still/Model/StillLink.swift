import Foundation

/// Builds and validates the `still://nfc?id=<UUID>` links that NFC cards open.
///
/// The physical card stores this URL (written with NFC Tools), and the paired
/// Shortcuts NFC automation opens the same URL. Still never reads NFC hardware
/// itself; it only receives the URL through `.onOpenURL`.
enum StillLink {
    static let scheme = "still"
    static let nfcHost = "nfc"
    static let idQueryName = "id"

    /// `still://nfc?id=<UUID>`
    static func nfcURL(for cardID: UUID) -> URL {
        // Built from a literal so the output is always exactly this shape.
        URL(string: "\(scheme)://\(nfcHost)?\(idQueryName)=\(cardID.uuidString)")!
    }

    /// Returns the card ID when `url` is a well-formed card link, otherwise `nil`.
    ///
    /// Accepted: scheme `still`, host `nfc`, no path/port/user/fragment, and a
    /// query consisting of exactly one `id` item holding a canonical 36-character UUID.
    static func cardID(from url: URL) -> UUID? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        guard components.scheme?.lowercased() == scheme,
              components.host?.lowercased() == nfcHost else { return nil }
        guard components.path.isEmpty || components.path == "/" else { return nil }
        guard components.user == nil,
              components.password == nil,
              components.port == nil,
              components.fragment == nil else { return nil }
        guard let items = components.queryItems,
              items.count == 1,
              let item = items.first,
              item.name == idQueryName,
              let value = item.value,
              value.count == 36,
              let id = UUID(uuidString: value) else { return nil }
        return id
    }
}
