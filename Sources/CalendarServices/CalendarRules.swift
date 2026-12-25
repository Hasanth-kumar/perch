import Foundation

public struct CalendarSettings: Equatable, Sendable {
    /// How long before an event its countdown appears.
    public var lead: TimeInterval = 30 * 60
    public var hiddenCalendars: Set<String> = []
    public var showsDeclined = false
    public var showsSubscribed = true

    public init() {}
}

/// Decides which event is on the island, and when to look again. Pure.
public struct CalendarRules: Sendable {
    public enum Phase: Equatable, Sendable { case upcoming, ongoing }

    public struct Highlight: Equatable, Sendable {
        public var event: CalendarEvent
        public var phase: Phase
    }

    public var settings: CalendarSettings

    /// An event about to start matters more than one that is running.
    static let imminent: TimeInterval = 10 * 60
    /// A whole-day workshop should not fill the island all day.
    static let longEvent: TimeInterval = 3 * 3600
    static let longEventShownFor: TimeInterval = 15 * 60

    public init(settings: CalendarSettings = CalendarSettings()) {
        self.settings = settings
    }

    /// Whether the event belongs in the month view.
    public func isVisible(_ event: CalendarEvent) -> Bool {
        !settings.hiddenCalendars.contains(event.calendarID)
            && (settings.showsDeclined || !event.isDeclined)
            && (settings.showsSubscribed || !event.isSubscribed)
    }

    private func canHighlight(_ event: CalendarEvent) -> Bool {
        isVisible(event) && !event.isAllDay && !event.isDeclined && event.end > event.start
    }

    /// When a running event leaves the island.
    private func shownUntil(_ event: CalendarEvent) -> Date {
        event.end.timeIntervalSince(event.start) > Self.longEvent ? event.start + Self.longEventShownFor : event.end
    }

    public func highlight(in events: [CalendarEvent], at now: Date) -> Highlight? {
        let candidates = events.filter(canHighlight)
        let upcoming = candidates
            .filter { $0.start > now && $0.start.timeIntervalSince(now) <= settings.lead }
            .min { ($0.start, $0.title) < ($1.start, $1.title) }
        let ongoing = candidates
            .filter { $0.start <= now && now < shownUntil($0) }
            .max { ($0.start, $1.title) < ($1.start, $0.title) }
        if let upcoming, ongoing == nil || upcoming.start.timeIntervalSince(now) <= Self.imminent {
            return Highlight(event: upcoming, phase: .upcoming)
        }
        return ongoing.map { Highlight(event: $0, phase: .ongoing) }
    }

    /// The next moment `highlight` could give a different answer. Nothing needs to run before it.
    public func nextChange(in events: [CalendarEvent], after now: Date) -> Date? {
        events.filter(canHighlight)
            .flatMap { [$0.start - settings.lead, $0.start - Self.imminent, $0.start, shownUntil($0), $0.end] }
            .filter { $0 > now }
            .min()
    }
}

/// Days for the month view.
public enum MonthGrid {
    /// Six weeks, so the view never changes height.
    public static func days(for month: Date, calendar: Calendar) -> [Date] {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let first = calendar.dateInterval(of: .weekOfMonth, for: start)?.start else { return [] }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    /// Lists each event under every day it touches, all-day events first.
    public static func byDay(_ events: [CalendarEvent], calendar: Calendar) -> [Date: [CalendarEvent]] {
        var result: [Date: [CalendarEvent]] = [:]
        for event in events {
            var day = calendar.startOfDay(for: event.start)
            // An event that ends at midnight does not touch the next day.
            let last = calendar.startOfDay(for: event.end > event.start ? event.end - 1 : event.end)
            var guardrail = 0
            while day <= last, guardrail < 400 {
                result[day, default: []].append(event)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
                guardrail += 1
            }
        }
        return result.mapValues { events in
            events.sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                return ($0.start, $0.title) < ($1.start, $1.title)
            }
        }
    }
}

/// Links that open an event or a day in a calendar app.
public enum CalendarLink {
    public enum App: String, CaseIterable, Sendable {
        case apple, fantastical, notion

        public var name: String {
            switch self {
            case .apple: "Calendar"
            case .fantastical: "Fantastical"
            case .notion: "Notion Calendar"
            }
        }

        public var bundleIdentifier: String {
            switch self {
            case .apple: "com.apple.iCal"
            case .fantastical: "com.flexibits.fantastical2.mac"
            case .notion: "com.cron.electron"
            }
        }
    }

    /// Nil when the app has no documented link, and should just be opened.
    public static func url(for event: CalendarEvent, in app: App, calendar: Calendar) -> URL? {
        switch app {
        case .apple:
            event.itemID.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
                .flatMap { URL(string: "ical://ekevent/\($0)?method=show&options=more") }
        case .fantastical: url(for: event.start, in: app, calendar: calendar)
        case .notion: nil
        }
    }

    public static func url(for day: Date, in app: App, calendar: Calendar) -> URL? {
        guard app == .fantastical else { return nil }
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return URL(string: String(format: "x-fantastical://date/%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0))
    }
}
