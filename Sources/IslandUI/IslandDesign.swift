import CoreGraphics
import IslandCore
import NotchGeometry

/// What the user can change about the island's appearance.
public struct IslandStyle: Equatable, Sendable {
    public var outline = OutlineStyle.automatic
    public var showsTwoActivities = true
    /// Hides a drawn notch or pill while nothing is happening. A real notch cannot hide.
    public var hidesWhenIdle = false
    public var hudSpeed = HUDSpeed.smooth
    public var haptics = true
    public var reducesMotion = false
    /// Keeps the sound bars still and shortens transitions.
    public var savesEnergy = false

    public init() {}
}

/// What the current content needs room for.
public struct ContentTraits: Equatable, Sendable {
    /// The line shows progress while the island is small.
    public var hasMeter: Bool
    public var showsTwo: Bool
    /// The brief event shows a name.
    public var showsTitle: Bool
    /// The clock has the name of an activity below it.
    public var hasActivity: Bool
    public var panel: ActivityPanel

    public init(hasMeter: Bool = false, showsTwo: Bool = false, showsTitle: Bool = false, hasActivity: Bool = false, panel: ActivityPanel = .overview) {
        self.hasMeter = hasMeter
        self.showsTwo = showsTwo
        self.showsTitle = showsTitle
        self.hasActivity = hasActivity
        self.panel = panel
    }

    public static let player = ContentTraits(hasMeter: true, panel: .player)
}

/// The measurements of the design. The lower contour of the island is its only meter, so
/// every state that shows a level drops far enough for that line to clear the camera.
public enum IslandDesign {
    static let calendarWing: CGFloat = 134
    /// How much white a control gains under the pointer.
    static let highlight = 0.15
    /// The space beside the camera that an open island can use. A pill has a lower top, but needs as much.
    static func band(_ housing: CGSize) -> CGFloat { max(housing.height, 32) }

    public static func extent(for presentation: Presentation, _ content: ContentTraits) -> IslandExtent {
        switch presentation {
        case .hidden, .idle: .idle
        case .compact: IslandExtent(
            wing: content.showsTwo ? 62 : content.panel == .player ? 36 : 50, drop: content.hasMeter ? 7 : 0, corner: content.hasMeter ? 15 : 12, flare: 6
        )
        case .peek: IslandExtent(wing: content.panel == .player ? 116 : 134, drop: 7, corner: 15, flare: 6)
        case .transient: IslandExtent(wing: content.showsTitle ? 134 : 54, drop: 9, corner: 16, flare: 6)
        case .expanded:
            switch content.panel {
            case .player: IslandExtent(wing: 100, drop: 112, corner: 28, flare: 10)
            case .calendar: IslandExtent(wing: calendarWing, drop: 156, corner: 28, flare: 10)
            case .overview: IslandExtent(wing: 100, drop: content.hasActivity ? 80 : 56, corner: 26, flare: 10)
            }
        }
    }

    static func meterInset(_ presentation: Presentation) -> CGFloat {
        presentation == .expanded ? 5 : 3.5
    }

    /// Where the artwork sits. It is one view that moves, so it glides between states.
    struct ArtworkPlacement {
        var size: CGFloat
        var radius: CGFloat
        var origin: CGPoint
    }

    static func artwork(for presentation: Presentation, housing: CGSize) -> ArtworkPlacement? {
        switch presentation {
        case .compact, .peek:
            let size = min(20, housing.height - 6)
            return ArtworkPlacement(size: size, radius: 5, origin: CGPoint(x: 10, y: (housing.height - size) / 2))
        case .expanded:
            return ArtworkPlacement(size: 74, radius: 12, origin: CGPoint(x: 18, y: 14))
        case .hidden, .idle, .transient:
            return nil
        }
    }
}
