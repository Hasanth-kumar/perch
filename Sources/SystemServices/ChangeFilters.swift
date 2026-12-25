import Foundation

/// Tells a volume change made by the user from one made by the system.
public struct VolumeFilter: Sendable {
    /// Devices restore their own level when they connect.
    static let quietAfterDeviceChange: TimeInterval = 1.2

    private var shown: VolumeState?
    private var deviceChanged: Date = .distantPast

    public init() {}

    public mutating func deviceDidChange(to state: VolumeState?, at now: Date) {
        shown = state
        deviceChanged = now
    }

    public mutating func shouldShow(_ state: VolumeState, isBluetooth: Bool, at now: Date) -> Bool {
        defer { shown = state }
        guard state != shown, now.timeIntervalSince(deviceChanged) > Self.quietAfterDeviceChange else { return false }
        if state.isMuted != shown?.isMuted { return true }
        // Headphones that lower music while you talk glide through every value.
        // The volume keys land exactly on sixteenths.
        if isBluetooth {
            let steps = state.level * 16
            return abs(steps - steps.rounded()) < 0.02
        }
        return true
    }
}

/// Tells a brightness key or slider from the slow drift of automatic brightness.
public struct BrightnessFilter: Sendable {
    /// Automatic brightness takes seconds to move this far. A key press takes a fraction of one.
    static let jump = 0.04
    static let window: TimeInterval = 0.25
    /// Once shown, follow every change until it has been quiet this long.
    static let linger: TimeInterval = 1

    private var recent: [(date: Date, value: Double)] = []
    private var activeUntil: Date = .distantPast

    public init(current: Double? = nil, at now: Date = .now) {
        if let current { recent = [(now, current)] }
    }

    public mutating func shouldShow(_ value: Double, at now: Date) -> Bool {
        // Keep one value from before the window, to compare with.
        while recent.count > 1, now.timeIntervalSince(recent[1].date) > Self.window { recent.removeFirst() }
        let isJump = recent.contains { abs($0.value - value) >= Self.jump }
        recent.append((now, value))
        if isJump { recent = [(now, value)] }
        guard isJump || now < activeUntil else { return false }
        activeUntil = now.addingTimeInterval(Self.linger)
        return true
    }
}

/// One brightness filter per display, usable from any thread.
///
/// Automatic brightness sends dozens of tiny changes a second for minutes at a time. Deciding
/// here means that none of them has to wake the main thread.
public final class BrightnessFilterBank: @unchecked Sendable {
    private let lock = NSLock()
    private var filters: [UInt32: BrightnessFilter]

    public init(_ filters: [UInt32: BrightnessFilter]) { self.filters = filters }

    public func shouldShow(_ value: Double, on display: UInt32, at now: Date) -> Bool {
        lock.withLock { filters[display]?.shouldShow(value, at: now) ?? false }
    }
}

/// Watches for the volume running away, which macOS has been reported to do by itself while
/// another app replaces its volume display. Perch then stops handling the keys at once.
public struct RunawayGuard: Sendable {
    static let limitPerSecond = 20
    static let sustained: TimeInterval = 1
    static let recovery: TimeInterval = 5

    private var changes: [Date] = []
    private var since: Date?
    private var last: Date = .distantPast
    public private(set) var isTripped = false

    public init() {}

    /// Records a change Perch did not make. Returns true if handling should stop now.
    public mutating func recordForeignChange(at now: Date) -> Bool {
        last = now
        changes.append(now)
        changes.removeAll { now.timeIntervalSince($0) > 1 }
        guard changes.count > Self.limitPerSecond else {
            since = nil
            return false
        }
        if since == nil { since = now }
        guard !isTripped, now.timeIntervalSince(since!) >= Self.sustained else { return false }
        isTripped = true
        return true
    }

    /// Handling may start again after things have been calm.
    public mutating func allowsHandling(at now: Date) -> Bool {
        if isTripped, now.timeIntervalSince(last) > Self.recovery {
            isTripped = false
            changes = []
            since = nil
        }
        return !isTripped
    }
}
