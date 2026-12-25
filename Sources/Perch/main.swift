import AppCore
import AppKit
import SettingsUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator = AppCoordinator()
    private lazy var media = MediaController(coordinator: coordinator)
    private lazy var system = SystemController(coordinator: coordinator)
    private lazy var calendar = CalendarController(coordinator: coordinator)
    private lazy var awake = AwakeController(coordinator: coordinator)
    private lazy var lockScreen = LockScreenController(coordinator: coordinator, media: media, system: system)
    private lazy var windows = SettingsWindows(model: SettingsModel(coordinator: coordinator, calendar: calendar, system: system))
    private lazy var statusMenu = StatusMenu(coordinator: coordinator, media: media, awake: awake) { [weak self] in
        self?.windows.showSettings()
    }
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Shows the island over full-screen apps too, for trying it out.
        if CommandLine.arguments.contains("--preview") { coordinator.showsOverFullScreen = true }
        coordinator.start()
        media.start()
        system.start()
        calendar.start()
        awake.start()
        lockScreen.start()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Perch")
        item.menu = statusMenu.makeMenu()
        statusItem = item
        NSApp.mainMenu = Self.mainMenu()

        if !coordinator.preferences.didOnboard { windows.showWelcome() }
    }

    /// Opening Perch again while it runs is how people look for its settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // `hasVisibleWindows` is no help here, because the island is always one.
        windows.showCurrent()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        lockScreen.stop()
        awake.stop()
        calendar.stop()
        system.stop()
        media.stop()
        coordinator.stop()
    }

    /// Perch has no menu bar of its own, but the usual shortcuts still need a menu to work.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let submenu = NSMenu(title: title), parent = NSMenuItem()
            items.forEach { submenu.addItem(withTitle: $0.0, action: $0.1, keyEquivalent: $0.2) }
            parent.submenu = submenu
            main.addItem(parent)
        }
        add("Perch", [("Quit Perch", #selector(NSApplication.terminate(_:)), "q")])
        add("Edit", [
            ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        add("Window", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")])
        return main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
