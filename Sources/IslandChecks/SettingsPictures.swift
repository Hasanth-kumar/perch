import AppCore
import AppKit
import CalendarServices
import Preferences
import SettingsUI
import SwiftUI

/// Pictures of every settings page and the welcome screen, taken from the real windows.
enum SettingsPictures {
    private struct SampleCalendars: EventProviding {
        var isAllowed: Bool? { true }
        func requestAccess() async -> Bool { true }
        func events(from start: Date, to end: Date) async -> [CalendarEvent] { [] }
        func calendars() async -> [CalendarSource] { ["Work", "Home", "Classes", "Holidays"].map { CalendarSource(id: $0, title: $0) } }
    }

    static func save(to folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let coordinator = AppCoordinator(store: PreferencesStore(defaults: MemoryDefaults()))
        coordinator.updatePreferences {
            $0.didOnboard = true
            $0.showCalendar = true
            $0.hiddenCalendars = ["Holidays"]
            $0.sounds = [.lowBattery: "Submarine"]
        }
        let calendar = CalendarController(coordinator: coordinator, provider: SampleCalendars())
        calendar.start()
        coordinator.displayManager.start()
        try? await Task.sleep(for: .milliseconds(500))
        let model = SettingsModel(coordinator: coordinator, calendar: calendar, system: SystemController(coordinator: coordinator))
        let settings = SettingsWindows.makeSettings(model)
        await place(settings)
        for page in SettingsPage.allCases {
            model.page = page
            await capture(settings, to: folder.appending(path: "settings-\(page.rawValue).png"))
        }
        // The rows of the real list, because words on glass are easy to miss in a picture.
        let rows = tables(in: settings.contentView).map(\.numberOfRows).max() ?? 0
        print(rows == SettingsPage.allCases.count ? "PASS the sidebar lists all \(rows) pages" : "FAIL the sidebar lists \(rows) of \(SettingsPage.allCases.count) pages")
        settings.appearance = NSAppearance(named: .aqua)
        for page in [SettingsPage.general, .levels, .calendar] {
            model.page = page
            await capture(settings, to: folder.appending(path: "light-\(page.rawValue).png"))
        }
        settings.close()
        for step in 0..<3 {
            let welcome = SettingsWindows.makeWelcome(model, step: step)
            await place(welcome)
            await capture(welcome, to: folder.appending(path: "welcome-\(step + 1).png"))
            welcome.close()
        }
        calendar.stop()
        coordinator.displayManager.stop()
    }

    /// Behind the wallpaper, because macOS moves windows with a title bar back onto the screen.
    private static func place(_ window: NSWindow) async {
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(600))
    }

    private static func tables(in view: NSView?) -> [NSTableView] {
        guard let view else { return [] }
        return (view as? NSTableView).map { [$0] } ?? view.subviews.flatMap { tables(in: $0) }
    }

    /// Asks the window server for this process's own window, which needs no permission.
    /// The function is gone from the SDK but not from macOS, so it is looked up by name. Used by the checks only.
    private static func capture(_ window: NSWindow, to url: URL) async {
        try? await Task.sleep(for: .milliseconds(450))
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let includingWindow: UInt32 = 1 << 3, boundsIgnoreFraming: UInt32 = 1 << 0
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              let image = unsafeBitCast(symbol, to: Capture.self)(.null, includingWindow, UInt32(window.windowNumber), boundsIgnoreFraming)?.takeRetainedValue()
        else { return print("FAIL no picture of \(url.lastPathComponent)") }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
    }
}
