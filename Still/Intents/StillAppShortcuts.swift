import AppIntents

/// Makes Check Focus Block easy to find in the Shortcuts action list.
struct StillAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckFocusBlockIntent(),
            phrases: [
                "Check \(.applicationName) focus block",
                "Is \(.applicationName) blocking apps"
            ],
            shortTitle: "Check Focus Block",
            systemImageName: "hand.raised"
        )
    }
}
