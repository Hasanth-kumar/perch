import AppKit
import IslandCore
import IslandUI
import LockScreen
import OSLog
import Preferences
import SwiftUI

/// Watches for locking and unlocking, and decides what may be shown.
///
/// The widgets themselves are not available yet. They need `isArmed`, which only a launch
/// argument can set, until they have been tested on a real Lock Screen with a second device
/// at hand. What works today is the padlock that opens on the island after unlocking.
public final class LockScreenController {
    /// True if Perch ended while something was on the Lock Screen. The feature was then turned off.
    public private(set) var wasInterrupted = false
    public private(set) var policy = LockPolicy()

    private let coordinator: AppCoordinator
    private let media: MediaController
    private let system: SystemController
    private let model = LockModel()
    private let marker: LockMarker
    private let presenter: LockPresenter?
    private let log = Logger(subsystem: "local.perch", category: "lock")
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    public static let armingArgument = "--arm-lock-screen"

    public init(
        coordinator: AppCoordinator, media: MediaController, system: SystemController,
        isArmed: Bool = CommandLine.arguments.contains(LockScreenController.armingArgument),
        surface: (any LockSurface)? = nil, marker: LockMarker = LockMarker(), timeLimit: Duration? = .seconds(15)
    ) {
        self.coordinator = coordinator
        self.media = media
        self.system = system
        self.marker = marker
        // Without arming, the code that can reach the Lock Screen is never even created.
        presenter = isArmed
            ? LockPresenter(model: model, surface: surface ?? LockScreenSurface(), marker: marker, timeLimit: timeLimit)
            : nil
        policy.isArmed = isArmed
        presenter?.onTimeOut = { [weak self] in self?.policy.timeOut() }
        model.player.onCommand = { [weak self] command in
            // Opening an app from the Lock Screen makes no sense.
            if command != .openSource { self?.media.perform(command) }
        }
    }

    public func start() {
        if marker.isSet {
            wasInterrupted = true
            marker.clear()
            coordinator.updatePreferences { $0.showLockScreen = false }
            log.error("Perch ended while it was on the Lock Screen, so the feature was turned off")
        }
        policy.isLocked = AppCoordinator.isScreenLocked
        let distributed = DistributedNotificationCenter.default(), workspace = NSWorkspace.shared.notificationCenter
        observe(distributed, "com.apple.screenIsLocked") { $0.lockChanged(true) }
        observe(distributed, "com.apple.screenIsUnlocked") { $0.lockChanged(false) }
        observe(distributed, "com.apple.screensaver.didstart") { $0.change { $0.isScreenSaverRunning = true } }
        observe(distributed, "com.apple.screensaver.didstop") { $0.change { $0.isScreenSaverRunning = false } }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification.rawValue) { $0.change { $0.isSessionActive = false } }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification.rawValue) { $0.change { $0.isSessionActive = true } }
        observe(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.change { $0.isDisplayAsleep = true } }
        observe(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { $0.change { $0.isDisplayAsleep = false } }
        observe(workspace, NSWorkspace.willPowerOffNotification.rawValue) { $0.change { $0.isSessionActive = false } }
        observe(.default, NSApplication.didChangeScreenParametersNotification.rawValue) { $0.change { _ in } }
        coordinator.onPreferencesChange.append { [weak self] _ in self?.change { _ in } }
        coordinator.onContentChange = { [weak self] in self?.contentChanged() }
        change { _ in }
    }

    public func stop() {
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        coordinator.onContentChange = nil
        presenter?.hide()
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ action: @escaping @MainActor (LockScreenController) -> Void) {
        observers.append((center, center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }))
    }

    func lockChanged(_ locked: Bool) {
        let wasLocked = policy.isLocked
        change { $0.setLocked(locked) }
        guard wasLocked, !locked else { return }
        Sounds.play(.unlocked, coordinator.preferences)
        guard coordinator.preferences.showUnlock else { return }
        coordinator.show(TransientEvent(
            key: "lock", rank: .notification, title: "Unlocked", symbolName: "lock.open.fill", duration: .milliseconds(1400)
        ))
    }

    /// Changes one condition, then brings the screen in line with all of them.
    private func change(_ update: (inout LockPolicy) -> Void) {
        update(&policy)
        policy.isEnabled = coordinator.preferences.showLockScreen
        policy.showsOverScreenSaver = coordinator.preferences.lockShowsOverScreenSaver
        guard let presenter else { return }
        // Read private things only when they are about to be shown.
        if policy.isLocked, policy.isEnabled { updateContent() }
        policy.hasContent = !model.pills.isEmpty || model.hasPlayer
        guard policy.mayShow, let screen = NSScreen.screens.first else { return presenter.hide() }
        if !presenter.show(on: screen.frame) {
            policy.fail()
            log.error("The Lock Screen widgets could not be shown, and are off until Perch starts again")
        }
    }

    private func contentChanged() {
        if presenter != nil, policy.isLocked, policy.isEnabled { change { _ in } }
    }

    // MARK: - Content

    private func updateContent() {
        let p = coordinator.preferences
        model.setMedia(p.lockShowsMedia ? coordinator.mediaContent(for: MediaController.activityID) : nil)
        model.pills = Self.pills(
            power: p.lockShowsBattery ? system.powerState.map { ($0.percent, $0.isCharging) } : nil,
            event: p.lockShowsCalendar ? coordinator.currentEvent : nil, showsTitles: p.lockShowsEventTitles,
            focus: p.lockShowsFocus ? system.focusName : nil
        )
    }

    static func pills(power: (percent: Int, isCharging: Bool)?, event: Activity?, showsTitles: Bool, focus: (name: String, symbol: String)?) -> [LockPill] {
        var pills: [LockPill] = []
        if let power {
            let color: Color = power.isCharging ? Color(red: 0.20, green: 0.84, blue: 0.40) : power.percent <= 20 ? Color(red: 1, green: 0.62, blue: 0.10) : .white
            pills.append(LockPill(
                id: "power", symbolName: power.isCharging ? "bolt.fill" : SystemController.batterySymbol(power.percent),
                text: "\(power.percent)%", level: Double(power.percent) / 100, color: color
            ))
        }
        if let event {
            // Anyone can read the Lock Screen, so names stay private unless the user wants them there.
            pills.append(LockPill(id: "event", symbolName: "calendar", text: showsTitles ? event.title : "Event", countdown: event.countdown))
        }
        if let focus { pills.append(LockPill(id: "focus", symbolName: focus.symbol, text: focus.name)) }
        return pills
    }
}
