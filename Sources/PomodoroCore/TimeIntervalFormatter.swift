import Foundation

/// Parses durations such as `100` (seconds) or `10m` (minutes), as the CLI accepts them.
public final class TimeIntervalFormatter {
    private let formatter: DateComponentsFormatter

    public init() {
        formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.zeroFormattingBehavior = .dropAll
        formatter.allowedUnits = [.minute, .second]
    }

    public func string(from timeInterval: TimeInterval) -> String? {
        let components = DateComponents(second: Int(timeInterval))
        return formatter.string(from: components)
    }

    public func timeInterval(from timeIntervalString: String) -> TimeInterval? {
        let normalizedInput = timeIntervalString.replacingOccurrences(
            of: "[^0-9m]+",
            with: "",
            options: .regularExpression
        )

        switch normalizedInput.last {
        case .none:
            return nil
        case "m":
            guard let minutesDuration = Double(normalizedInput.dropLast()) else {
                return nil
            }
            return minutesDuration * Double(60.0)
        default:
            guard let secondsDuration = Double(normalizedInput) else {
                return nil
            }
            return secondsDuration
        }
    }
}

/// Formats durations for display.
public enum DurationText {
    /// A countdown clock: `18:42`, or `1:02:03` past an hour. Rounds up, so a timer never shows 00:00 early.
    public static func clock(_ interval: TimeInterval) -> String {
        guard interval.isFinite else { return "∞" }
        let total = Int(interval.rounded(.up))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// Elapsed time as the CLI shows it for open-ended sessions: `5m 23s`, `1h 2m 3s`.
    public static func elapsed(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours)h \(minutes)m \(seconds)s" }
        if minutes > 0 { return "\(minutes)m \(seconds)s" }
        return "\(seconds)s"
    }

    /// A total such as `2 h 05` or `45 min`.
    public static func total(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        if minutes >= 60 {
            return String(format: "%d h %02d", minutes / 60, minutes % 60)
        }
        return "\(minutes) min"
    }
}
