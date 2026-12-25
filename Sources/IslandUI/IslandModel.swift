import CoreGraphics
import IslandCore
import NotchGeometry
import Observation

/// The current sound output.
public struct OutputContent: Equatable {
    public var name: String
    public var symbolName: String
    public var level: Double
    public var canSetLevel: Bool

    public init(name: String, symbolName: String, level: Double, canSetLevel: Bool) {
        self.name = name
        self.symbolName = symbolName
        self.level = level
        self.canSetLevel = canSetLevel
    }
}

/// What the view draws. The window controller is the only writer.
@Observable
public final class IslandModel {
    public var shape: IslandShapeSpec
    /// The camera housing. Nothing may be drawn over a real one.
    public var housing: CGSize
    public var hasCamera: Bool
    public var style = IslandStyle()
    public var presentation = Presentation.idle
    public var activities: [Activity] = []
    public var selected: Activity?
    /// The second activity, when two are shown side by side.
    public var companion: Activity?
    public var transient: TransientEvent?
    public var media: [ActivityID: MediaContent] = [:]
    public var calendar: CalendarModel?
    /// Shown in place of the sound bars when set.
    public var focusSymbol: String?
    /// Where sound goes, for the player.
    public var output: OutputContent?
    /// How far the content leans sideways during a swipe.
    public var nudge: CGFloat = 0
    @ObservationIgnored public var onCommand: ((MediaCommand) -> Void)?
    @ObservationIgnored public var onSetVolume: ((Double) -> Void)?

    public init(shape: IslandShapeSpec, housing: Housing) {
        self.shape = shape
        self.housing = housing.rect.size
        hasCamera = housing.kind == .physicalNotch
    }

    public var selectedMedia: MediaContent? {
        selected.flatMap { media[$0.id] }
    }
}
