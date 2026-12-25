import AppKit
import NotchGeometry
import PrivateBridge

public struct DisplaySnapshot: Equatable, Sendable, Identifiable {
    /// The display's UUID, which survives reconnecting and restarting.
    public let id: String
    /// Core Graphics' number for it, which can change.
    public let number: CGDirectDisplayID
    public let name: String
    public let isBuiltIn: Bool
    public let isMain: Bool
    public let metrics: ScreenMetrics
    public let isFullScreen: Bool
}

/// Watches displays, resolution, Spaces and wake. Event driven: it never polls.
public final class DisplayManager {
    public private(set) var displays: [DisplaySnapshot] = []
    public var onChange: (([DisplaySnapshot]) -> Void)?

    private let spaces = SpaceReader()
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pending: Task<Void, Never>?

    public init() {}

    public var canDetectFullScreen: Bool { spaces != nil }

    public func start() {
        guard observers.isEmpty else { return }
        observe(.default, NSApplication.didChangeScreenParametersNotification)
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification)
        observe(workspace, NSWorkspace.screensDidWakeNotification)
        observe(workspace, NSWorkspace.didWakeNotification)
        refresh()
    }

    public func stop() {
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        pending?.cancel()
        pending = nil
    }

    public func refresh() {
        let latest = Self.read(spaces?.fullScreenReport() ?? FullScreenReport(displays: []))
        guard latest != displays else { return }
        displays = latest
        onChange?(latest)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        }
        observers.append((center, token))
    }

    /// Display changes arrive in bursts, so wait for them to finish.
    private func scheduleRefresh() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private static func read(_ fullScreen: FullScreenReport) -> [DisplaySnapshot] {
        NSScreen.screens.compactMap { screen in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return nil }
            let id = CFUUIDCreateString(nil, uuid) as String
            return DisplaySnapshot(
                id: id,
                number: number,
                name: screen.localizedName,
                isBuiltIn: CGDisplayIsBuiltin(number) != 0,
                isMain: number == CGMainDisplayID(),
                metrics: ScreenMetrics(
                    frame: screen.frame,
                    safeAreaTop: screen.safeAreaInsets.top,
                    leftArea: screen.auxiliaryTopLeftArea,
                    rightArea: screen.auxiliaryTopRightArea,
                    menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY
                ),
                isFullScreen: fullScreen.contains(id)
            )
        }
    }
}
