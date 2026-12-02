import SwiftUI

@main
struct StillApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(FocusBlockManager.shared)
                .environment(ProfileStore.shared)
                .environment(CardStore.shared)
                .environment(AppUIState.shared)
                .environment(FocusStarter.shared)
                .environment(NFCActionHandler.shared)
                // Cold and warm launches from a card tap (or a manually opened link).
                .onOpenURL { url in
                    NFCActionHandler.shared.handle(url: url)
                }
        }
    }
}
