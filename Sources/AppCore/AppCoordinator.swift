import AppKit
import DisplayManager
import IslandCore
import IslandUI
import IslandWindow
import NotchGeometry
import Preferences

/// Connects displays, preferences and activities to one island per chosen display.
public final class AppCoordinator {
    public private(set) var controllers: [String: IslandController] = [:]
    public let displayManager = DisplayManager()

    private let store: PreferencesStore
    public private(set) var preferences: Preferences
    private var isSaving = false
    /// Called after preferences changed and were applied.
    public var onPreferencesChange: [(Preferences) -> Void] = []
    public var onDisplaysChange: (([DisplaySnapshot]) -> Void)?
    public var onSetVolume: ((Double) -> Void)?
    /// Called when media or activities changed.
    var onContentChange: (() -> Void)?
    /// Set while a game is the front app.
    public var isGameInFront = false { didSet { if isGameInFront != oldValue { reconcile() } } }
    private var output: OutputContent?
    private var calendar: CalendarModel?
    private var focusSymbol: String?
    /// Kept so a display that connects later shows what is already running.
    private var activities: [Activity] = []
    private var media: [ActivityID: MediaContent] = [:]
    public var onCommand: ((MediaCommand) -> Void)?
    /// Set by the design preview, so a look can be judged over any app. Not saved.
    public var showsOverFullScreen = false { didSet { reconcile() } }
    private var isLocked = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private let pointerLocation: () -> CGPoint

    public init(
        store: PreferencesStore = PreferencesStore(),
        pointerLocation: @escaping () -> CGPoint = { NSEvent.mouseLocation }
    ) {
        self.store = store
        self.pointerLocation = pointerLocation
        preferences = store.load()
    }

    /// Whether the screen is locked at this moment. The notifications only report changes.
    public static var isScreenLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    public func start() {
        isLocked = Self.isScreenLocked
        displayManager.onChange = { [weak self] displays in
            self?.reconcile()
            self?.onDisplaysChange?(displays)
        }
        displayManager.start()

        observe(.default, UserDefaults.didChangeNotification) { $0.reloadPreferences() }
        observe(.default, .NSProcessInfoPowerStateDidChange) { $0.reconcile() }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.setLocked(true) }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.setLocked(false) }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidWakeNotification) { coordinator in
            coordinator.controllers.values.forEach { $0.syncPointer() }
        }
    }

    public func stop() {
        displayManager.stop()
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        controllers.values.forEach { $0.close() }
        controllers = [:]
    }

    func mediaContent(for id: ActivityID) -> MediaContent? { media[id] }

    /// The calendar event on the island, if there is one.
    var currentEvent: Activity? { activities.first { $0.priority == .calendar } }

    func activity(titled title: String) -> Activity? { activities.first { $0.title == title } }

    /// Sends an event from a service to every island.
    public func broadcast(_ event: IslandEvent) {
        switch event {
        case .activityStarted(let activity):
            activities.removeAll { $0.id == activity.id }
            activities.append(activity)
        case .activityUpdated(let activity):
            if let index = activities.firstIndex(where: { $0.id == activity.id }) { activities[index] = activity }
        case .activityEnded(let id):
            activities.removeAll { $0.id == id }
        default:
            break
        }
        controllers.values.forEach { $0.send(event) }
        onContentChange?()
    }

    /// Shows a brief event on one display's island, or on all if that display has none.
    public func show(_ event: TransientEvent, on display: CGDirectDisplayID? = nil) {
        let id = displayManager.displays.first { $0.number == display }?.id
        if let id, let controller = controllers[id] {
            controller.send(.transient(event))
        } else {
            broadcast(.transient(event))
        }
    }

    /// Whether something was swiped away and can come back.
    public var hasDismissed: Bool { controllers.values.contains { !$0.machine.dismissed.isEmpty } }

    /// The level was already at its limit.
    public func bump(up: Bool) { controllers.values.forEach { $0.bump(up: up) } }

    public func setCalendar(_ model: CalendarModel?) {
        calendar = model
        controllers.values.forEach { $0.setCalendar(model) }
    }

    /// Replaces the sound bars while a Focus is on.
    public func setFocusSymbol(_ symbol: String?) {
        focusSymbol = symbol
        controllers.values.forEach { $0.setFocusSymbol(symbol) }
    }

    public func setOutput(_ content: OutputContent?) {
        output = content
        controllers.values.forEach { $0.setOutput(content) }
    }

    public func setMedia(_ content: MediaContent?, for id: ActivityID) {
        media[id] = content
        controllers.values.forEach { $0.setMedia(content, for: id) }
        onContentChange?()
    }

    private func setLocked(_ locked: Bool) {
        isLocked = locked
        broadcast(.setLocked(locked))
    }

    private func reloadPreferences() {
        // macOS reports every single value as it is written. Halfway through a save the store still
        // holds old values, and reading them back would undo the change for a moment.
        guard !isSaving else { return }
        let latest = store.load()
        guard latest != preferences else { return }
        preferences = latest
        reconcile()
        onPreferencesChange.forEach { $0(latest) }
    }

    /// Changes preferences, applies them and saves them.
    public func updatePreferences(_ change: (inout Preferences) -> Void) {
        var latest = preferences
        change(&latest)
        guard latest != preferences else { return }
        preferences = latest
        isSaving = true
        store.save(latest)
        isSaving = false
        reconcile()
        onPreferencesChange.forEach { $0(latest) }
    }

    public var isSavingEnergy: Bool {
        switch preferences.energySaving {
        case .automatic: ProcessInfo.processInfo.isLowPowerModeEnabled
        case .always: true
        case .never: false
        }
    }

    private func isHidden(on display: DisplaySnapshot) -> Bool {
        if showsOverFullScreen { return false }
        return (preferences.hideInFullScreen && display.isFullScreen) || (preferences.hideWhileGaming && isGameInFront)
    }

    /// Makes the islands match the current displays and preferences.
    private func reconcile() {
        let chosen = Self.choose(displayManager.displays, preferences.displayChoice)
        for id in controllers.keys where !chosen.contains(where: { $0.id == id }) {
            controllers.removeValue(forKey: id)?.close()
        }
        var style = IslandStyle()
        style.outline = preferences.outline
        style.showsTwoActivities = preferences.showTwoActivities
        style.hidesWhenIdle = preferences.hideIdleWithoutNotch
        style.hudSpeed = preferences.hudSpeed
        style.haptics = preferences.haptics
        style.reducesMotion = preferences.reducesMotion
        style.savesEnergy = isSavingEnergy
        for display in chosen {
            let housing = Housing.resolve(
                display.metrics,
                notchlessStyle: preferences.notchlessStyle,
                adjustment: preferences.adjustments[display.id] ?? .none
            )
            var rules = IslandRules()
            rules.hoverExpands = preferences.expandOnHover
            rules.hoverDelay = .seconds(preferences.hoverDelay)
            rules.expandsWhenIdle = !preferences.opensOnlyWhenActive
            rules.canExpandWhileHidden = housing.kind == .physicalNotch
            rules.swipesSkipTracks = preferences.swipeToSkip
            rules.skipsNaturally = preferences.naturalSkip

            if let old = controllers[display.id], old.hidesFromCapture != preferences.hidesFromCapture {
                // Only a new window can change this. Everything it shows is set again below.
                old.close()
                controllers[display.id] = nil
            }
            let controller: IslandController
            if let existing = controllers[display.id] {
                controller = existing
                controller.update(rules: rules)
                controller.update(housing: housing)
            } else {
                controller = IslandController(
                    housing: housing, rules: rules, hidesFromCapture: preferences.hidesFromCapture, pointerLocation: pointerLocation
                )
                controllers[display.id] = controller
                controller.onCommand = { [weak self] in self?.onCommand?($0) }
                controller.onSetVolume = { [weak self] in self?.onSetVolume?($0) }
                controller.setOutput(output)
                controller.setCalendar(calendar)
                controller.setFocusSymbol(focusSymbol)
                media.forEach { controller.setMedia($1, for: $0) }
                activities.forEach { controller.send(.activityStarted($0)) }
                controller.send(.setLocked(isLocked))
                controller.show()
            }
            controller.update(style: style)
            controller.setHidesInMissionControl(preferences.hideInMissionControl)
            controller.send(.setHidden(isHidden(on: display)))
        }
    }

    static func choose(_ displays: [DisplaySnapshot], _ choice: DisplayChoice) -> [DisplaySnapshot] {
        let automatic = displays.first { $0.isBuiltIn && $0.metrics.safeAreaTop > 0 }
            ?? displays.first(where: \.isMain) ?? displays.first
        switch choice {
        case .all: return displays
        case .automatic: return automatic.map { [$0] } ?? []
        case .specific(let id):
            // The chosen display may be unplugged. Fall back rather than vanish.
            return (displays.first { $0.id == id } ?? automatic).map { [$0] } ?? []
        }
    }

    private func observe(
        _ center: NotificationCenter,
        _ name: Notification.Name,
        _ action: @escaping @MainActor (AppCoordinator) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        observers.append((center, token))
    }
}
