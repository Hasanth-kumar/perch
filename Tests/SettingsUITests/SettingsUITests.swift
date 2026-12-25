import AppCore
import CalendarServices
import Foundation
import Testing
@testable import Preferences
@testable import SettingsUI

private let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")

private func code(in folders: [String]) -> String {
    folders.flatMap { folder -> [String] in
        let files = FileManager.default.enumerator(at: sources.appending(path: folder), includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.filter { $0.pathExtension == "swift" }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
    }.joined(separator: "\n")
}

private let names = Mirror(reflecting: Preferences()).children.compactMap(\.label)

@Suite struct CoverageTests {
    @Test func everyPreferenceHasAControlOrAReason() {
        let pages = code(in: ["SettingsUI"])
        #expect(names.count > 45)
        for name in names {
            let hasControl = pages.contains("preferences.\(name)")
            if let reason = SettingsCatalog.notOffered[name] {
                #expect(!hasControl, "\(name) has a control, but is listed as not offered: \(reason)")
            } else {
                #expect(hasControl, "\(name) has no control")
            }
        }
        #expect(Set(SettingsCatalog.notOffered.keys).isSubset(of: names))
    }

    /// A switch that nothing reads would look as if it worked.
    @Test func everyPreferenceIsUsedByTheApp() {
        let app = code(in: ["AppCore", "Perch"])
        for name in names {
            #expect(app.range(of: #"(preferences|\bp|settings)\.\#(name)\b"#, options: .regularExpression) != nil, "\(name) is never read")
        }
    }
}

@Suite struct PreferencesFileTests {
    private func changed() -> Preferences {
        var p = Preferences()
        p.hoverDelay = 0.4
        p.displayChoice = .specific("ABC")
        p.outline = .tinted
        p.mediaApp = "com.spotify.client"
        p.sounds = [.charging: "Glass", .unlocked: "Pop"]
        p.lowBatteryLevels = [15, 5]
        p.hiddenCalendars = ["x"]
        p.energySaving = .always
        p.didOnboard = true
        return p
    }

    @Test func comesBackTheSame() throws {
        #expect(try PreferencesFile.read(PreferencesFile.export(changed())) == changed())
        var fresh = Preferences()
        fresh.didOnboard = true
        #expect(try PreferencesFile.read(PreferencesFile.export(Preferences())) == fresh)
    }

    @Test func leavesTheRealSettingsAlone() throws {
        let before = PreferencesStore().load()
        _ = try PreferencesFile.read(PreferencesFile.export(changed()))
        #expect(PreferencesStore().load() == before)
        // And no files behind.
        let folder = URL.libraryDirectory.appending(path: "Preferences")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        #expect(!names.contains { $0.hasPrefix("perch.scratch") })
    }

    @Test(arguments: ["", "{}", "[1]", "not json", #"{"format":"Other","settings":{}}"#, #"{"format":"Perch settings"}"#])
    func refusesOtherFiles(text: String) {
        #expect(throws: PreferencesFile.Problem.self) { try PreferencesFile.read(Data(text.utf8)) }
    }

    @Test func ignoresNonsenseAndDangerousValues() throws {
        let text = #"{"format":"Perch settings","settings":{"hoverDelay":-9,"hudDuration":"long","outline":"x","sounds":{"charging":5},"unknown":[null],"showLockScreen":true,"expandOnHover":false}}"#
        let p = try PreferencesFile.read(Data(text.utf8))
        #expect(p.hoverDelay == 0 && p.hudDuration == Preferences().hudDuration && p.outline == .automatic && p.sounds.isEmpty)
        #expect(!p.expandOnHover)
        // A file cannot switch on the Lock Screen.
        #expect(!p.showLockScreen)
    }
}

@MainActor @Suite(.serialized) struct SettingsModelTests {
    private struct NoCalendar: EventProviding {
        var isAllowed: Bool? { false }
        func requestAccess() async -> Bool { false }
        func events(from start: Date, to end: Date) async -> [CalendarEvent] { [] }
        func calendars() async -> [CalendarSource] { [] }
    }

    private func make() -> (AppCoordinator, SettingsModel, PreferencesStore) {
        let store = PreferencesStore(defaults: MemoryDefaults()), coordinator = AppCoordinator(store: store)
        let model = SettingsModel(
            coordinator: coordinator, calendar: CalendarController(coordinator: coordinator, provider: NoCalendar()),
            system: SystemController(coordinator: coordinator)
        )
        return (coordinator, model, store)
    }

    @Test func aChangeReachesTheAppAndTheDisk() {
        let (coordinator, model, store) = make()
        model.preferences.hoverDelay = 0.5
        #expect(coordinator.preferences.hoverDelay == 0.5 && store.load().hoverDelay == 0.5)
    }

    @Test func theWindowFollowsChangesFromElsewhere() {
        let (coordinator, model, _) = make()
        coordinator.updatePreferences { $0.showVolume = false }
        #expect(!model.preferences.showVolume)
        // And does not send them round in circles.
        model.preferences.showVolume = true
        #expect(coordinator.preferences.showVolume && model.preferences.showVolume)
    }

    @Test func aRefusedPermissionTurnsTheSwitchBackOff() async {
        let (coordinator, model, _) = make()
        model.preferences.showCalendar = true
        await model.turnOnCalendar()
        #expect(!coordinator.preferences.showCalendar)
    }
}
