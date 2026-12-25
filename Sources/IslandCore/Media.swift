import Foundation

/// A position that moves by itself, so nothing has to report it every second.
public struct PlaybackPosition: Equatable, Sendable {
    public var elapsed: TimeInterval
    /// When `elapsed` was true.
    public var date: Date
    /// Seconds of audio per second. 0 while paused.
    public var rate: Double

    public init(elapsed: TimeInterval, date: Date, rate: Double) {
        self.elapsed = elapsed
        self.date = date
        self.rate = rate
    }

    public func elapsed(at now: Date, duration: TimeInterval?) -> TimeInterval {
        let value = max(elapsed + now.timeIntervalSince(date) * rate, 0)
        return duration.map { min(value, $0) } ?? value
    }
}

/// Raw values are MediaRemote's.
public enum RepeatMode: Int, Sendable {
    case off = 1, one = 2, all = 3

    public var next: RepeatMode {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}

public enum MediaCommand: Equatable, Sendable {
    case togglePlayPause, next, previous
    /// A fraction of the track, from 0 to 1.
    case seek(Double)
    /// Seconds, negative to go back.
    case skip(TimeInterval)
    case toggleShuffle, cycleRepeat
    case openSource
}
