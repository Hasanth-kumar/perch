import IslandCore
import SwiftUI

/// One event as the month view shows it.
public struct CalendarItem: Equatable, Identifiable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var color: Color
    public var hasLink: Bool

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool, color: Color, hasLink: Bool) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.color = color
        self.hasLink = hasLink
    }
}

/// One month as the grid draws it, with every date already in words.
struct MonthPage {
    struct Day: Identifiable {
        var id: Date { date }
        let date: Date
        let number: String
        let spoken: String
        let isInMonth: Bool
    }

    let days: [Day]
    let weekdays: [String]

    static let cell = CGSize(width: 25, height: 20)

    var size: CGSize { CGSize(width: Self.cell.width * 7, height: Self.cell.height * CGFloat(days.count / 7)) }

    static func center(of index: Int) -> CGPoint {
        CGPoint(x: (CGFloat(index % 7) + 0.5) * cell.width, y: (CGFloat(index / 7) + 0.5) * cell.height)
    }

    /// The day under a point in the grid.
    func index(at point: CGPoint) -> Int? {
        guard CGRect(origin: .zero, size: size).contains(point) else { return nil }
        return Int(point.y / Self.cell.height) * 7 + Int(point.x / Self.cell.width)
    }
}

/// What the month view draws. The calendar controller is the only writer.
@Observable
public final class CalendarModel {
    /// Events by the start of each day they touch.
    public var days: [Date: [CalendarItem]] = [:]
    public var calendar = Calendar.current { didSet { pages = [:] } }
    public var today = Date.now
    public var showsLunar = false
    @ObservationIgnored public var gridDays: (Date) -> [Date] = { _ in [] } { didSet { pages = [:] } }
    /// Asks for the events of another month.
    @ObservationIgnored public var onMonth: ((Date) -> Void)?
    @ObservationIgnored public var onOpen: ((CalendarItem) -> Void)?
    @ObservationIgnored public var onJoin: ((CalendarItem) -> Void)?
    @ObservationIgnored public var onOpenDay: ((Date) -> Void)?
    /// Kept, because putting 42 dates into words each time held up the opening of the island.
    @ObservationIgnored private var pages: [Date: MonthPage] = [:]

    public init() {}

    func page(for month: Date) -> MonthPage {
        let key = calendar.dateInterval(of: .month, for: month)?.start ?? month
        if let page = pages[key] { return page }
        var number = Date.FormatStyle.dateTime.day(), spoken = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        number.timeZone = calendar.timeZone
        spoken.timeZone = calendar.timeZone
        let names = calendar.veryShortStandaloneWeekdaySymbols, first = calendar.firstWeekday - 1
        let page = MonthPage(
            days: gridDays(month).map {
                MonthPage.Day(
                    date: $0, number: $0.formatted(number), spoken: $0.formatted(spoken),
                    isInMonth: calendar.isDate($0, equalTo: month, toGranularity: .month)
                )
            },
            weekdays: Array(names[first...] + names[..<first])
        )
        pages[key] = page
        return page
    }
}

/// The open island for calendar activities: a month on the left, one day's events on the right.
/// The month's name sits beside the camera.
struct CalendarPanel: View {
    let model: CalendarModel
    /// The height of the space beside the camera.
    let band: CGFloat
    @ViewState private var month: Date
    @ViewState private var chosen: Date?
    @ViewState private var hovered: Int?

    init(model: CalendarModel, band: CGFloat) {
        self.model = model
        self.band = band
        _month = ViewState(initialValue: model.today)
    }

    private var calendar: Calendar { model.calendar }
    private var day: Date { chosen ?? calendar.startOfDay(for: model.today) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header.frame(width: IslandDesign.calendarWing - 24, height: band)
            HStack(alignment: .top, spacing: 22) {
                grid
                agenda.frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 22)
    }

    // MARK: - Month

    private var header: some View {
        HStack(spacing: 0) {
            Button { show(model.today); chosen = nil } label: {
                title.font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .buttonStyle(PressStyle(highlight: .rounded))
            .accessibilityHint("Goes back to today")
            Spacer(minLength: 4)
            arrow("Previous month", "chevron.left", -1)
            arrow("Next month", "chevron.right", 1)
        }
        .padding(.leading, 6)
    }

    /// The year only when it is another one, because the camera leaves little room.
    private var title: Text {
        calendar.isDate(month, equalTo: model.today, toGranularity: .year)
            ? Text(month, format: .dateTime.month(.wide))
            : Text(month, format: .dateTime.month(.abbreviated).year())
    }

    /// Drawn in one go. As 42 separate buttons it took three frames to build, just as the island opened.
    private var grid: some View {
        let page = model.page(for: month)
        let today = page.days.firstIndex { calendar.isDate($0.date, inSameDayAs: model.today) }
        let selected = page.days.firstIndex { calendar.isDate($0.date, inSameDayAs: day) }
        return VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(page.weekdays.indices, id: \.self) { i in
                    Text(page.weekdays[i]).frame(width: MonthPage.cell.width)
                }
            }
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(.quiet)
            .accessibilityHidden(true)
            ZStack(alignment: .topLeading) {
                if let selected, selected != today { disc(selected, .white.opacity(0.2)) }
                if let hovered, hovered != today, page.days.indices.contains(hovered) { disc(hovered, .white.opacity(IslandDesign.highlight)) }
                if let today { disc(today, .white) }
                numbers(page, today: today, selected: selected)
            }
            .frame(width: page.size.width, height: page.size.height)
            .contentShape(.rect)
            .onContinuousHover { phase in
                let index: Int? = if case .active(let point) = phase { page.index(at: point) } else { nil }
                if index != hovered { hovered = index }
            }
            .gesture(SpatialTapGesture().onEnded { tap in
                if let index = page.index(at: tap.location) { chosen = page.days[index].date }
            })
        }
    }

    private func disc(_ index: Int, _ color: Color) -> some View {
        Circle().fill(color).frame(width: 18, height: 18).position(MonthPage.center(of: index)).accessibilityHidden(true)
    }

    private func numbers(_ page: MonthPage, today: Int?, selected: Int?) -> some View {
        Canvas { context, _ in
            for (i, day) in page.days.enumerated() {
                let center = MonthPage.center(of: i), isToday = i == today
                context.draw(
                    Text(day.number)
                        .font(.system(size: 11, weight: isToday ? .bold : .medium).monospacedDigit())
                        .foregroundStyle(isToday ? Color.black : .white.opacity(day.isInMonth ? 1 : 0.38)),
                    at: center
                )
                if !isToday, let first = model.days[day.date]?.first {
                    let dot = CGRect(x: center.x - 1.5, y: center.y + 6, width: 3, height: 3)
                    context.fill(Path(ellipseIn: dot), with: .color(first.color.opacity(day.isInMonth ? 1 : 0.4)))
                }
            }
        }
        .accessibilityChildren {
            ForEach(Array(page.days.enumerated()), id: \.element.id) { i, day in
                let count = model.days[day.date]?.count ?? 0
                Button(day.spoken) { chosen = day.date }
                    .accessibilityValue(count == 0 ? "No events" : count == 1 ? "1 event" : "\(count) events")
                    .accessibilityAddTraits(i == selected ? .isSelected : [])
            }
        }
    }

    private func arrow(_ label: String, _ symbol: String, _ step: Int) -> some View {
        Button {
            if let next = calendar.date(byAdding: .month, value: step, to: month) { show(next) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.quiet)
                .frame(width: 20, height: 20)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private func show(_ date: Date) {
        month = date
        model.onMonth?(date)
    }

    // MARK: - Day

    private var agenda: some View {
        let events = model.days[calendar.startOfDay(for: day)] ?? []
        // The lunar date takes the room of one event.
        let room = model.showsLunar ? 3 : 4
        return VStack(alignment: .leading, spacing: 5) {
            VStack(alignment: .leading, spacing: 0) {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 13, weight: .semibold))
                if model.showsLunar {
                    Text(Self.lunar(day)).font(.system(size: 11)).foregroundStyle(.quiet)
                }
            }
            if events.isEmpty {
                Text("No events").font(.system(size: 12)).foregroundStyle(.quiet)
            }
            let shown = events.prefix(events.count > room ? room - 1 : room)
            ForEach(shown) { row($0) }
            if events.count > shown.count {
                Button("\(events.count - shown.count) more in Calendar") { model.onOpenDay?(day) }
                    .buttonStyle(PressStyle(highlight: .rounded))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.quiet)
            }
        }
        .lineLimit(1)
    }

    private func row(_ event: CalendarItem) -> some View {
        HStack(spacing: 8) {
            Button {
                // Option does the other thing.
                if event.hasLink, NSEvent.modifierFlags.contains(.option) { model.onJoin?(event) } else { model.onOpen?(event) }
            } label: {
                HStack(spacing: 7) {
                    Capsule().fill(event.color).frame(width: 3)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(event.title).font(.system(size: 12, weight: .medium))
                        Text(timeText(event)).font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.quiet)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 27)
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle(highlight: .rounded))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(event.title), \(timeText(event))")
            if event.hasLink, event.end > model.today {
                Button("Join") { model.onJoin?(event) }
                    .buttonStyle(PressStyle(highlight: .dim))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(.white, in: .capsule)
                    .accessibilityLabel("Join \(event.title)")
            }
        }
    }

    /// Only the part of a long event that falls on the chosen day.
    private func timeText(_ event: CalendarItem) -> String {
        if event.isAllDay { return "All day" }
        let time = Date.FormatStyle.dateTime.hour().minute()
        let startsToday = calendar.isDate(event.start, inSameDayAs: day), endsToday = calendar.isDate(event.end, inSameDayAs: day)
        switch (startsToday, endsToday) {
        case (true, true): return "\(event.start.formatted(time)) – \(event.end.formatted(time))"
        case (true, false): return "From \(event.start.formatted(time))"
        case (false, true): return "Until \(event.end.formatted(time))"
        case (false, false): return "All day"
        }
    }

    private static func lunar(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .omitted)
        style.calendar = Calendar(identifier: .chinese)
        return date.formatted(style.month(.wide).day())
    }
}

/// Redraws only when the text of a countdown changes, once a minute at most.
nonisolated struct CountdownSchedule: TimelineSchedule {
    var target: Date

    func entries(from start: Date, mode: Mode) -> Entries { Entries(upcoming: start, target: target) }

    struct Entries: Sequence, IteratorProtocol {
        var upcoming: Date?
        let target: Date

        mutating func next() -> Date? {
            defer { upcoming = upcoming.flatMap { Countdown.nextChange(after: $0, to: target) } }
            return upcoming
        }
    }
}

/// The short text beside an activity: a countdown, or a fixed value.
struct ActivityValue: View {
    let activity: Activity

    var body: some View {
        if let countdown = activity.countdown {
            TimelineView(CountdownSchedule(target: countdown)) { context in
                Text(Countdown.text(from: context.date, to: countdown)).contentTransition(.numericText(countsDown: true))
            }
        } else if let value = activity.value {
            Text(value)
        }
    }
}
