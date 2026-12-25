import AppCore
import AppKit
import CalendarServices
import IslandCore
import Observation
import Preferences
import ServiceManagement
import SwiftUI
import SystemServices
import UniformTypeIdentifiers

/// Named by its type, because the `@State` macro needs Xcode's plugin. See `IslandUI`.
typealias ViewState<Value> = SwiftUI.State<Value>

public enum SettingsPage: String, CaseIterable, Identifiable {
    case general, island, gestures, media, levels, notices, calendar, permissions, about

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .island: "Island"
        case .gestures: "Gestures"
        case .media: "Media"
        case .levels: "Volume & Brightness"
        case .notices: "Notices & Sounds"
        case .calendar: "Calendar"
        case .permissions: "Permissions"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .island: "capsule.tophalf.filled"
        case .gestures: "hand.draw"
        case .media: "play.circle"
        case .levels: "speaker.wave.2"
        case .notices: "bell"
        case .calendar: "calendar"
        case .permissions: "hand.raised"
        case .about: "info.circle"
        }
    }
}

/// What macOS lets Perch do, in words the pages can show.
enum Access {
    case allowed, notAsked, denied
}

/// Connects the pages to the running app. Every change takes effect at once.
@Observable
public final class SettingsModel {
    public var page = SettingsPage.general
    /// A copy of the app's preferences. Writing to it changes them.
    public var preferences: Preferences {
        didSet {
            guard preferences != oldValue, preferences != coordinator.preferences else { return }
            let latest = preferences
            coordinator.updatePreferences { $0 = latest }
        }
    }

    private(set) var calendarAccess = Access.notAsked
    private(set) var bluetoothAccess = Access.notAsked
    private(set) var focusAccess = Access.notAsked
    private(set) var keysAccess = Access.notAsked
    private(set) var isLoginItem = false
    private(set) var loginItemProblem: String?
    private(set) var calendars: [CalendarSource] = []
    private(set) var displays: [(id: String, name: String)] = []

    @ObservationIgnored let coordinator: AppCoordinator
    @ObservationIgnored let calendar: CalendarController
    @ObservationIgnored let system: SystemController

    public init(coordinator: AppCoordinator, calendar: CalendarController, system: SystemController) {
        self.coordinator = coordinator
        self.calendar = calendar
        self.system = system
        preferences = coordinator.preferences
        coordinator.onPreferencesChange.append { [weak self] in self?.preferences = $0 }
        system.onAccessChange = { [weak self] in self?.refresh() }
        refresh()
    }

    /// Permissions change in System Settings, so look again whenever the window comes forward.
    public func refresh() {
        func access(_ value: Bool?) -> Access { value.map { $0 ? .allowed : .denied } ?? .notAsked }
        calendarAccess = access(calendar.isAllowed)
        bluetoothAccess = access(AccessoryMonitor.isAllowed)
        focusAccess = FocusMonitor.isAllowed ? .allowed : .notAsked
        keysAccess = MediaKeyTap.isAllowed ? .allowed : .notAsked
        calendars = calendar.calendars
        displays = coordinator.displayManager.displays.map { ($0.id, $0.name) }
        isLoginItem = SMAppService.mainApp.status == .enabled
        system.retryPermissions()
    }

    // MARK: - Login item

    func setLoginItem(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginItemProblem = SMAppService.mainApp.status == .requiresApproval ? "Allow Perch in System Settings, under General, Login Items." : nil
        } catch {
            loginItemProblem = "macOS did not accept this: \(error.localizedDescription)"
        }
        isLoginItem = SMAppService.mainApp.status == .enabled
    }

    // MARK: - Permissions

    func turnOnCalendar() async {
        if await calendar.requestAccess() {
            preferences.showCalendar = true
            calendar.start()
        } else {
            preferences.showCalendar = false
        }
        // The list of calendars arrives a moment later.
        try? await Task.sleep(for: .milliseconds(400))
        refresh()
    }

    func turnOnBluetooth() {
        preferences.showBluetooth = true
        refresh()
    }

    func chooseFocusFolder() {
        if FocusMonitor.isAllowed { return preferences.showFocus = true }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.showsHiddenFiles = true
        panel.directoryURL = FocusMonitor.folder
        panel.prompt = "Allow"
        panel.message = "macOS keeps the current Focus in this folder. Choose “Allow” to let Perch read it."
        if panel.runModal() == .OK { preferences.showFocus = FocusMonitor.isAllowed }
        refresh()
    }

    func turnOnKeys() {
        preferences.replaceSystemDisplays = true
        if !MediaKeyTap.isAllowed { MediaKeyTap.requestAccess() }
        refresh()
    }

    func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension")!)
    }

    // MARK: - Files

    func exportSettings() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Perch Settings.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try PreferencesFile.export(preferences).write(to: url) } catch { tell("The settings could not be saved", error.localizedDescription) }
    }

    func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            preferences = try PreferencesFile.read(Data(contentsOf: url))
        } catch {
            tell("This is not a Perch settings file", "Choose a file that was made with Export.")
        }
    }

    func resetSettings() {
        let alert = NSAlert()
        alert.messageText = "Reset all settings?"
        alert.informativeText = "Everything goes back to how Perch first came. Permissions stay as they are."
        alert.addButton(withTitle: "Reset").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        var fresh = Preferences()
        fresh.didOnboard = true
        preferences = fresh
    }

    private func tell(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    // MARK: - Examples

    /// Shows a level on the real island without changing anything.
    func showLevelExample() {
        Task {
            for step in 0..<5 {
                let level = 0.4 + Double(step) * 0.0625
                coordinator.show(TransientEvent(
                    key: "example", rank: .hud, title: "Volume", symbolName: "speaker.wave.2.fill",
                    value: preferences.showPercentages ? "\(Int((level * 100).rounded()))%" : nil, level: level,
                    duration: .seconds(preferences.hudDuration)
                ))
                try? await Task.sleep(for: .milliseconds(130))
            }
        }
    }

    func showNoticeExample() {
        coordinator.show(TransientEvent(
            key: "example", rank: .notification, title: "Headphones", symbolName: "headphones", value: "82%", level: 0.82,
            showsTitle: true, duration: .seconds(preferences.noticeDuration)
        ))
    }
}
