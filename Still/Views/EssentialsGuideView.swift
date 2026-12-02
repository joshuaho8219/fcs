import SwiftUI

/// Guides Essentials Only setup: pick what stays open, then select every
/// other app in the Shortcuts automation.
struct EssentialsGuideView: View {
    @Binding var profile: FocusProfile
    @State private var newEssential = ""

    var body: some View {
        Form {
            Section {
                Text("Choose the apps you want to keep reachable during \(profile.displayName). In Shortcuts you'll select every other app.")
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(allChoices, id: \.self) { app in
                    Toggle(app, isOn: Binding(
                        get: { profile.essentialApps.contains(app) },
                        set: { keep in
                            if keep {
                                if !profile.essentialApps.contains(app) { profile.essentialApps.append(app) }
                            } else {
                                profile.essentialApps.removeAll { $0 == app }
                            }
                        }
                    ))
                }
                HStack {
                    TextField("Add another app", text: $newEssential)
                        .submitLabel(.done)
                        .onSubmit(addCustom)
                    Button("Add", action: addCustom)
                        .disabled(newEssential.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Step 1 · Essentials to keep")
            } footer: {
                Text("Phone and emergency calling stay under iOS control either way.")
            }

            Section {
                StepList(steps: [
                    "Open Shortcuts → **Automation** → **+** → **App**.",
                    "Tap **Choose** and select every app you don't need, so leave out: **\(keptList)**.",
                    "Also leave out **Still** so the redirect can't loop.",
                    "Choose **Is Opened** and **Run Immediately**.",
                    "Tap **Next**, then run **\(ShortcutsLinks.companionShortcutName)** (or this profile's copy)."
                ])
                .padding(.vertical, 6)
                Button("Set up app automation") {
                    ShortcutsLinks.open(ShortcutsLinks.createAutomation)
                }
            } header: {
                Text("Step 2 · Select nonessential apps in Shortcuts")
            } footer: {
                Text("Apps you install later aren't added automatically. Add them to the automation when they appear. The selected app may show briefly before Still opens.")
            }
        }
        .navigationTitle("Essentials only")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var allChoices: [String] {
        var list = FocusProfile.commonEssentials
        for app in profile.essentialApps where !list.contains(app) { list.append(app) }
        return list
    }

    private var keptList: String {
        let kept = profile.essentialApps
        return kept.isEmpty ? "nothing" : kept.joined(separator: ", ")
    }

    private func addCustom() {
        let name = newEssential.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if !profile.essentialApps.contains(name) { profile.essentialApps.append(name) }
        newEssential = ""
    }
}
