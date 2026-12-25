import Foundation
import Testing
@testable import CalendarServices

private let now = Date(timeIntervalSince1970: 1_797_400_000)
private func event(_ title: String, _ startMinutes: Double, _ length: Double = 30, allDay: Bool = false, calendar: String = "work", declined: Bool = false, subscribed: Bool = false) -> CalendarEvent {
    CalendarEvent(
        itemID: title, calendarID: calendar, title: title, start: now + startMinutes * 60, end: now + (startMinutes + length) * 60,
        isAllDay: allDay, isDeclined: declined, isSubscribed: subscribed
    )
}

@Suite struct CalendarRulesTests {
    private func title(_ events: [CalendarEvent], after minutes: Double = 0, _ change: (inout CalendarSettings) -> Void = { _ in }) -> String? {
        var settings = CalendarSettings()
        change(&settings)
        return CalendarRules(settings: settings).highlight(in: events, at: now + minutes * 60)?.event.title
    }

    @Test func appearsHalfAnHourBefore() {
        let events = [event("Review", 45)]
        #expect(title(events) == nil)
        #expect(title(events, after: 14.9) == nil)
        #expect(title(events, after: 15) == "Review")
        #expect(title(events, after: 0) { $0.lead = 3600 } == "Review")
    }

    @Test func goesThroughItsPhases() {
        let rules = CalendarRules(), events = [event("Review", 10)]
        #expect(rules.highlight(in: events, at: now)?.phase == .upcoming)
        #expect(rules.highlight(in: events, at: now + 600)?.phase == .ongoing)
        #expect(rules.highlight(in: events, at: now + 2399)?.phase == .ongoing)
        #expect(rules.highlight(in: events, at: now + 2400) == nil)
    }

    @Test func theNextOneWinsOnlyWhenItIsClose() {
        let events = [event("Now", -5, 60), event("Next", 20)]
        #expect(title(events) == "Now")
        #expect(title(events, after: 10) == "Next")
        #expect(title(events, after: 51) == "Now")
    }

    @Test func overlappingEventsShowTheLatest() {
        #expect(title([event("First", -30, 60), event("Second", -10, 60)]) == "Second")
    }

    @Test func aWholeDayWorkshopLeavesAfterAWhile() {
        let events = [event("Workshop", 0, 480)]
        #expect(title(events, after: 14) == "Workshop")
        #expect(title(events, after: 15) == nil)
    }

    @Test func someEventsAreNeverShown() {
        #expect(title([event("Holiday", 0, 1440, allDay: true)]) == nil)
        #expect(title([event("Declined", 5, declined: true)]) == nil)
        #expect(title([event("Declined", 5, declined: true)]) { $0.showsDeclined = true } == nil)
        #expect(title([event("Reminder", 5, 0)]) == nil)
        #expect(title([event("Private", 5, calendar: "home")]) { $0.hiddenCalendars = ["home"] } == nil)
        #expect(title([event("Match", 5, subscribed: true)]) { $0.showsSubscribed = false } == nil)
    }

    /// Between two of the announced moments, nothing may change. Otherwise the island would be late.
    @Test func announcesEveryMomentThatMatters() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let events = (0..<Int.random(in: 1...6, using: &random)).map {
                event("E\($0)", Double.random(in: -300...300, using: &random).rounded(), Double.random(in: 0...400, using: &random).rounded())
            }
            let rules = CalendarRules()
            var time = now
            for _ in 0..<40 {
                guard let next = rules.nextChange(in: events, after: time) else { break }
                #expect(next > time)
                let atStart = rules.highlight(in: events, at: time)
                for part in [0.25, 0.5, 0.99] {
                    #expect(rules.highlight(in: events, at: time + next.timeIntervalSince(time) * part) == atStart)
                }
                time = next
            }
        }
    }

    @Test func repeatingEventsAreSeparate() {
        let a = CalendarEvent(itemID: "x", title: "Class", start: now, end: now + 60)
        let b = CalendarEvent(itemID: "x", title: "Class", start: now + 86400, end: now + 86460)
        #expect(a.id != b.id)
    }
}

@Suite struct MonthGridTests {
    private func calendar(_ zone: String, first: Int = 2) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        c.firstWeekday = first
        return c
    }

    @Test(arguments: ["Asia/Kolkata", "Europe/London", "America/New_York", "America/Sao_Paulo", "Africa/Cairo", "Pacific/Apia"])
    func alwaysSixFullWeeks(zone: String) {
        for first in [1, 2, 7] {
            let c = calendar(zone, first: first)
            for month in 1...12 {
                let date = c.date(from: DateComponents(year: 2026, month: month, day: 15))!
                let days = MonthGrid.days(for: date, calendar: c)
                #expect(days.count == 42 && Set(days).count == 42)
                #expect(c.component(.weekday, from: days[0]) == first)
                #expect(days.allSatisfy { c.isDate($0, inSameDayAs: c.startOfDay(for: $0)) })
                let inMonth = days.filter { c.component(.month, from: $0) == month }
                #expect(inMonth.count == c.range(of: .day, in: .month, for: date)!.count)
            }
        }
    }

    @Test func longEventsAppearOnEveryDay() {
        let c = calendar("Europe/London")
        func at(_ day: Int, _ hour: Int) -> Date { c.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }
        let trip = CalendarEvent(itemID: "trip", title: "Trip", start: at(3, 18), end: at(6, 9))
        let night = CalendarEvent(itemID: "night", title: "Night", start: at(8, 20), end: at(9, 0))
        let day = CalendarEvent(itemID: "day", title: "All day", start: at(3, 0), end: at(4, 0), isAllDay: true)
        let days = MonthGrid.byDay([trip, night, day], calendar: c)
        #expect(days[at(3, 0)]?.map(\.title) == ["All day", "Trip"])
        #expect([4, 5, 6].allSatisfy { days[at($0, 0)]?.map(\.title) == ["Trip"] })
        #expect(days[at(7, 0)] == nil)
        // Ending at midnight does not touch the next day.
        #expect(days[at(8, 0)]?.count == 1 && days[at(9, 0)] == nil)
    }
}

@Suite struct LinkTests {
    @Test(arguments: [
        "https://us02web.zoom.us/j/123456789?pwd=abc", "https://meet.google.com/abc-defg-hij", "https://teams.microsoft.com/l/meetup-join/x",
        "https://facetime.apple.com/join#v=1", "https://company.webex.com/meet/someone",
    ])
    func findsCalls(link: String) {
        #expect(MeetingLink.find(url: URL(string: link), location: nil, notes: nil)?.absoluteString == link)
        #expect(MeetingLink.find(url: nil, location: link, notes: nil) != nil)
        #expect(MeetingLink.find(url: URL(string: "https://example.com"), location: "Room 4", notes: "Agenda https://example.com/a\nJoin: \(link) thanks") != nil)
    }

    @Test(arguments: [
        "https://example.com/zoom.us", "https://notzoom.us/j/1", "https://zoom.us/", "https://zoom.us.evil.example/j/1", "file:///etc/hosts",
        "javascript:alert(1)", "https://zoom.us/support/faq",
    ])
    func ignoresEverythingElse(link: String) {
        #expect(MeetingLink.find(url: URL(string: link), location: link, notes: link) == nil)
    }

    @Test func opensTheRightApp() {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let e = CalendarEvent(itemID: "A/B:1", title: "T", start: c.date(from: DateComponents(year: 2027, month: 1, day: 5))!, end: now)
        #expect(CalendarLink.url(for: e, in: .apple, calendar: c)?.absoluteString == "ical://ekevent/A%2FB%3A1?method=show&options=more")
        #expect(CalendarLink.url(for: e, in: .fantastical, calendar: c)?.absoluteString == "x-fantastical://date/2027-01-05")
        #expect(CalendarLink.url(for: e, in: .notion, calendar: c) == nil)
    }
}
