import Foundation

enum Formatting {
    /// `MM:SS`, or `H:MM:SS` from one hour.
    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// Countdown display rounds up so it never shows 00:00 while time remains.
    static func countdown(_ remaining: TimeInterval) -> String {
        clock(remaining.rounded(.up))
    }

    /// "12 minutes, 5 seconds" for VoiceOver and messages.
    static func spokenDuration(_ interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = interval >= 3600 ? [.hour, .minute] : (interval >= 60 ? [.minute, .second] : [.second])
        formatter.maximumUnitCount = 2
        return formatter.string(from: max(0, interval.rounded(.up))) ?? ""
    }

    /// "25 min", "1 h 30 min".
    static func minutesLabel(_ minutes: Int) -> String {
        if minutes <= 0 { return "Off" }
        if minutes < 60 { return "\(minutes) min" }
        let h = minutes / 60
        let m = minutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    /// "1 hour", "36 hours", "2 days".
    static func hoursLabel(_ hours: Int) -> String {
        if hours >= 48 && hours % 24 == 0 { return "\(hours / 24) days" }
        if hours == 24 { return "24 hours" }
        return hours == 1 ? "1 hour" : "\(hours) hours"
    }

    /// "100 m", "1.5 km".
    static func distanceLabel(_ meters: Double) -> String {
        if meters <= 0 { return "Off" }
        // Rules are entered in meters, so they're shown in meters/kilometers in every locale.
        if meters < 1000 { return "\(Int(meters.rounded())) m" }
        let km = meters / 1000
        let formatted = km.formatted(.number.precision(.fractionLength(0...1)))
        return "\(formatted) km"
    }
}
