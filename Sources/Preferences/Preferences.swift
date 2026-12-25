import CoreGraphics
import Foundation
import IslandCore
import NotchGeometry

public enum DisplayChoice: Hashable, Sendable {
    /// The built-in notch if it is available, otherwise the main display.
    case automatic
    case all
    case specific(String)

    var stored: String {
        switch self {
        case .automatic: "automatic"
        case .all: "all"
        case .specific(let id): "display:" + id
        }
    }

    init(stored: String?) {
        switch stored {
        case "all": self = .all
        case let value? where value.hasPrefix("display:"): self = .specific(String(value.dropFirst(8)))
        default: self = .automatic
        }
    }
}

/// When to give up polish for battery life.
public enum EnergySaving: String, Sendable, CaseIterable {
    /// While Low Power Mode is on.
    case automatic
    case always, never
}

/// Moments that can make a sound.
public enum SoundMoment: String, Sendable, CaseIterable {
    case charging, lowBattery, deviceConnected, unlocked
}

/// Everything the user can change. The settings window has a control for each, or
/// `SettingsCatalog` says why not.
public struct Preferences: Equatable, Sendable {
    public var expandOnHover = true
    public var hoverDelay: TimeInterval = 0.12
    public var displayChoice = DisplayChoice.automatic
    public var hideInFullScreen = true
    public var hideInMissionControl = true
    public var notchlessStyle = NotchlessStyle.notch
    /// Hide the drawn notch or pill while nothing is happening.
    public var hideIdleWithoutNotch = false
    public var outline = OutlineStyle.automatic
    public var showTwoActivities = true
    public var swipeToSkip = true
    public var naturalSkip = true

    public var showMedia = true
    /// The bundle identifier of the only player to show, or nil for any.
    public var mediaApp: String?
    /// Seconds a paused player stays. 0 keeps it until it ends.
    public var pausedTimeout: TimeInterval = 30
    public var peekOnTrackChange = true
    public var tidyTitles = true
    public var hideWhenPlayerIsFront = false

    public var showVolume = true
    public var showBrightness = true
    public var showPower = true
    /// Changes of sound output, such as headphones connecting.
    public var showOutputChanges = true
    /// Every Bluetooth device, with battery levels. Needs permission.
    public var showBluetooth = false
    /// Needs the user to choose a folder.
    public var showFocus = false
    /// Handle the volume and brightness keys, so macOS shows nothing. Needs permission.
    public var replaceSystemDisplays = false
    public var showPercentages = true
    public var hudSpeed = HUDSpeed.smooth
    /// Seconds.
    public var hudDuration: TimeInterval = 1.6
    public var noticeDuration: TimeInterval = 3
    public var lowBatteryLevels = [20, 10, 5]
    public var hideWhileGaming = false
    public var focusReplacesWaveform = false

    /// Needs permission.
    public var showCalendar = false
    /// Opening the island with nothing going on shows the month, not just the time.
    public var openShowsCalendar = true
    public var eventLeadMinutes: Double = 30
    public var hiddenCalendars: [String] = []
    public var showDeclinedEvents = false
    public var showSubscribedCalendars = true
    public var showLunarDates = false
    /// `apple`, `fantastical` or `notion`.
    public var calendarApp = "apple"

    /// A padlock on the island after unlocking.
    public var showUnlock = true
    /// Names of macOS sounds. A moment without one is silent.
    public var sounds: [SoundMoment: String] = [:]

    public var haptics = true
    /// Hovering and clicking do nothing while nothing is going on.
    public var opensOnlyWhenActive = false
    public var energySaving = EnergySaving.automatic
    /// Less movement on the island, whatever macOS is set to.
    public var reducesMotion = false
    public var hidesFromCapture = false
    public var didOnboard = false
    /// Not offered yet. It has no effect unless Perch was started for a Lock Screen test.
    public var showLockScreen = false
    public var lockShowsMedia = true
    public var lockShowsBattery = true
    public var lockShowsCalendar = true
    /// Event names can be read by anyone who sees the screen.
    public var lockShowsEventTitles = false
    public var lockShowsFocus = true
    public var lockShowsOverScreenSaver = false
    /// Notch corrections by display UUID.
    public var adjustments: [String: NotchAdjustment] = [:]

    public init() {}
}

/// Reads and writes `Preferences` as plain defaults keys, so each one is easy to inspect.
public struct PreferencesStore {
    private enum Key {
        static let expandOnHover = "expandOnHover"
        static let hoverDelay = "hoverDelay"
        static let displayChoice = "displayChoice"
        static let hideInFullScreen = "hideInFullScreen"
        static let hideInMissionControl = "hideInMissionControl"
        static let notchlessStyle = "notchlessStyle"
        static let hideIdleWithoutNotch = "hideIdleWithoutNotch"
        static let outline = "outline"
        static let showTwoActivities = "showTwoActivities"
        static let swipeToSkip = "swipeToSkip"
        static let naturalSkip = "naturalSkip"
        static let showMedia = "showMedia"
        static let mediaApp = "mediaApp"
        static let pausedTimeout = "pausedTimeout"
        static let peekOnTrackChange = "peekOnTrackChange"
        static let tidyTitles = "tidyTitles"
        static let hideWhenPlayerIsFront = "hideWhenPlayerIsFront"
        static let showVolume = "showVolume"
        static let showBrightness = "showBrightness"
        static let showPower = "showPower"
        static let showOutputChanges = "showOutputChanges"
        static let showBluetooth = "showBluetooth"
        static let showFocus = "showFocus"
        static let replaceSystemDisplays = "replaceSystemDisplays"
        static let showPercentages = "showPercentages"
        static let hudSpeed = "hudSpeed"
        static let hudDuration = "hudDuration"
        static let noticeDuration = "noticeDuration"
        static let lowBatteryLevels = "lowBatteryLevels"
        static let hideWhileGaming = "hideWhileGaming"
        static let focusReplacesWaveform = "focusReplacesWaveform"
        static let showCalendar = "showCalendar"
        static let openShowsCalendar = "openShowsCalendar"
        static let eventLeadMinutes = "eventLeadMinutes"
        static let hiddenCalendars = "hiddenCalendars"
        static let showDeclinedEvents = "showDeclinedEvents"
        static let showSubscribedCalendars = "showSubscribedCalendars"
        static let showLunarDates = "showLunarDates"
        static let calendarApp = "calendarApp"
        static let showUnlock = "showUnlock"
        static let sounds = "sounds"
        static let haptics = "haptics"
        static let opensOnlyWhenActive = "opensOnlyWhenActive"
        static let energySaving = "energySaving"
        static let reducesMotion = "reducesMotion"
        static let hidesFromCapture = "hidesFromCapture"
        static let didOnboard = "didOnboard"
        static let showLockScreen = "showLockScreen"
        static let lockShowsMedia = "lockShowsMedia"
        static let lockShowsBattery = "lockShowsBattery"
        static let lockShowsCalendar = "lockShowsCalendar"
        static let lockShowsEventTitles = "lockShowsEventTitles"
        static let lockShowsFocus = "lockShowsFocus"
        static let lockShowsOverScreenSaver = "lockShowsOverScreenSaver"
        static let adjustments = "notchAdjustments"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> Preferences {
        var p = Preferences()
        p.expandOnHover = defaults.object(forKey: Key.expandOnHover) as? Bool ?? p.expandOnHover
        p.hoverDelay = min(max(defaults.object(forKey: Key.hoverDelay) as? Double ?? p.hoverDelay, 0), 2)
        p.displayChoice = DisplayChoice(stored: defaults.string(forKey: Key.displayChoice))
        p.hideInFullScreen = defaults.object(forKey: Key.hideInFullScreen) as? Bool ?? p.hideInFullScreen
        p.hideInMissionControl = defaults.object(forKey: Key.hideInMissionControl) as? Bool ?? p.hideInMissionControl
        p.notchlessStyle = defaults.string(forKey: Key.notchlessStyle).flatMap(NotchlessStyle.init) ?? p.notchlessStyle
        p.hideIdleWithoutNotch = defaults.object(forKey: Key.hideIdleWithoutNotch) as? Bool ?? p.hideIdleWithoutNotch
        p.outline = defaults.string(forKey: Key.outline).flatMap(OutlineStyle.init) ?? p.outline
        func flag(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        p.showTwoActivities = flag(Key.showTwoActivities, p.showTwoActivities)
        p.swipeToSkip = flag(Key.swipeToSkip, p.swipeToSkip)
        p.naturalSkip = flag(Key.naturalSkip, p.naturalSkip)
        p.showMedia = flag(Key.showMedia, p.showMedia)
        p.mediaApp = defaults.string(forKey: Key.mediaApp).flatMap { $0.isEmpty ? nil : $0 }
        p.pausedTimeout = min(max(defaults.object(forKey: Key.pausedTimeout) as? Double ?? p.pausedTimeout, 0), 3600)
        p.peekOnTrackChange = flag(Key.peekOnTrackChange, p.peekOnTrackChange)
        p.tidyTitles = flag(Key.tidyTitles, p.tidyTitles)
        p.hideWhenPlayerIsFront = flag(Key.hideWhenPlayerIsFront, p.hideWhenPlayerIsFront)
        func seconds(_ key: String, _ fallback: TimeInterval) -> TimeInterval {
            min(max(defaults.object(forKey: key) as? Double ?? fallback, 0.5), 15)
        }
        p.showVolume = flag(Key.showVolume, p.showVolume)
        p.showBrightness = flag(Key.showBrightness, p.showBrightness)
        p.showPower = flag(Key.showPower, p.showPower)
        p.showOutputChanges = flag(Key.showOutputChanges, p.showOutputChanges)
        p.showBluetooth = flag(Key.showBluetooth, p.showBluetooth)
        p.showFocus = flag(Key.showFocus, p.showFocus)
        p.replaceSystemDisplays = flag(Key.replaceSystemDisplays, p.replaceSystemDisplays)
        p.showPercentages = flag(Key.showPercentages, p.showPercentages)
        p.hudSpeed = defaults.string(forKey: Key.hudSpeed).flatMap(HUDSpeed.init) ?? p.hudSpeed
        p.hudDuration = seconds(Key.hudDuration, p.hudDuration)
        p.noticeDuration = seconds(Key.noticeDuration, p.noticeDuration)
        p.lowBatteryLevels = (defaults.array(forKey: Key.lowBatteryLevels) as? [Int] ?? p.lowBatteryLevels).filter { (1...99).contains($0) }
        p.hideWhileGaming = flag(Key.hideWhileGaming, p.hideWhileGaming)
        p.focusReplacesWaveform = flag(Key.focusReplacesWaveform, p.focusReplacesWaveform)
        p.showCalendar = flag(Key.showCalendar, p.showCalendar)
        p.openShowsCalendar = flag(Key.openShowsCalendar, p.openShowsCalendar)
        p.eventLeadMinutes = min(max(defaults.object(forKey: Key.eventLeadMinutes) as? Double ?? p.eventLeadMinutes, 0), 240)
        p.hiddenCalendars = defaults.stringArray(forKey: Key.hiddenCalendars) ?? p.hiddenCalendars
        p.showDeclinedEvents = flag(Key.showDeclinedEvents, p.showDeclinedEvents)
        p.showSubscribedCalendars = flag(Key.showSubscribedCalendars, p.showSubscribedCalendars)
        p.showLunarDates = flag(Key.showLunarDates, p.showLunarDates)
        p.calendarApp = defaults.string(forKey: Key.calendarApp) ?? p.calendarApp
        p.showUnlock = flag(Key.showUnlock, p.showUnlock)
        for (key, value) in defaults.dictionary(forKey: Key.sounds) as? [String: String] ?? [:] {
            if let moment = SoundMoment(rawValue: key), !value.isEmpty { p.sounds[moment] = value }
        }
        p.haptics = flag(Key.haptics, p.haptics)
        p.opensOnlyWhenActive = flag(Key.opensOnlyWhenActive, p.opensOnlyWhenActive)
        p.energySaving = defaults.string(forKey: Key.energySaving).flatMap(EnergySaving.init) ?? p.energySaving
        p.reducesMotion = flag(Key.reducesMotion, p.reducesMotion)
        p.hidesFromCapture = flag(Key.hidesFromCapture, p.hidesFromCapture)
        p.didOnboard = flag(Key.didOnboard, p.didOnboard)
        p.showLockScreen = flag(Key.showLockScreen, p.showLockScreen)
        p.lockShowsMedia = flag(Key.lockShowsMedia, p.lockShowsMedia)
        p.lockShowsBattery = flag(Key.lockShowsBattery, p.lockShowsBattery)
        p.lockShowsCalendar = flag(Key.lockShowsCalendar, p.lockShowsCalendar)
        p.lockShowsEventTitles = flag(Key.lockShowsEventTitles, p.lockShowsEventTitles)
        p.lockShowsFocus = flag(Key.lockShowsFocus, p.lockShowsFocus)
        p.lockShowsOverScreenSaver = flag(Key.lockShowsOverScreenSaver, p.lockShowsOverScreenSaver)
        for (id, value) in defaults.dictionary(forKey: Key.adjustments) ?? [:] {
            guard let pair = value as? [Double], pair.count == 2 else { continue }
            p.adjustments[id] = NotchAdjustment(width: pair[0], height: pair[1])
        }
        return p
    }

    /// Writes only what changed. A slider saves many times a second.
    private func set(_ value: Any?, forKey key: String) {
        let old = defaults.object(forKey: key) as? NSObject
        if let value { if old != value as? NSObject { defaults.set(value, forKey: key) } } else if old != nil { defaults.removeObject(forKey: key) }
    }

    public func save(_ p: Preferences) {
        set(p.expandOnHover, forKey: Key.expandOnHover)
        set(p.hoverDelay, forKey: Key.hoverDelay)
        set(p.displayChoice.stored, forKey: Key.displayChoice)
        set(p.hideInFullScreen, forKey: Key.hideInFullScreen)
        set(p.hideInMissionControl, forKey: Key.hideInMissionControl)
        set(p.notchlessStyle.rawValue, forKey: Key.notchlessStyle)
        set(p.hideIdleWithoutNotch, forKey: Key.hideIdleWithoutNotch)
        set(p.outline.rawValue, forKey: Key.outline)
        set(p.showTwoActivities, forKey: Key.showTwoActivities)
        set(p.swipeToSkip, forKey: Key.swipeToSkip)
        set(p.naturalSkip, forKey: Key.naturalSkip)
        set(p.showMedia, forKey: Key.showMedia)
        set(p.mediaApp, forKey: Key.mediaApp)
        set(p.pausedTimeout, forKey: Key.pausedTimeout)
        set(p.peekOnTrackChange, forKey: Key.peekOnTrackChange)
        set(p.tidyTitles, forKey: Key.tidyTitles)
        set(p.hideWhenPlayerIsFront, forKey: Key.hideWhenPlayerIsFront)
        set(p.showVolume, forKey: Key.showVolume)
        set(p.showBrightness, forKey: Key.showBrightness)
        set(p.showPower, forKey: Key.showPower)
        set(p.showOutputChanges, forKey: Key.showOutputChanges)
        set(p.showBluetooth, forKey: Key.showBluetooth)
        set(p.showFocus, forKey: Key.showFocus)
        set(p.replaceSystemDisplays, forKey: Key.replaceSystemDisplays)
        set(p.showPercentages, forKey: Key.showPercentages)
        set(p.hudSpeed.rawValue, forKey: Key.hudSpeed)
        set(p.hudDuration, forKey: Key.hudDuration)
        set(p.noticeDuration, forKey: Key.noticeDuration)
        set(p.lowBatteryLevels, forKey: Key.lowBatteryLevels)
        set(p.hideWhileGaming, forKey: Key.hideWhileGaming)
        set(p.focusReplacesWaveform, forKey: Key.focusReplacesWaveform)
        set(p.showCalendar, forKey: Key.showCalendar)
        set(p.openShowsCalendar, forKey: Key.openShowsCalendar)
        set(p.eventLeadMinutes, forKey: Key.eventLeadMinutes)
        set(p.hiddenCalendars, forKey: Key.hiddenCalendars)
        set(p.showDeclinedEvents, forKey: Key.showDeclinedEvents)
        set(p.showSubscribedCalendars, forKey: Key.showSubscribedCalendars)
        set(p.showLunarDates, forKey: Key.showLunarDates)
        set(p.calendarApp, forKey: Key.calendarApp)
        set(p.showUnlock, forKey: Key.showUnlock)
        set(Dictionary(uniqueKeysWithValues: p.sounds.map { ($0.rawValue, $1) }), forKey: Key.sounds)
        set(p.haptics, forKey: Key.haptics)
        set(p.opensOnlyWhenActive, forKey: Key.opensOnlyWhenActive)
        set(p.energySaving.rawValue, forKey: Key.energySaving)
        set(p.reducesMotion, forKey: Key.reducesMotion)
        set(p.hidesFromCapture, forKey: Key.hidesFromCapture)
        set(p.didOnboard, forKey: Key.didOnboard)
        set(p.showLockScreen, forKey: Key.showLockScreen)
        set(p.lockShowsMedia, forKey: Key.lockShowsMedia)
        set(p.lockShowsBattery, forKey: Key.lockShowsBattery)
        set(p.lockShowsCalendar, forKey: Key.lockShowsCalendar)
        set(p.lockShowsEventTitles, forKey: Key.lockShowsEventTitles)
        set(p.lockShowsFocus, forKey: Key.lockShowsFocus)
        set(p.lockShowsOverScreenSaver, forKey: Key.lockShowsOverScreenSaver)
        set(p.adjustments.mapValues { [Double($0.width), Double($0.height)] }, forKey: Key.adjustments)
    }
}

/// Settings as a file, for a backup or another Mac.
public enum PreferencesFile {
    public enum Problem: Error { case notASettingsFile }

    private static let format = "Perch settings"

    public static func export(_ preferences: Preferences) throws -> Data {
        let defaults = MemoryDefaults()
        PreferencesStore(defaults: defaults).save(preferences)
        return try JSONSerialization.data(withJSONObject: ["format": format, "version": 1, "settings": defaults.values], options: [.prettyPrinted, .sortedKeys])
    }

    /// Reads a file with the same care as the stored settings: anything unknown or out of range is ignored.
    public static func read(_ data: Data) throws -> Preferences {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["format"] as? String == format, let values = root["settings"] as? [String: Any] else { throw Problem.notASettingsFile }
        var preferences = PreferencesStore(defaults: MemoryDefaults(values)).load()
        // A file must never be able to turn this on.
        preferences.showLockScreen = false
        preferences.didOnboard = true
        return preferences
    }
}

/// Keeps values in memory, for settings files, tests and checks. A temporary suite would leave an empty
/// file in the Preferences folder every time.
public final class MemoryDefaults: UserDefaults {
    public private(set) var values: [String: Any]
    /// Reports each change like the real thing, for checks.
    public var announcesChanges = false
    public private(set) var writes = 0

    public init(_ values: [String: Any] = [:]) {
        self.values = values
        super.init(suiteName: nil)!
    }

    public override func object(forKey key: String) -> Any? { values[key] }
    public override func string(forKey key: String) -> String? { values[key] as? String }
    public override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    public override func stringArray(forKey key: String) -> [String]? { values[key] as? [String] }
    public override func array(forKey key: String) -> [Any]? { values[key] as? [Any] }
    public override func set(_ value: Any?, forKey key: String) { write(value, key) }
    public override func set(_ value: Bool, forKey key: String) { write(value, key) }
    public override func set(_ value: Int, forKey key: String) { write(value, key) }
    public override func set(_ value: Double, forKey key: String) { write(value, key) }
    public override func removeObject(forKey key: String) { write(nil, key) }

    private func write(_ value: Any?, _ key: String) {
        values[key] = value
        writes += 1
        if announcesChanges { NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: self) }
    }
}
