import AppKit
import CoreGraphics
import Foundation
import IslandCore
import NotchGeometry
import Testing
@testable import AppCore
@testable import DisplayManager
@testable import IslandUI
@testable import Preferences

@MainActor private func display(_ id: String, builtIn: Bool = false, main: Bool = false, notch: Bool = false) -> DisplaySnapshot {
    DisplaySnapshot(
        id: id, number: 1, name: id, isBuiltIn: builtIn, isMain: main,
        metrics: ScreenMetrics(frame: .zero, safeAreaTop: notch ? 32 : 0, leftArea: nil, rightArea: nil, menuBarHeight: 24),
        isFullScreen: false
    )
}

@MainActor @Suite struct DisplayChoiceTests {
    private let laptop = display("laptop", builtIn: true, notch: true)
    private let monitor = display("monitor", main: true)

    private func ids(_ displays: [DisplaySnapshot], _ choice: DisplayChoice) -> [String] {
        AppCoordinator.choose(displays, choice).map(\.id)
    }

    @Test func automaticPrefersTheNotch() {
        #expect(ids([monitor, laptop], .automatic) == ["laptop"])
    }

    @Test func automaticUsesTheMainDisplayWithTheLidClosed() {
        #expect(ids([display("other"), monitor], .automatic) == ["monitor"])
    }

    @Test func unpluggedChoiceFallsBack() {
        #expect(ids([laptop], .specific("monitor")) == ["laptop"])
        #expect(ids([laptop, monitor], .specific("monitor")) == ["monitor"])
    }

    @Test func allAndNone() {
        #expect(ids([laptop, monitor], .all) == ["laptop", "monitor"])
        #expect(ids([], .automatic).isEmpty)
    }
}

@MainActor @Suite struct SystemControllerTests {
    @Test func recognisesGames() {
        #expect(SystemController.isGame("public.app-category.games") && SystemController.isGame("public.app-category.puzzle-games"))
        #expect(!SystemController.isGame("public.app-category.music") && !SystemController.isGame(nil))
    }

    @Test func picksASymbolThatExists() {
        #expect(SystemController.symbol(["no.such.symbol", "headphones"]) == "headphones")
        #expect(SystemController.symbol(["no.such.symbol"]) == "speaker.wave.2.fill")
        for level in stride(from: 0, through: 100, by: 5) {
            let name = SystemController.batterySymbol(level)
            #expect(SystemController.symbol([name]) == name)
        }
    }
}

@Suite struct PlaybackScheduleTests {
    private let start = Date(timeIntervalSince1970: 5000)

    private func dates(rate: Double, elapsed: TimeInterval, step: TimeInterval, count: Int) -> [TimeInterval] {
        let position = PlaybackPosition(elapsed: elapsed, date: start, rate: rate)
        return PlaybackSchedule(position: position, step: step).entries(from: start, mode: .normal)
            .prefix(count).map { $0.timeIntervalSince(start) }
    }

    @Test func pausedMusicNeverRedraws() {
        #expect(dates(rate: 0, elapsed: 10, step: 1, count: 5) == [0])
    }

    @Test func ticksOnWholeSecondsOfTheTrack() {
        let ticks = dates(rate: 1, elapsed: 10.25, step: 1, count: 4)
        #expect(zip(ticks, [0, 0.75, 1.75, 2.75]).allSatisfy { abs($0 - $1) < 0.001 })
    }

    @Test func neverRedrawsFasterThanItCanBeSeen() {
        let ticks = dates(rate: 1, elapsed: 3, step: 0.0001, count: 50)
        #expect(zip(ticks.dropFirst(), ticks.dropFirst(2)).allSatisfy { $1 - $0 > 0.03 })
    }

    @Test func alwaysMovesForward() {
        for rate in [0.5, 1, 1.25, 2, 3] {
            let ticks = dates(rate: rate, elapsed: 97.3333, step: 1.37, count: 2000)
            #expect(ticks.count == 2000)
            #expect(zip(ticks.dropFirst(), ticks.dropFirst(2)).allSatisfy { $1 - $0 > 0.1 })
        }
    }
}

@MainActor @Suite struct MonthPageTests {
    private let page = SampleContent.calendar().page(for: SampleContent.calendar().today)

    @Test func findsTheDayUnderThePointer() {
        #expect(page.days.count == 42 && page.weekdays.count == 7)
        for index in page.days.indices { #expect(page.index(at: MonthPage.center(of: index)) == index) }
        for point in [CGPoint(x: -1, y: 5), CGPoint(x: 5, y: -1), CGPoint(x: page.size.width, y: 5), CGPoint(x: 5, y: page.size.height)] {
            #expect(page.index(at: point) == nil)
        }
    }

    @Test func putsDatesIntoWords() {
        #expect(page.days[0].number == "30" && !page.days[0].isInMonth)
        #expect(page.days[1].number == "1" && page.days[1].isInMonth)
        #expect(page.days[16].number == "16")
    }

    @Test func aNewTimeZoneStartsAgain() {
        let model = SampleContent.calendar()
        _ = model.page(for: model.today)
        model.gridDays = { _ in [] }
        #expect(model.page(for: model.today).days.isEmpty)
    }
}

@Suite struct PreferencesTests {
    private func withStore(_ body: (UserDefaults, PreferencesStore) -> Void) {
        let defaults = MemoryDefaults()
        body(defaults, PreferencesStore(defaults: defaults))
    }

    /// Values take the same trip as on disk, where macOS stores a property list.
    @Test func survivesBeingWrittenToDisk() throws {
        let defaults = MemoryDefaults()
        var p = Preferences()
        p.hoverDelay = 1
        p.sounds = [.charging: "Glass"]
        p.adjustments = ["A": NotchAdjustment(width: 3, height: -2)]
        PreferencesStore(defaults: defaults).save(p)
        let data = try PropertyListSerialization.data(fromPropertyList: defaults.values, format: .binary, options: 0)
        let values = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(PreferencesStore(defaults: MemoryDefaults(values)).load() == p)
    }

    @Test func emptyStoreGivesDefaults() {
        withStore { _, store in #expect(store.load() == Preferences()) }
    }

    @Test func savesAndLoadsEverything() {
        withStore { _, store in
            var p = Preferences()
            p.expandOnHover = false
            p.hoverDelay = 0.5
            p.displayChoice = .specific("ABC")
            p.hideInFullScreen = false
            p.hideInMissionControl = false
            p.notchlessStyle = .pill
            p.outline = .tinted
            p.showTwoActivities = false
            p.hideIdleWithoutNotch = true
            p.swipeToSkip = false
            p.naturalSkip = false
            p.showMedia = false
            p.mediaApp = "com.apple.Music"
            p.pausedTimeout = 5
            p.peekOnTrackChange = false
            p.tidyTitles = false
            p.hideWhenPlayerIsFront = true
            p.showVolume = false
            p.showBrightness = false
            p.showPower = false
            p.showOutputChanges = false
            p.showBluetooth = true
            p.showFocus = true
            p.replaceSystemDisplays = true
            p.showPercentages = false
            p.hudSpeed = .instant
            p.hudDuration = 2.5
            p.noticeDuration = 4
            p.lowBatteryLevels = [15]
            p.hideWhileGaming = true
            p.focusReplacesWaveform = true
            p.showCalendar = true
            p.openShowsCalendar = false
            p.eventLeadMinutes = 15
            p.hiddenCalendars = ["a", "b"]
            p.showDeclinedEvents = true
            p.showSubscribedCalendars = false
            p.showLunarDates = true
            p.calendarApp = "fantastical"
            p.showUnlock = false
            p.sounds = [.lowBattery: "Basso"]
            p.haptics = false
            p.opensOnlyWhenActive = true
            p.energySaving = .never
            p.reducesMotion = true
            p.hidesFromCapture = true
            p.didOnboard = true
            p.showLockScreen = true
            p.lockShowsMedia = false
            p.lockShowsBattery = false
            p.lockShowsCalendar = false
            p.lockShowsEventTitles = true
            p.lockShowsFocus = false
            p.lockShowsOverScreenSaver = true
            p.adjustments = ["ABC": NotchAdjustment(width: 4, height: -2)]
            store.save(p)
            #expect(store.load() == p)
        }
    }

    @Test func writesOnlyWhatChanged() {
        let defaults = MemoryDefaults(), store = PreferencesStore(defaults: defaults)
        var p = Preferences()
        p.mediaApp = "com.apple.Music"
        store.save(p)
        let before = defaults.writes
        store.save(p)
        #expect(defaults.writes == before)
        p.hudDuration = 2
        store.save(p)
        #expect(defaults.writes == before + 1)
        p.mediaApp = nil
        store.save(p)
        #expect(defaults.writes == before + 2 && store.load() == p)
    }

    @Test func badValuesFallBackToSafeOnes() {
        withStore { defaults, store in
            defaults.set(-5.0, forKey: "hoverDelay")
            defaults.set("hexagon", forKey: "notchlessStyle")
            defaults.set("sparkly", forKey: "outline")
            defaults.set(900.0, forKey: "hudDuration")
            defaults.set([0, 30, 400], forKey: "lowBatteryLevels")
            defaults.set(["A": [1.0], "B": "x"], forKey: "notchAdjustments")
            let p = store.load()
            #expect(p.hoverDelay == 0)
            #expect(p.notchlessStyle == .notch)
            #expect(p.outline == .automatic)
            #expect(p.hudDuration == 15 && p.lowBatteryLevels == [30])
            #expect(p.adjustments.isEmpty)
        }
    }
}

@MainActor @Suite struct SoundTests {
    @Test func everyOfferedSoundCanBeLoaded() {
        #expect(Sounds.names.count > 5)
        for name in Sounds.names { #expect(NSSound(named: name) != nil, "\(name) cannot be loaded") }
    }

    @Test func oneDeviceIsHeardOnce() {
        let start = ContinuousClock.now
        let first = Sounds.isDue(.deviceConnected, at: start), echo = Sounds.isDue(.deviceConnected, at: start + .seconds(2))
        let other = Sounds.isDue(.charging, at: start + .seconds(2)), later = Sounds.isDue(.deviceConnected, at: start + .seconds(9))
        #expect(first && !echo && other && later)
    }
}
