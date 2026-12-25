import Foundation
import IOKit.pwr_mgt

/// Stops the display and the Mac from sleeping by themselves. Closing the lid still works.
/// macOS ends this automatically if Perch quits.
@MainActor
public final class KeepAwake {
    public private(set) var isActive = false
    /// When it ends by itself, or nil if it lasts until turned off.
    public private(set) var end: Date?
    public var onChange: (() -> Void)?

    private var assertion = IOPMAssertionID(0)
    private var timer: Task<Void, Never>?

    public init() {}

    public func start(until end: Date?) {
        if !isActive {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Perch is keeping this Mac awake" as CFString, &assertion
            )
            guard result == kIOReturnSuccess else { return }
            isActive = true
        }
        self.end = end
        schedule()
        onChange?()
    }

    public func stop() {
        timer?.cancel()
        timer = nil
        guard isActive else { return }
        IOPMAssertionRelease(assertion)
        isActive = false
        end = nil
        onChange?()
    }

    /// Timers stand still while the Mac sleeps, so look at the clock again after waking.
    public func didWake() { if isActive { schedule() } }

    private func schedule() {
        timer?.cancel()
        guard let end else { return }
        guard end > .now else { return stop() }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            if !Task.isCancelled { self?.stop() }
        }
    }
}
