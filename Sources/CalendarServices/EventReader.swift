import CoreGraphics
import EventKit
import Foundation

/// Where events come from. Replaceable, so tests need nobody's calendar.
public protocol EventProviding: Sendable {
    /// Nil until the user has been asked.
    var isAllowed: Bool? { get }
    func requestAccess() async -> Bool
    func events(from start: Date, to end: Date) async -> [CalendarEvent]
    func calendars() async -> [CalendarSource]
}

/// Reads events from the calendars set up on this Mac. It never changes any.
public actor EventReader: EventProviding {
    private var store = EKEventStore()

    public init() {}

    public nonisolated var isAllowed: Bool? {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: true
        case .notDetermined: nil
        default: false
        }
    }

    public func requestAccess() async -> Bool {
        let granted = (try? await store.requestFullAccessToEvents()) ?? false
        // A store made before access was given stays empty.
        if granted { store = EKEventStore() }
        return granted
    }

    public func events(from start: Date, to end: Date) -> [CalendarEvent] {
        guard isAllowed == true else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap(Self.convert)
    }

    public func calendars() -> [CalendarSource] {
        guard isAllowed == true else { return [] }
        return store.calendars(for: .event)
            .map { CalendarSource(id: $0.calendarIdentifier, title: $0.title) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func convert(_ event: EKEvent) -> CalendarEvent? {
        guard event.status != .canceled, let start = event.startDate, let end = event.endDate, let calendar = event.calendar else { return nil }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let parts = calendar.cgColor?.converted(to: srgb, intent: .defaultIntent, options: nil)?.components ?? []
        return CalendarEvent(
            itemID: event.calendarItemIdentifier,
            calendarID: calendar.calendarIdentifier,
            title: event.title?.isEmpty == false ? event.title : "Event",
            start: start,
            end: end,
            isAllDay: event.isAllDay,
            color: parts.count >= 3 ? EventColor(red: parts[0], green: parts[1], blue: parts[2]) : EventColor(red: 0.6, green: 0.6, blue: 0.6),
            link: MeetingLink.find(url: event.url, location: event.location, notes: event.notes),
            isDeclined: event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined,
            isSubscribed: calendar.type == .subscription || calendar.type == .birthday
        )
    }
}
