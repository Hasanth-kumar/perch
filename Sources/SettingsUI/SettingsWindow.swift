import AppKit
import SwiftUI

/// Opens the settings and welcome windows, and only one of each.
public final class SettingsWindows: NSObject, NSWindowDelegate {
    public let model: SettingsModel
    private var settings: NSWindow?
    private var welcome: NSWindow?

    public init(model: SettingsModel) {
        self.model = model
        super.init()
        model.coordinator.onPreferencesChange.append { [weak self] in
            // The welcome screen closes itself by saying it is done, and Settings can ask for it again.
            if $0.didOnboard { self?.welcome?.close() } else { self?.showWelcome() }
        }
    }

    public func showSettings(_ page: SettingsPage? = nil) {
        if let page { model.page = page }
        if settings == nil {
            let window = Self.makeSettings(model)
            window.delegate = self
            window.center()
            settings = window
        }
        bringForward(settings)
    }

    /// The welcome screen while it is still open, and settings otherwise.
    public func showCurrent() {
        welcome == nil ? showSettings() : showWelcome()
    }

    public func showWelcome() {
        if welcome == nil {
            let window = Self.makeWelcome(model)
            window.delegate = self
            window.center()
            welcome = window
        }
        bringForward(welcome)
    }

    public static func makeSettings(_ model: SettingsModel) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
        window.title = model.page.title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.setContentSize(NSSize(width: 740, height: 580))
        window.isReleasedWhenClosed = false
        // Otherwise it stays on the desktop where it was first opened, and seems not to open at all.
        window.collectionBehavior.insert(.moveToActiveSpace)
        return window
    }

    public static func makeWelcome(_ model: SettingsModel, step: Int = 0) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(model: model, step: step)))
        window.title = "Welcome to Perch"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        // Otherwise it stays on the desktop where it was first opened, and seems not to open at all.
        window.collectionBehavior.insert(.moveToActiveSpace)
        return window
    }

    private func bringForward(_ window: NSWindow?) {
        model.refresh()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    public func windowDidBecomeKey(_ notification: Notification) { model.refresh() }

    public func windowWillClose(_ notification: Notification) {
        let window = notification.object as? NSWindow
        if window === welcome {
            welcome = nil
            // Closing it counts as done. Asking again at every start would be a nuisance.
            model.preferences.didOnboard = true
        } else if window === settings {
            settings = nil
        }
    }
}
