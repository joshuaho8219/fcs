import AppIntents
import Foundation

// Still is built with the iOS 26 SDK so the intent can declare `supportedModes`.
#if !compiler(>=6.2)
#error("Still requires Xcode 26 or later (Swift 6.2 / iOS 26 SDK).")
#endif

/// "Check Focus Block" — the action that the companion shortcut runs from an
/// App automation (When <app> Is Opened → Run Immediately).
///
/// Runs without bringing Still forward. It reads the persisted session on every
/// call and returns:
/// * `false` when focus is off, or when a profile filter is set and that
///   profile isn't the active one. Nothing else happens; the opened app stays.
/// * `true` after recording a one-time shield request for the active session.
///   The shortcut then runs Open App → Still, which shows `BlockedShieldView`.
///
/// It lives in the main app target so it shares `UserDefaults.standard` with the UI.
struct CheckFocusBlockIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Focus Block"

    static let description = IntentDescription(
        "Returns true while a Still focus session is running (and matches the profile, if you pick one). Use it in “Still – Check & Redirect”: If the result is true, Open App → Still.",
        categoryName: "Focus"
    )

    /// iOS 26+: always runs in the background and never brings Still forward
    /// itself. The companion shortcut's Open App step does that, without a prompt.
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }

    /// iOS 17–25 equivalent of `supportedModes = .background`.
    /// Deprecated in the iOS 26 SDK; kept for the older iOS versions Still supports.
    static let openAppWhenRun: Bool = false

    @Parameter(
        title: "Profile",
        description: "Leave empty to match every profile. Pick one for an automation that should only redirect during that profile."
    )
    var profile: ProfileEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Check focus block for \(\.$profile)")
    }

    init() {}

    init(profile: ProfileEntity?) {
        self.profile = profile
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let shouldRedirect = FocusBlockManager.shared.registerShieldRequest(profileFilter: profile?.id)
        return .result(value: shouldRedirect)
    }
}
