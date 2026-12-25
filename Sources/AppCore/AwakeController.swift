import AppKit
import IslandCore
import SystemServices

/// Shows on the island that Perch is keeping the Mac awake, and for how long.
public final class AwakeController {
    static let activityID = ActivityID("awake")
    public let awake = KeepAwake()
    private let coordinator: AppCoordinator
    private var wasActive = false
    private var observer: NSObjectProtocol?

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        awake.onChange = { [weak self] in self?.update() }
    }

    public func start() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.awake.didWake() } }
    }

    public func stop() {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
        awake.stop()
    }

    private func update() {
        defer { wasActive = awake.isActive }
        guard awake.isActive else { return coordinator.broadcast(.activityEnded(Self.activityID)) }
        let activity = Activity(
            id: Self.activityID, priority: .utility, title: "Keeping this Mac awake", symbolName: "cup.and.saucer.fill",
            value: "On", countdown: awake.end
        )
        coordinator.broadcast(wasActive ? .activityUpdated(activity) : .activityStarted(activity))
    }
}
