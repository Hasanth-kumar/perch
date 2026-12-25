import SwiftUI

/// Every animation the island uses, in one place.
public enum Motion: Sendable, CaseIterable {
    case expand, collapse, adjust, quick

    private var spring: Spring {
        switch self {
        case .expand: Spring(response: 0.3, dampingRatio: 0.82)
        case .collapse: Spring(response: 0.25, dampingRatio: 0.95)
        case .adjust: Spring(response: 0.27, dampingRatio: 0.86)
        case .quick: Spring(response: 0.18, dampingRatio: 0.9)
        }
    }

    public func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .linear(duration: 0.01) : .spring(spring)
    }

    /// How long until the shape has visibly stopped.
    public func settleTime(reduceMotion: Bool) -> Duration {
        reduceMotion ? .milliseconds(50) : .seconds(min(spring.settlingDuration, 1))
    }
}
