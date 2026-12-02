import Foundation
import UIKit

/// Deep links into the Shortcuts app and the companion shortcut's details.
enum ShortcutsLinks {
    static let companionShortcutName = "Still – Check & Redirect"

    static func profileShortcutName(_ profileName: String) -> String {
        "\(companionShortcutName) (\(profileName))"
    }

    static let createShortcut = URL(string: "shortcuts://create-shortcut")!
    static let createAutomation = URL(string: "shortcuts://create-automation")!
    static let openShortcuts = URL(string: "shortcuts://")!

    /// An iCloud link (https://www.icloud.com/shortcuts/…) for the companion shortcut.
    /// Set `StillCompanionShortcutURL` in Info.plist after you share your own copy.
    /// Empty by default, so the app shows the manual actions and Create shortcut.
    static var companionShortcutICloudURL: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "StillCompanionShortcutURL") as? String,
              let url = URL(string: raw.trimmingCharacters(in: .whitespaces)),
              url.scheme == "https",
              url.host?.hasSuffix("icloud.com") == true else { return nil }
        return url
    }

    /// Opens `url`, falling back to the Shortcuts home screen if iOS refuses it.
    @MainActor
    static func open(_ url: URL, fallback: URL? = openShortcuts) {
        Task { @MainActor in
            let opened = await UIApplication.shared.open(url)
            if !opened, let fallback, fallback != url {
                _ = await UIApplication.shared.open(fallback)
            }
        }
    }

    @MainActor
    static func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        Task { @MainActor in _ = await UIApplication.shared.open(url) }
    }
}
