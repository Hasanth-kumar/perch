import Foundation

public struct ActivityID: Hashable, Sendable {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

/// Higher priorities are shown first.
public enum ActivityPriority: Int, Sendable, Comparable {
    /// Only seen when the island is opened. It never widens the notch by itself.
    case ambient
    case utility, calendar, media, pinned

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// What the island shows for an activity when it is open.
public enum ActivityPanel: Sendable {
    case overview, player, calendar
}

public struct ActivityTint: Equatable, Sendable {
    public var red, green, blue: Double
    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// Something that stays in the island until it ends, such as music.
public struct Activity: Equatable, Sendable, Identifiable {
    public var id: ActivityID
    public var priority: ActivityPriority
    public var title: String
    public var symbolName: String
    /// Very short text such as "12m", for when two activities share the island.
    public var value: String?
    public var panel: ActivityPanel
    /// Counts down to this moment, in place of `value`.
    public var countdown: Date?
    /// Shown as progress along the line.
    public var timeline: ClosedRange<Date>?
    public var tint: ActivityTint?

    public init(
        id: ActivityID, priority: ActivityPriority, title: String, symbolName: String, value: String? = nil,
        panel: ActivityPanel = .overview, countdown: Date? = nil, timeline: ClosedRange<Date>? = nil, tint: ActivityTint? = nil
    ) {
        self.id = id
        self.priority = priority
        self.title = title
        self.symbolName = symbolName
        self.value = value
        self.panel = panel
        self.countdown = countdown
        self.timeline = timeline
        self.tint = tint
    }
}

/// Something that shows briefly and leaves by itself, such as a volume change.
public struct TransientEvent: Equatable, Sendable {
    public enum Rank: Int, Sendable, Comparable {
        case notification, hud

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// Events with the same key replace each other instead of queueing.
    public var key: String
    public var rank: Rank
    public var title: String
    public var symbolName: String
    /// Short text such as "64%", shown opposite the symbol.
    public var value: String?
    /// From 0 to 1, when the event has a level to show.
    public var level: Double?
    public var tone: Tone
    /// Names need more room than a symbol and a number.
    public var showsTitle: Bool
    public var duration: Duration

    public enum Tone: Sendable { case neutral, positive, warning }

    public init(
        key: String, rank: Rank, title: String, symbolName: String,
        value: String? = nil, level: Double? = nil, tone: Tone = .neutral, showsTitle: Bool = false, duration: Duration = .seconds(2)
    ) {
        self.key = key
        self.rank = rank
        self.title = title
        self.symbolName = symbolName
        self.value = value
        self.level = level.map { min(max($0, 0), 1) }
        self.tone = tone
        self.showsTitle = showsTitle
        self.duration = duration
    }
}
