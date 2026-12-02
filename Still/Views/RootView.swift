import SwiftUI

struct RootView: View {
    @Environment(FocusBlockManager.self) private var focus
    @Environment(CardStore.self) private var cards
    @Environment(AppUIState.self) private var ui
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .system

    var body: some View {
        @Bindable var ui = ui

        TabView(selection: $ui.selectedTab) {
            HomeView()
                .tabItem { Label("Focus", systemImage: "circle.dashed") }
                .tag(AppTab.focus)
            ProfilesView()
                .tabItem { Label("Profiles", systemImage: "list.bullet") }
                .tag(AppTab.profiles)
            CardsView()
                .tabItem { Label("Cards", systemImage: "wave.3.right") }
                .tag(AppTab.cards)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .tint(.primary)
        .overlay(alignment: .top) { NoticeBanner() }
        .fullScreenCover(isPresented: shieldIsPresented) {
            BlockedShieldView()
        }
        .preferredColorScheme(appearance.colorScheme)
        // Cold launch.
        .task { refreshAndConsume() }
        // Foreground entry (Open App → Still from the companion shortcut).
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshAndConsume() }
        }
        // A new request while Still is already open.
        .onChange(of: focus.shouldShowBlockedScreen) { _, requested in
            if requested, scenePhase == .active { focus.consumeShieldRequest() }
        }
    }

    private var shieldIsPresented: Binding<Bool> {
        Binding(
            get: { focus.presentedShieldSessionID != nil && focus.isFocusBlockingActive },
            set: { presented in if !presented { focus.dismissShield() } }
        )
    }

    private func refreshAndConsume() {
        cards.reload()
        if focus.completeEmergencyEndIfDue() {
            ui.post(EmergencyEndNotice.ended())
        }
        focus.consumeShieldRequest() // Reloads persisted state first.
    }
}
