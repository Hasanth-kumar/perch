import Foundation
import IOKit.ps

public struct PowerState: Equatable, Sendable {
    /// From 0 to 100.
    public var percent: Int
    public var isPluggedIn: Bool
    public var isCharging: Bool
    public var isFull: Bool

    public init(percent: Int, isPluggedIn: Bool, isCharging: Bool, isFull: Bool = false) {
        self.percent = percent
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
        self.isFull = isFull
    }
}

public enum PowerNotice: Equatable, Sendable {
    case charging(Int)
    /// Connected but not charging, for example held at 80 %.
    case pluggedIn(Int)
    case unplugged(Int)
    case low(Int)
    case full
    case lowPowerMode(Bool)
}

/// Decides which power changes are worth showing. Pure.
public struct PowerPolicy: Sendable {
    public var lowLevels: [Int]
    private var state: PowerState?
    private var isLowPower: Bool?
    /// The lowest level already announced since the last charge.
    private var announced: Int?

    public init(lowLevels: [Int] = [20, 10, 5]) {
        self.lowLevels = lowLevels
    }

    public mutating func update(_ new: PowerState) -> PowerNotice? {
        defer { state = new }
        guard let old = state else {
            // Starting up at 8 % should not announce 20 %.
            if !new.isPluggedIn { announced = lowLevels.filter { new.percent <= $0 }.min() }
            return nil
        }
        if new.isPluggedIn {
            announced = nil
            if !old.isPluggedIn { return new.isCharging ? .charging(new.percent) : .pluggedIn(new.percent) }
            // Charging often begins a moment after the cable.
            if new.isCharging, !old.isCharging, new.percent == old.percent { return .charging(new.percent) }
            if new.isFull, !old.isFull { return .full }
            return nil
        }
        if let level = lowLevels.filter({ new.percent <= $0 }).min(), announced.map({ level < $0 }) ?? true {
            announced = level
            return .low(new.percent)
        }
        return old.isPluggedIn ? .unplugged(new.percent) : nil
    }

    public mutating func update(isLowPowerMode: Bool) -> PowerNotice? {
        defer { isLowPower = isLowPowerMode }
        guard let isLowPower, isLowPower != isLowPowerMode else { return nil }
        return .lowPowerMode(isLowPowerMode)
    }
}

/// Reports battery and charger changes. Event driven, and needs no permission.
@MainActor
public final class PowerMonitor {
    public private(set) var state: PowerState?
    public var onNotice: ((PowerNotice) -> Void)?

    private var policy = PowerPolicy()
    private var source: CFRunLoopSource?
    private var observer: NSObjectProtocol?

    public init() {}

    public func start(lowLevels: [Int]) {
        policy.lowLevels = lowLevels
        guard source == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.refresh() }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        observer = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refreshMode() } }
        refresh()
        refreshMode()
    }

    public func stop() {
        if let source { CFRunLoopSourceInvalidate(source) }
        source = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        policy = PowerPolicy(lowLevels: policy.lowLevels)
        state = nil
    }

    private func refresh() {
        // Macs without a battery have no internal power source, and nothing to report.
        guard let latest = Self.read(), latest != state else { return }
        state = latest
        if let notice = policy.update(latest) { onNotice?(notice) }
    }

    private func refreshMode() {
        if let notice = policy.update(isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled) { onNotice?(notice) }
    }

    static func read() -> PowerState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = values[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = values[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return PowerState(
                percent: Int((Double(current) / Double(maximum) * 100).rounded()),
                isPluggedIn: values[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                isCharging: values[kIOPSIsChargingKey] as? Bool ?? false,
                isFull: values[kIOPSIsChargedKey] as? Bool ?? false
            )
        }
        return nil
    }
}
