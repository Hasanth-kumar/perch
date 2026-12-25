import AppKit
import ArtworkColor
import CalendarServices
import EventKit
import IslandCore
import IslandUI
import Preferences
import SwiftUI

/// Puts the next event on the island, and fills the month view.
///
/// It looks at the calendar when it changes, and otherwise only at the moments an event
/// needs it: there is one timer, set for the next of those.
public final class CalendarController {
    /// The month view when no event is on the island. It never widens the notch.
    static let ambientID = ActivityID("calendar")

    public private(set) var calendars: [CalendarSource] = []

    private let coordinator: AppCoordinator
    private let provider: any EventProviding
    private let model = CalendarModel()
    private let clock: () -> Date
    private var rules = CalendarRules()
    private var events: [CalendarEvent] = []
    private var monthsLoaded: Set<Date> = []
    private var shown: CalendarRules.Highlight?
    private var isRunning = false
    private var isAmbientShown = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var timer: Task<Void, Never>?
    private var loading: Task<Void, Never>?

    private var preferences: Preferences { coordinator.preferences }

    /// `clock` can be replaced in tests.
    public init(coordinator: AppCoordinator, provider: any EventProviding = EventReader(), clock: @escaping () -> Date = { .now }) {
        self.coordinator = coordinator
        self.provider = provider
        self.clock = clock
        model.gridDays = { [model] in MonthGrid.days(for: $0, calendar: model.calendar) }
        model.onMonth = { [weak self] in self?.loadMonth($0) }
        model.onOpen = { [weak self] in self?.open($0) }
        model.onJoin = { [weak self] in self?.join($0) }
        model.onOpenDay = { [weak self] in self?.openDay($0) }
        coordinator.onPreferencesChange.append { [weak self] _ in self?.apply() }
    }

    public var isAllowed: Bool? { provider.isAllowed }

    /// Asks the user, if they have not answered before. Returns whether events can be read.
    public func requestAccess() async -> Bool {
        if let isAllowed = provider.isAllowed { return isAllowed }
        return await provider.requestAccess()
    }

    public func start() { apply() }

    public func stop() {
        isRunning = false
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        timer?.cancel()
        loading?.cancel()
        events = []
        monthsLoaded = []
        model.days = [:]
        show(nil)
        setAmbient(false)
        coordinator.setCalendar(nil)
    }

    private func apply() {
        var settings = CalendarSettings()
        settings.lead = preferences.eventLeadMinutes * 60
        settings.hiddenCalendars = Set(preferences.hiddenCalendars)
        settings.showsDeclined = preferences.showDeclinedEvents
        settings.showsSubscribed = preferences.showSubscribedCalendars
        rules.settings = settings
        model.showsLunar = preferences.showLunarDates
        let wanted = preferences.showCalendar && provider.isAllowed == true
        if wanted, !isRunning { begin() } else if !wanted, isRunning { stop() } else if isRunning { rebuild() }
    }

    private func begin() {
        isRunning = true
        observe(.default, .EKEventStoreChanged)
        observe(.default, .NSCalendarDayChanged)
        observe(.default, .NSSystemClockDidChange)
        observe(.default, .NSSystemTimeZoneDidChange)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        coordinator.setCalendar(model)
        reload()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }))
    }

    // MARK: - Loading

    private func reload() {
        loading?.cancel()
        loading = Task { [weak self] in
            // One change in a calendar causes a burst of notifications.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }
            model.calendar = .autoupdatingCurrent
            let now = clock()
            let grid = MonthGrid.days(for: now, calendar: model.calendar)
            guard let first = grid.first, let last = grid.last else { return }
            let start = min(first, now - 86400), end = max(last + 86400, now + 2 * 86400)
            let loaded = await provider.events(from: start, to: end)
            let sources = await provider.calendars()
            guard !Task.isCancelled, isRunning else { return }
            events = loaded
            calendars = sources
            monthsLoaded = monthStart(now).map { [$0] } ?? []
            rebuild()
        }
    }

    /// Another month, when the user pages to it.
    private func loadMonth(_ month: Date) {
        guard isRunning, let key = monthStart(month), !monthsLoaded.contains(key) else { return }
        monthsLoaded.insert(key)
        let grid = MonthGrid.days(for: month, calendar: model.calendar)
        guard let first = grid.first, let last = grid.last else { return }
        Task { [weak self] in
            guard let self else { return }
            let more = await provider.events(from: first, to: last + 86400)
            guard isRunning, monthsLoaded.contains(key) else { return }
            let known = Set(events.map(\.id))
            events += more.filter { !known.contains($0.id) }
            rebuild()
        }
    }

    private func monthStart(_ date: Date) -> Date? { model.calendar.dateInterval(of: .month, for: date)?.start }

    // MARK: - Showing

    private func rebuild() {
        let visible = events.filter(rules.isVisible)
        model.today = clock()
        let days = MonthGrid.byDay(visible, calendar: model.calendar).mapValues { $0.map(Self.item) }
        if days != model.days { model.days = days }
        evaluate()
    }

    private func evaluate() {
        guard isRunning else { return }
        let now = clock()
        model.today = now
        show(rules.highlight(in: events, at: now))
        setAmbient(shown == nil && preferences.openShowsCalendar)
        timer?.cancel()
        guard let next = rules.nextChange(in: events, after: now) else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(next.timeIntervalSince(now), 0) + 0.05))
            if !Task.isCancelled { self?.evaluate() }
        }
    }

    private func show(_ highlight: CalendarRules.Highlight?) {
        guard highlight != shown else { return }
        let old = shown
        shown = highlight
        if let old, old.event.id != highlight?.event.id { coordinator.broadcast(.activityEnded(Self.id(old.event))) }
        guard let highlight else { return }
        let activity = Self.activity(for: highlight)
        if old?.event.id == highlight.event.id {
            // An event that was swiped away stays away when it starts.
            coordinator.broadcast(.activityUpdated(activity))
        } else {
            coordinator.broadcast(.activityStarted(activity))
        }
        // Show its name when it appears, and again when it begins.
        if old?.event.id != highlight.event.id || old?.phase != highlight.phase { coordinator.broadcast(.peek(activity.id)) }
    }

    private func setAmbient(_ isShown: Bool) {
        guard isShown != isAmbientShown else { return }
        isAmbientShown = isShown
        coordinator.broadcast(isShown
            ? .activityStarted(Activity(id: Self.ambientID, priority: .ambient, title: "Calendar", symbolName: "calendar", panel: .calendar))
            : .activityEnded(Self.ambientID))
    }

    static func id(_ event: CalendarEvent) -> ActivityID { ActivityID("event." + event.id) }

    static func activity(for highlight: CalendarRules.Highlight) -> Activity {
        let event = highlight.event, isOngoing = highlight.phase == .ongoing
        let tint = ArtworkTint.readable(.init(red: event.color.red, green: event.color.green, blue: event.color.blue))
        return Activity(
            id: id(event), priority: .calendar, title: event.title, symbolName: event.link == nil ? "calendar" : "video.fill",
            panel: .calendar, countdown: isOngoing ? event.end : event.start, timeline: isOngoing ? event.start...event.end : nil,
            tint: ActivityTint(red: tint.red, green: tint.green, blue: tint.blue)
        )
    }

    private static func item(_ event: CalendarEvent) -> CalendarItem {
        let color = ArtworkTint.readable(.init(red: event.color.red, green: event.color.green, blue: event.color.blue), minimumContrast: 4.5)
        return CalendarItem(
            id: event.id, title: event.title, start: event.start, end: event.end,
            isAllDay: event.isAllDay, color: Color(color), hasLink: event.link != nil
        )
    }

    // MARK: - Opening

    private var app: CalendarLink.App { CalendarLink.App(rawValue: preferences.calendarApp) ?? .apple }

    private func open(_ item: CalendarItem) {
        guard let event = events.first(where: { $0.id == item.id }) else { return }
        open(CalendarLink.url(for: event, in: app, calendar: model.calendar))
    }

    private func openDay(_ day: Date) { open(CalendarLink.url(for: day, in: app, calendar: model.calendar)) }

    private func join(_ item: CalendarItem) {
        if let link = events.first(where: { $0.id == item.id })?.link { NSWorkspace.shared.open(link) }
    }

    private func open(_ url: URL?) {
        if let url, NSWorkspace.shared.open(url) { return }
        // No link for this app, or it is not installed.
        for name in [app.bundleIdentifier, CalendarLink.App.apple.bundleIdentifier] {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) else { continue }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
    }
}
