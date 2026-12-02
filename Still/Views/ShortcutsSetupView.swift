import SwiftUI

/// Onboarding for the companion shortcut and the app-opening automation.
struct ShortcutsSetupView: View {
    @AppStorage(SetupFlags.shortcutSetupConfirmed) private var confirmed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                companionShortcut
                Divider()
                appAutomation
                Divider()
                notes
                Toggle("I've added both", isOn: $confirmed)
                    .font(.headline)
            }
            .padding(24)
        }
        .navigationTitle("Shortcuts setup")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: 1. Companion shortcut

    private var companionShortcut: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow("Step 1")
            Text("Add companion shortcut")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text("Name it exactly **\(ShortcutsLinks.companionShortcutName)**. It contains:")
                .foregroundStyle(.secondary)

            ShortcutActionsPreview()

            if let iCloudURL = ShortcutsLinks.companionShortcutICloudURL {
                Button("Add companion shortcut") {
                    ShortcutsLinks.open(iCloudURL, fallback: ShortcutsLinks.createShortcut)
                }
                .buttonStyle(.stillPrimary)
            } else {
                StepList(steps: [
                    "Tap **Create shortcut** and name it **\(ShortcutsLinks.companionShortcutName)**.",
                    "Search for **Check Focus Block** (from Still) and add it. Leave Profile empty to match every profile.",
                    "Add **If**. Set the input to **Check Focus Block** and the condition to **is true**.",
                    "Inside If, add **Open App** and choose **Still**.",
                    "Leave **Otherwise** empty, then tap **Done**."
                ])
                Button("Create shortcut") {
                    ShortcutsLinks.open(ShortcutsLinks.createShortcut)
                }
                .buttonStyle(.stillPrimary)
                Text("iOS doesn't let apps add actions to a new shortcut, so this opens an empty one for you to fill in. It takes about a minute, once.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 2. App automation

    private var appAutomation: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow("Step 2")
            Text("Set up app automation")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            StepList(steps: [
                "In Shortcuts, open **Automation** → **+** → **App**.",
                "Tap **Choose** and select **all** the distracting apps at once. One automation covers every app you select. Don't select **Still**, or the redirect would loop.",
                "Choose **Is Opened** and **Run Immediately** (not Run After Confirmation). Turn **Notify When Run** off.",
                "Tap **Next** and pick **\(ShortcutsLinks.companionShortcutName)**."
            ])
            Text("With Run Immediately, iOS opens Still without asking. You can add or remove apps later by editing this automation. iOS doesn't let apps choose these apps or create the automation for you.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Set up app automation") {
                ShortcutsLinks.open(ShortcutsLinks.createAutomation, fallback: ShortcutsLinks.openShortcuts)
            }
            .buttonStyle(.stillSecondary)
            Button("Open Shortcuts") {
                ShortcutsLinks.open(ShortcutsLinks.openShortcuts, fallback: nil)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Notes

    private var notes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow("Good to know")
            noteRow("Selective profiles redirect the apps you pick. For Essentials only, select every app except your essentials.")
            noteRow("For different app lists per profile, make profile-specific copies of the shortcut and automation (see a profile's settings).")
            noteRow("The selected app may appear briefly before Still opens. When focus is off, the check returns false and the app stays in front.")
            noteRow("You stay in control: automations can always be edited or deleted in Shortcuts.")
        }
    }

    private func noteRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("—").foregroundStyle(.tertiary).accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A visual of the companion shortcut's actions.
struct ShortcutActionsPreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            actionRow("Check Focus Block", detail: "Still", indent: 0)
            Divider()
            actionRow("If", detail: "Check Focus Block is true", indent: 0)
            Divider()
            actionRow("Open App", detail: "Still", indent: 1)
            Divider()
            actionRow("Otherwise", detail: "leave empty", indent: 0)
            Divider()
            actionRow("End If", detail: nil, indent: 0)
        }
        .padding(.horizontal, 16)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color(uiColor: .separator), lineWidth: 0.5)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Actions: Check Focus Block. If the result is true, Open App Still. Otherwise, nothing. End If.")
    }

    private func actionRow(_ title: String, detail: String?, indent: Int) -> some View {
        HStack {
            Text(title).font(.body.weight(.medium))
            Spacer()
            if let detail {
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.leading, CGFloat(indent) * 20)
        .padding(.vertical, 12)
    }
}
