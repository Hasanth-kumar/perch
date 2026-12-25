import Foundation

/// Short text for the time until something, such as "12m" or "1h 5m".
public enum Countdown {
    /// Rounds up, so "1m" stays until the moment itself.
    public static func minutes(from now: Date, to target: Date) -> Int {
        max(Int((target.timeIntervalSince(now) / 60 - 0.0001).rounded(.up)), 0)
    }

    public static func text(from now: Date, to target: Date) -> String {
        let minutes = minutes(from: now, to: target)
        if minutes == 0 { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        return minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
    }

    /// The next moment `text` changes, or nil once the target has passed.
    public static func nextChange(after now: Date, to target: Date) -> Date? {
        let minutes = minutes(from: now, to: target)
        return minutes == 0 ? nil : target - Double(minutes - 1) * 60
    }
}
