import SwiftUI

// MARK: Buttons

/// The one prominent action on a screen: solid primary-color capsule.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 20)
            .foregroundStyle(isEnabled ? Color(uiColor: .systemBackground) : Color(uiColor: .secondaryLabel))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isEnabled ? Color.primary : Color(uiColor: .tertiarySystemFill))
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Secondary actions: hairline outline.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(uiColor: .separator), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var stillPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var stillSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

// MARK: Text

/// Small uppercase label above a group.
struct Eyebrow: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.medium))
            .tracking(1.2)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A label/value line used in rule summaries.
struct RuleRow: View {
    let systemImage: String
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: systemImage)
                .font(.body.weight(.light))
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.body)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// Numbered instructions.
struct StepList: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 18, alignment: .trailing)
                    Text(LocalizedStringKey(step)) // Allows **bold** in step text.
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(index + 1). \(step.replacingOccurrences(of: "**", with: ""))")
            }
        }
    }
}

// MARK: Session clock

/// Large monospaced timer computed from persisted timestamps, so it's correct after relaunch.
struct SessionClock: View {
    let session: ActiveSession
    var compact = false

    @ScaledMetric(relativeTo: .largeTitle) private var largeSize: CGFloat = 72
    @ScaledMetric(relativeTo: .title) private var compactSize: CGFloat = 44

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let remaining = session.remaining(at: now)
            let counting = remaining > 0
            VStack(spacing: 6) {
                Text(counting ? "Remaining" : "Elapsed")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(counting ? Formatting.countdown(remaining) : Formatting.clock(session.elapsed(at: now)))
                    .font(.system(size: compact ? compactSize : largeSize, weight: .thin, design: .monospaced))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(counting
                ? "\(Formatting.spokenDuration(remaining)) remaining"
                : "\(Formatting.spokenDuration(session.elapsed(at: now))) elapsed")
            .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

// MARK: Notice banner

struct NoticeBanner: View {
    @Environment(AppUIState.self) private var ui

    var body: some View {
        if let notice = ui.notice {
            HStack(alignment: .top, spacing: 12) {
                icon(for: notice.kind)
                    .font(.body.weight(.medium))
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.title).font(.subheadline.weight(.semibold))
                    if !notice.message.isEmpty {
                        Text(notice.message)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let title = notice.actionTitle, let action = notice.action {
                        Button(title) { action() }
                            .font(.subheadline.weight(.semibold))
                            .padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
                if notice.kind != .progress {
                    Button {
                        ui.dismissNotice(id: notice.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44, alignment: .topTrailing)
                    }
                    .accessibilityLabel("Dismiss")
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color(uiColor: .separator), lineWidth: 0.5)
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .task(id: notice.id) {
                // Success and info clear themselves; warnings stay until dismissed.
                guard notice.kind == .success || notice.kind == .info else { return }
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                ui.dismissNotice(id: notice.id)
            }
        }
    }

    @ViewBuilder
    private func icon(for kind: Notice.Kind) -> some View {
        switch kind {
        case .success: Image(systemName: "checkmark.circle")
        case .info: Image(systemName: "info.circle")
        case .warning: Image(systemName: "exclamationmark.circle")
        case .progress: ProgressView()
        }
    }
}
