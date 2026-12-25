import CoreGraphics
import Foundation

public enum SwipeDirection: Sendable, CaseIterable {
    case up, down, left, right

    public var isVertical: Bool { self == .up || self == .down }
}

/// One scroll event, already converted to finger movement: +x is right, +y is down.
public struct ScrollSample: Sendable {
    public enum Phase: Sendable { case began, changed, ended, cancelled, none }

    public var phase: Phase
    public var isMomentum: Bool
    public var dx: CGFloat
    public var dy: CGFloat
    public var time: TimeInterval

    public init(phase: Phase, isMomentum: Bool = false, dx: CGFloat = 0, dy: CGFloat = 0, time: TimeInterval) {
        self.phase = phase
        self.isMomentum = isMomentum
        self.dx = dx
        self.dy = dy
        self.time = time
    }
}

public enum SwipeOutput: Equatable, Sendable {
    case ignored
    /// Progress runs from 0 to 1 and falls again if the fingers go back.
    case tracking(SwipeDirection, progress: CGFloat)
    case committed(SwipeDirection)
    case cancelled
}

/// Turns two-finger scrolling into at most one swipe per touch.
///
/// Mouse wheels never swipe, because their events carry no phase. Momentum is
/// ignored, because it arrives after the fingers have left the trackpad.
public struct SwipeRecognizer: Sendable {
    public struct Configuration: Sendable {
        /// Travel that completes a swipe.
        public var threshold: CGFloat = 44
        /// Travel before the direction is fixed as horizontal or vertical.
        public var axisLock: CGFloat = 6
        /// A quick flick completes with less travel.
        public var flickVelocity: CGFloat = 500
        public var flickTravel: CGFloat = 16

        public init() {}
    }

    private enum State: Sendable {
        case waiting
        case tracking(vertical: Bool?)
        case finished
    }

    public var configuration: Configuration
    private var state = State.waiting
    private var travel = CGVector.zero
    private var velocity: CGFloat = 0
    private var lastTime: TimeInterval = 0

    public init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
    }

    public mutating func handle(_ sample: ScrollSample) -> SwipeOutput {
        guard !sample.isMomentum else { return .ignored }
        switch sample.phase {
        case .none:
            return .ignored
        case .began:
            state = .tracking(vertical: nil)
            travel = .zero
            velocity = 0
            lastTime = sample.time
            return advance(sample)
        case .changed:
            return advance(sample)
        case .cancelled:
            return finish(committing: false)
        case .ended:
            return finish(committing: true)
        }
    }

    private mutating func advance(_ sample: ScrollSample) -> SwipeOutput {
        guard case .tracking(var vertical) = state else { return .ignored }
        travel.dx += sample.dx
        travel.dy += sample.dy
        if vertical == nil, max(abs(travel.dx), abs(travel.dy)) >= configuration.axisLock {
            vertical = abs(travel.dy) >= abs(travel.dx)
            state = .tracking(vertical: vertical)
        }
        guard let vertical else { return .ignored }

        let step = vertical ? sample.dy : sample.dx
        let elapsed = sample.time - lastTime
        if elapsed > 0 { velocity = step / elapsed }
        lastTime = sample.time

        let distance = vertical ? travel.dy : travel.dx
        let direction = Self.direction(vertical: vertical, distance: distance)
        if abs(distance) >= configuration.threshold {
            state = .finished
            return .committed(direction)
        }
        return .tracking(direction, progress: abs(distance) / configuration.threshold)
    }

    private mutating func finish(committing: Bool) -> SwipeOutput {
        defer { state = .waiting }
        guard case .tracking(let vertical?) = state else { return .ignored }
        let distance = vertical ? travel.dy : travel.dx
        let isFlick = abs(distance) >= configuration.flickTravel
            && abs(velocity) >= configuration.flickVelocity
            && velocity.sign == distance.sign
        guard committing, isFlick else { return .cancelled }
        return .committed(Self.direction(vertical: vertical, distance: distance))
    }

    private static func direction(vertical: Bool, distance: CGFloat) -> SwipeDirection {
        if vertical { return distance >= 0 ? .down : .up }
        return distance >= 0 ? .right : .left
    }
}
