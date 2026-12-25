import CoreGraphics

/// What a screen reports about itself, in AppKit's global coordinates (origin bottom left).
public struct ScreenMetrics: Equatable, Sendable {
    public var frame: CGRect
    public var safeAreaTop: CGFloat
    /// Usable menu bar areas either side of the camera housing. Nil on screens without one.
    public var leftArea: CGRect?
    public var rightArea: CGRect?
    public var menuBarHeight: CGFloat

    public init(frame: CGRect, safeAreaTop: CGFloat, leftArea: CGRect?, rightArea: CGRect?, menuBarHeight: CGFloat) {
        self.frame = frame
        self.safeAreaTop = safeAreaTop
        self.leftArea = leftArea
        self.rightArea = rightArea
        self.menuBarHeight = menuBarHeight
    }
}

public enum HousingKind: String, Sendable {
    case physicalNotch, simulatedNotch, pill
}

/// The shape to draw on screens that have no notch.
public enum NotchlessStyle: String, Sendable, CaseIterable {
    case notch, pill
}

/// When to draw a thin line around the island, so black stays visible on dark backgrounds.
public enum OutlineStyle: String, Sendable, CaseIterable {
    /// In dark mode, or when Increase Contrast is on.
    case automatic
    case always
    /// Always, in the colour of the current activity.
    case tinted
    case never
}

/// The user's correction to the reported notch size.
public struct NotchAdjustment: Equatable, Sendable {
    public static let range: ClosedRange<CGFloat> = -20...20
    public static let none = NotchAdjustment(width: 0, height: 0)

    public let width: CGFloat
    public let height: CGFloat

    public init(width: CGFloat, height: CGFloat) {
        self.width = width.clamped(to: Self.range)
        self.height = height.clamped(to: Self.range)
    }
}

/// The resting shape of the island on one screen.
public struct Housing: Equatable, Sendable {
    public let kind: HousingKind
    public let rect: CGRect

    public init(kind: HousingKind, rect: CGRect) {
        self.kind = kind
        self.rect = rect
    }

    public static func resolve(
        _ screen: ScreenMetrics,
        notchlessStyle: NotchlessStyle = .notch,
        adjustment: NotchAdjustment = .none
    ) -> Housing {
        if let left = screen.leftArea, let right = screen.rightArea,
           screen.safeAreaTop > 0, right.minX > left.maxX {
            return Housing(kind: .physicalNotch, rect: hanging(
                midX: (left.maxX + right.minX) / 2,
                top: screen.frame.maxY,
                width: right.minX - left.maxX + adjustment.width,
                height: screen.safeAreaTop + adjustment.height
            ))
        }

        // The menu bar height is 0 when it hides automatically.
        let bar = screen.menuBarHeight > 0 ? screen.menuBarHeight : 24
        switch notchlessStyle {
        case .notch:
            return Housing(kind: .simulatedNotch, rect: hanging(
                midX: screen.frame.midX,
                top: screen.frame.maxY,
                width: 180 + adjustment.width,
                height: bar.clamped(to: 24...40) + adjustment.height
            ))
        case .pill:
            let height = (bar - 4).clamped(to: 20...30) + adjustment.height
            return Housing(kind: .pill, rect: hanging(
                midX: screen.frame.midX,
                top: screen.frame.maxY - max(2, (bar - height) / 2),
                width: 120 + adjustment.width,
                height: height
            ))
        }
    }

    private static func hanging(midX: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
        let height = max(height, 12)
        return CGRect(x: midX - width / 2, y: top - height, width: width, height: height)
    }
}

extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
