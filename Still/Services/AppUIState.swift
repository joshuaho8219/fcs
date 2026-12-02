import Observation
import SwiftUI
import UIKit

enum AppTab: Hashable {
    case focus, profiles, cards, settings
}

/// A short message shown as a banner above the current screen.
struct Notice: Identifiable {
    enum Kind {
        case success, info, warning, progress
    }

    let id = UUID()
    var kind: Kind
    var title: String
    var message: String
    var actionTitle: String?
    var action: (@MainActor () -> Void)?
}

/// UI state that non-view code (URL handling, intents) needs to drive.
@MainActor
@Observable
final class AppUIState {
    static let shared = AppUIState()

    var selectedTab: AppTab = .focus
    var showScanInstructions = false
    private(set) var notice: Notice?

    func post(_ notice: Notice) {
        self.notice = notice
        let spoken = notice.message.isEmpty ? notice.title : "\(notice.title). \(notice.message)"
        UIAccessibility.post(notification: .announcement, argument: spoken)
        switch notice.kind {
        case .success: Haptics.notify(.success)
        case .warning: Haptics.notify(.warning)
        case .info, .progress: break
        }
    }

    func dismissNotice(id: UUID? = nil) {
        guard id == nil || notice?.id == id else { return }
        notice = nil
    }

    /// Clears sheets that would hide the result of a card tap.
    func prepareForCardResult() {
        showScanInstructions = false
        selectedTab = .focus
    }
}

enum Haptics {
    static let storageKey = "hapticsEnabled"

    @MainActor
    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    @MainActor
    static func tap() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: storageKey) as? Bool ?? true
    }
}

enum AppearancePreference: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearancePreference"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
