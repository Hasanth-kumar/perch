import IslandCore
import NotchGeometry
import SwiftUI

/// One small fact on the Lock Screen, such as the battery level.
public struct LockPill: Equatable, Identifiable {
    public var id: String
    public var symbolName: String
    public var text: String
    /// Counts down after the text when set.
    public var countdown: Date?
    /// Shown along the lower edge, from 0 to 1.
    public var level: Double?
    public var color: Color

    public init(id: String, symbolName: String, text: String, countdown: Date? = nil, level: Double? = nil, color: Color = .white) {
        self.id = id
        self.symbolName = symbolName
        self.text = text
        self.countdown = countdown
        self.level = level
        self.color = color
    }
}

/// What the Lock Screen widgets draw. The lock screen controller is the only writer.
@Observable
public final class LockModel {
    public var pills: [LockPill] = []
    /// The opened pill from the island, reused as it is.
    public let player: IslandModel

    /// The player's size. It has no camera to avoid, so its housing is only a small margin.
    public static let playerHousing = Housing(kind: .pill, rect: CGRect(x: 0, y: 0, width: 164, height: 22))
    public static var playerSize: CGSize { playerShape.size }
    private static var playerShape: IslandShapeSpec {
        IslandLayout(housing: playerHousing).shape(for: IslandDesign.extent(for: .expanded, .player))
    }

    public init() {
        player = IslandModel(shape: Self.playerShape, housing: Self.playerHousing)
        player.presentation = .expanded
        player.style.outline = .always
    }

    public var hasPlayer: Bool { player.selectedMedia != nil }

    public func setMedia(_ media: MediaContent?) {
        let id = ActivityID("lock.media")
        guard player.media[id] != media else { return }
        player.media[id] = media
        player.selected = media.map { Activity(id: id, priority: .media, title: $0.title, symbolName: "music.note", panel: .player) }
        player.activities = player.selected.map { [$0] } ?? []
    }
}

public struct LockRowView: View {
    let model: LockModel
    public init(model: LockModel) { self.model = model }

    public var body: some View {
        HStack(spacing: 10) {
            ForEach(model.pills) { PillView(pill: $0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

private struct PillView: View {
    let pill: LockPill

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: pill.symbolName).font(.system(size: 13, weight: .semibold)).foregroundStyle(pill.color)
            Text(pill.text).font(.system(size: 13, weight: .semibold).monospacedDigit())
            if let countdown = pill.countdown {
                TimelineView(CountdownSchedule(target: countdown)) { context in
                    Text(Countdown.text(from: context.date, to: countdown))
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(.quiet)
                }
            }
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(maxWidth: 220)
        .frame(height: 34)
        .fixedSize(horizontal: true, vertical: false)
        .background {
            GeometryReader { area in
                let shape = IslandShapeSpec(size: area.size, flare: 0, topRadius: 17, bottomRadius: 17)
                ZStack {
                    IslandShape(spec: shape).fill(.black)
                    Capsule().strokeBorder(.white.opacity(0.24), lineWidth: 1)
                    if let level = pill.level {
                        let line = LowerEdge(spec: shape, inset: 3.5)
                        line.stroke(.white.opacity(0.2), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        line.trim(from: 0, to: max(level, 0.001)).stroke(pill.color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
