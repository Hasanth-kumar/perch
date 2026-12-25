import CalendarServices
import Foundation
import IslandCore
import Preferences
import Testing
@testable import AppCore
@testable import SystemServices

private final class FakeCalendar: EventProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [CalendarEvent]
    private var allowed: Bool?
    init(_ events: [CalendarEvent], allowed: Bool? = true) { (stored, self.allowed) = (events, allowed) }
    var isAllowed: Bool? { lock.withLock { allowed } }
    func requestAccess() async -> Bool { lock.withLock { allowed = true }; return true }
    func events(from start: Date, to end: Date) async -> [CalendarEvent] { lock.withLock { stored.filter { $0.end > start && $0.start < end } } }
    func calendars() async -> [CalendarSource] { [CalendarSource(id: "work", title: "Work")] }
}

@MainActor @Suite(.serialized) struct CalendarControllerTests {
    /// Runs a machine beside the controller, as an island would.
    private func make(_ events: [CalendarEvent], allowed: Bool? = true, _ change: (inout Preferences) -> Void = { _ in }) -> (AppCoordinator, CalendarController, () -> Void) {
        let store = PreferencesStore(defaults: MemoryDefaults())
        var preferences = Preferences()
        preferences.showCalendar = true
        change(&preferences)
        store.save(preferences)
        let coordinator = AppCoordinator(store: store)
        let controller = CalendarController(coordinator: coordinator, provider: FakeCalendar(events, allowed: allowed))
        return (coordinator, controller, {
            controller.stop()
        })
    }

    private func wait(_ seconds: Double = 2, _ condition: () -> Bool) async -> Bool {
        for _ in 0..<Int(seconds * 100) {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    private func soon(_ start: Double, _ length: Double) -> CalendarEvent {
        CalendarEvent(itemID: "review", calendarID: "work", title: "Review", start: .now + start, end: .now + start + length)
    }

    @Test func followsAnEventFromCountdownToEnd() async throws {
        let (coordinator, controller, finish) = make([soon(1, 1.2)])
        defer { finish() }
        controller.start()
        #expect(await wait { coordinator.activity(titled: "Review") != nil })
        let upcoming = try #require(coordinator.activity(titled: "Review"))
        #expect(upcoming.timeline == nil && upcoming.countdown != nil)
        // The one timer has to notice the start and the end by itself.
        #expect(await wait { coordinator.activity(titled: "Review")?.timeline != nil })
        #expect(await wait { coordinator.activity(titled: "Review") == nil })
        #expect(await wait { coordinator.activity(titled: "Calendar")?.priority == .ambient })
    }

    @Test func showsTheMonthOnlyWhenThereIsNoEvent() async {
        let (coordinator, controller, finish) = make([soon(600, 600)])
        defer { finish() }
        controller.start()
        #expect(await wait { coordinator.activity(titled: "Review") != nil })
        #expect(coordinator.activity(titled: "Calendar") == nil)
        coordinator.updatePreferences { $0.hiddenCalendars = ["work"] }
        #expect(coordinator.activity(titled: "Review") == nil && coordinator.activity(titled: "Calendar") != nil)
        coordinator.updatePreferences { $0.openShowsCalendar = false }
        #expect(coordinator.activity(titled: "Calendar") == nil)
    }

    @Test func doesNothingWithoutPermission() async {
        for allowed in [nil, false] as [Bool?] {
            let (coordinator, controller, finish) = make([soon(600, 600)], allowed: allowed)
            controller.start()
            try? await Task.sleep(for: .milliseconds(300))
            #expect(coordinator.activity(titled: "Review") == nil && coordinator.activity(titled: "Calendar") == nil)
            finish()
        }
    }

    @Test func turningItOffClearsEverything() async {
        let (coordinator, controller, finish) = make([soon(600, 600)])
        defer { finish() }
        controller.start()
        #expect(await wait { coordinator.activity(titled: "Review") != nil })
        coordinator.updatePreferences { $0.showCalendar = false }
        #expect(coordinator.activity(titled: "Review") == nil && coordinator.activity(titled: "Calendar") == nil)
    }
}

@MainActor @Suite(.serialized) struct KeepAwakeTests {
    private func isHeld() -> Bool {
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/pmset")
        process.arguments = ["-g", "assertions"]
        process.standardOutput = output
        try? process.run()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.contains("pid \(ProcessInfo.processInfo.processIdentifier)(") && text.contains("Perch is keeping this Mac awake")
    }

    @Test func macOSSeesItAndItEndsByItself() async {
        let awake = KeepAwake()
        #expect(!isHeld())
        awake.start(until: .now + 0.8)
        #expect(awake.isActive && isHeld())
        try? await Task.sleep(for: .seconds(1.1))
        #expect(!awake.isActive && !isHeld())
    }

    @Test func canBeExtendedAndStopped() {
        let awake = KeepAwake()
        awake.start(until: .now + 60)
        awake.start(until: nil)
        #expect(awake.isActive && awake.end == nil)
        awake.stop()
        #expect(!isHeld())
        // The end passed while the Mac was asleep.
        awake.start(until: .now - 1)
        #expect(!awake.isActive && !isHeld())
    }
}
