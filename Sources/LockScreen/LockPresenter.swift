import AppKit
import IslandUI
import NotchGeometry
import PrivateBridge
import SwiftUI

/// Where the widgets are put.
@MainActor
public protocol LockSurface {
    /// Returns false if the windows could not be placed. They are then removed at once.
    func raise(_ windows: [NSWindow]) -> Bool
    func lower()
}

/// The real Lock Screen. Only created when the feature is armed.
@MainActor
public final class LockScreenSurface: LockSurface {
    private var space: LockScreenSpace?

    public init() {}

    public func raise(_ windows: [NSWindow]) -> Bool {
        if space == nil { space = LockScreenSpace() }
        guard let space else { return false }
        space.add(windows: windows.map(\.windowNumber))
        return true
    }

    public func lower() {
        space?.close()
        space = nil
    }
}

/// The normal desktop, for rehearsing. It never reaches the Lock Screen.
@MainActor
public final class DesktopSurface: LockSurface {
    public init() {}
    public func raise(_ windows: [NSWindow]) -> Bool { true }
    public func lower() {}
}

/// A window that can never take the keyboard, so typing always reaches the password field.
final class LockPanel: NSPanel {
    init(frame: CGRect, view: NSView, takesClicks: Bool) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = !takesClicks
        contentView = view
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    /// Even if an event for the keyboard arrives, it goes no further.
    override func keyDown(with event: NSEvent) {}
    override func performKeyEquivalent(with event: NSEvent) -> Bool { false }
}

private final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Puts the widgets up and takes them down. Taking down always works, however often it is called.
@MainActor
public final class LockPresenter {
    public private(set) var layout: LockLayout?
    public private(set) var windows: [NSWindow] = []
    /// Called when the time limit removed the widgets.
    public var onTimeOut: (() -> Void)?

    private let model: LockModel
    private let surface: any LockSurface
    private let marker: LockMarker
    private let watchdog: Watchdog
    private let timeLimit: Duration?
    private var limiter: Task<Void, Never>?

    public init(model: LockModel, surface: any LockSurface, marker: LockMarker, watchdog: Watchdog = Watchdog(), timeLimit: Duration?) {
        self.model = model
        self.surface = surface
        self.marker = marker
        self.watchdog = watchdog
        self.timeLimit = timeLimit
        watchdog.onUnexpectedUnlock = { [weak self] in self?.hide() }
    }

    /// Windows must not outlive the object that can take them down.
    isolated deinit { if isShowing { hide() } }

    public var isShowing: Bool { !windows.isEmpty }

    /// Returns false if nothing was shown. Nothing is left behind then.
    @discardableResult
    public func show(on screen: CGRect) -> Bool {
        let layout = LockLayout(screen: screen, hasRow: !model.pills.isEmpty, playerSize: model.hasPlayer ? LockModel.playerSize : nil)
        if isShowing {
            if layout == self.layout { return true }
            takeDownWindows()
        }
        guard layout.row != nil || layout.player != nil else {
            hide()
            return false
        }
        // The mark comes first. If the next lines crash, the next start knows.
        guard marker.set() else {
            hide()
            return false
        }
        watchdog.start()
        self.layout = layout
        // Only the player takes clicks, and its window is no larger than what it shows.
        if let row = layout.row {
            windows.append(LockPanel(frame: row, view: NSHostingView(rootView: LockRowView(model: model)), takesClicks: false))
        }
        if let player = layout.player {
            windows.append(LockPanel(frame: player, view: FirstClickView(rootView: IslandView(model: model.player)), takesClicks: true))
        }
        windows.forEach { $0.orderFrontRegardless() }
        guard surface.raise(windows) else {
            hide()
            return false
        }
        if let timeLimit, limiter == nil {
            limiter = Task { [weak self] in
                try? await Task.sleep(for: timeLimit)
                guard !Task.isCancelled, let self else { return }
                hide()
                onTimeOut?()
            }
        }
        return true
    }

    public func hide() {
        limiter?.cancel()
        limiter = nil
        takeDownWindows()
        surface.lower()
        layout = nil
        watchdog.stop()
        marker.clear()
    }

    private func takeDownWindows() {
        windows.forEach {
            $0.orderOut(nil)
            $0.close()
        }
        windows = []
    }
}
