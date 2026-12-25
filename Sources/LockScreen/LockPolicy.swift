import Foundation

/// Decides whether anything may be on the Lock Screen. Pure.
///
/// Every condition has to hold at once, and the starting value of each one is the safe one.
public struct LockPolicy: Equatable, Sendable {
    /// The user turned the feature on.
    public var isEnabled = false
    /// This build and launch are allowed to touch the real Lock Screen at all.
    public var isArmed = false
    public var isLocked = false
    /// False while another user's session is in front.
    public var isSessionActive = true
    public var isDisplayAsleep = false
    public var isScreenSaverRunning = false
    public var showsOverScreenSaver = false
    public var hasContent = false
    /// The time limit for test runs has passed. Cleared by unlocking.
    public private(set) var isTimedOut = false
    /// Something failed. Stays set until the app is started again.
    public private(set) var hasFailed = false

    public init() {}

    public var mayShow: Bool {
        isArmed && isEnabled && isLocked && isSessionActive && !isDisplayAsleep && hasContent && !isTimedOut && !hasFailed
            && (!isScreenSaverRunning || showsOverScreenSaver)
    }

    public mutating func timeOut() { isTimedOut = true }
    public mutating func fail() { hasFailed = true }

    public mutating func setLocked(_ locked: Bool) {
        isLocked = locked
        if !locked { isTimedOut = false }
    }
}
