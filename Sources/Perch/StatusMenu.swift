import AppCore
import AppKit
import IslandCore

/// The menu bar item: things to do right now. Choices live in the settings window.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let coordinator: AppCoordinator
    private let media: MediaController
    private let awake: AwakeController
    private let openSettings: () -> Void

    private static let durations: [(title: String, hours: Double?)] = [
        ("30 Minutes", 0.5), ("1 Hour", 1), ("2 Hours", 2), ("5 Hours", 5), ("Until I Turn It Off", nil),
    ]

    init(coordinator: AppCoordinator, media: MediaController, awake: AwakeController, openSettings: @escaping () -> Void) {
        self.coordinator = coordinator
        self.media = media
        self.awake = awake
        self.openSettings = openSettings
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        return menu
    }

    /// Built each time it opens, so it never shows anything out of date.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let playing = media.current {
            let title = NSMenuItem(title: playing.artist.isEmpty ? playing.title : "\(playing.title) — \(playing.artist)", action: nil, keyEquivalent: "")
            title.isEnabled = false
            menu.addItem(title)
            menu.addItem(item(playing.isPlaying ? "Pause" : "Play", #selector(playPause)))
            let next = item("Next", #selector(next)), previous = item("Previous", #selector(previous))
            next.isEnabled = playing.canSkipTracks
            previous.isEnabled = playing.canSkipTracks
            menu.addItem(next)
            menu.addItem(previous)
            menu.addItem(item("Open Player", #selector(openPlayer)))
            menu.addItem(.separator())
        }
        let keepAwake = item("Keep Awake", nil)
        keepAwake.state = awake.awake.isActive ? .on : .off
        keepAwake.submenu = awakeMenu()
        menu.addItem(keepAwake)
        if coordinator.hasDismissed { menu.addItem(item("Bring Back What I Dismissed", #selector(restore))) }
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(settings), key: ","))
        menu.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func item(_ title: String, _ action: Selector?, key: String = "", value: Any? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.representedObject = value
        return item
    }

    private func awakeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for duration in Self.durations { menu.addItem(item(duration.title, #selector(startAwake(_:)), value: duration.hours)) }
        if awake.awake.isActive {
            menu.addItem(.separator())
            menu.addItem(item("Turn Off", #selector(stopAwake)))
        }
        return menu
    }

    @objc private func playPause() { media.perform(.togglePlayPause) }
    @objc private func next() { media.perform(.next) }
    @objc private func previous() { media.perform(.previous) }
    @objc private func openPlayer() { media.perform(.openSource) }
    @objc private func restore() { coordinator.broadcast(.restoreDismissed) }
    @objc private func settings() { openSettings() }
    @objc private func stopAwake() { awake.awake.stop() }
    @objc private func startAwake(_ sender: NSMenuItem) {
        awake.awake.start(until: (sender.representedObject as? Double).map { .now + $0 * 3600 })
    }
}
