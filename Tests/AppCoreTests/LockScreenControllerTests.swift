import AppKit
import Foundation
import IslandCore
import LockScreen
import Preferences
import Testing
@testable import AppCore

/// Fails the test if anything ever tries to use it.
@MainActor private final class ForbiddenSurface: LockSurface {
    var wasUsed = false
    func raise(_ windows: [NSWindow]) -> Bool { wasUsed = true; return false }
    func lower() {}
}

@MainActor @Suite(.serialized) struct LockScreenControllerTests {
    private func make(isArmed: Bool, marker: LockMarker, _ change: (inout Preferences) -> Void) -> (AppCoordinator, LockScreenController, ForbiddenSurface) {
        let store = PreferencesStore(defaults: MemoryDefaults())
        var preferences = Preferences()
        preferences.showMedia = false
        change(&preferences)
        store.save(preferences)
        let coordinator = AppCoordinator(store: store), surface = ForbiddenSurface()
        let system = SystemController(coordinator: coordinator)
        let lock = LockScreenController(
            coordinator: coordinator, media: MediaController(coordinator: coordinator, makeSource: { nil }), system: system,
            isArmed: isArmed, surface: surface, marker: marker
        )
        return (coordinator, lock, surface)
    }

    private func marker() -> LockMarker { LockMarker(file: URL.temporaryDirectory.appending(path: "perch-tests-\(UUID().uuidString)")) }

    /// This is how the app runs today, whatever the preferences say.
    @Test func withoutArmingNothingReachesTheLockScreen() {
        let marker = marker()
        let (coordinator, lock, surface) = make(isArmed: false, marker: marker) { $0.showLockScreen = true }
        coordinator.broadcast(.activityStarted(Activity(id: ActivityID("e"), priority: .calendar, title: "Secret", symbolName: "calendar")))
        lock.start()
        lock.lockChanged(true)
        lock.lockChanged(false)
        lock.lockChanged(true)
        #expect(!lock.policy.mayShow && !surface.wasUsed && !marker.isSet)
        lock.stop()
    }

    @Test func theAppIsNotArmedByDefault() {
        #expect(!CommandLine.arguments.contains(LockScreenController.armingArgument))
        let (_, lock, _) = make(isArmed: false, marker: marker()) { _ in }
        #expect(!lock.policy.isArmed)
        #expect(!Preferences().showLockScreen)
    }

    @Test func armedButTurnedOffShowsNothing() {
        let marker = marker()
        let (coordinator, lock, surface) = make(isArmed: true, marker: marker) { $0.showLockScreen = false }
        coordinator.broadcast(.activityStarted(Activity(id: ActivityID("e"), priority: .calendar, title: "Event", symbolName: "calendar")))
        lock.start()
        lock.lockChanged(true)
        #expect(!surface.wasUsed && !marker.isSet)
        lock.stop()
    }

    @Test func turnsItselfOffAfterEndingBadly() {
        let marker = marker()
        #expect(marker.set())
        let (coordinator, lock, _) = make(isArmed: true, marker: marker) { $0.showLockScreen = true }
        lock.start()
        #expect(lock.wasInterrupted && !coordinator.preferences.showLockScreen && !marker.isSet)
        lock.lockChanged(true)
        #expect(!lock.policy.mayShow)
        lock.stop()
    }

    @Test func eventNamesStayPrivate() {
        let event = Activity(id: ActivityID("e"), priority: .calendar, title: "Doctor", symbolName: "calendar", countdown: .now + 600)
        #expect(LockScreenController.pills(power: nil, event: event, showsTitles: false, focus: nil).map(\.text) == ["Event"])
        #expect(LockScreenController.pills(power: nil, event: event, showsTitles: true, focus: nil).map(\.text) == ["Doctor"])
        #expect(LockScreenController.pills(power: (49, false), event: event, showsTitles: false, focus: ("Work", "moon.fill")).map(\.id) == ["power", "event", "focus"])
        #expect(LockScreenController.pills(power: nil, event: nil, showsTitles: true, focus: nil).isEmpty)
    }
}
