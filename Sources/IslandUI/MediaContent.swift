import ArtworkColor
import IslandCore
import SwiftUI

extension Color {
    public init(_ rgb: ArtworkTint.RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// What the player shows.
public struct MediaContent: Equatable {
    public var title: String
    public var artist: String
    public var artwork: Image?
    /// Changes when the picture does, so one can fade into the next.
    public var artworkKey: String?
    /// A colour taken from the artwork, bright enough to read on black.
    public var tint: Color
    public var position: PlaybackPosition
    /// Nil for live streams and players that do not say.
    public var duration: TimeInterval?
    public var isPlaying: Bool
    public var isLive = false
    public var isExplicit = false
    /// Podcasts jump by seconds instead of tracks.
    public var skipsByInterval = false
    public var canSkipTracks = true
    public var canSeek = true
    /// Nil when the player has no such mode.
    public var isShuffled: Bool?
    public var repeatMode: RepeatMode?

    public init(
        title: String, artist: String, artwork: Image?, artworkKey: String? = nil, tint: Color,
        position: PlaybackPosition, duration: TimeInterval?, isPlaying: Bool
    ) {
        self.title = title
        self.artist = artist
        self.artwork = artwork
        self.artworkKey = artworkKey
        self.tint = tint
        self.position = position
        self.duration = duration
        self.isPlaying = isPlaying
    }

    func elapsed(at date: Date) -> TimeInterval {
        position.elapsed(at: date, duration: duration)
    }

    /// Nil when there is no length to compare with.
    public func progress(at date: Date) -> Double? {
        duration.map { min(max(elapsed(at: date) / $0, 0), 1) }
    }

    var spokenName: String { artist.isEmpty ? title : "\(title), \(artist)" }

    static func clock(_ time: TimeInterval) -> String {
        let seconds = time.isFinite ? Int(max(time, 0)) : 0
        let minutes = seconds / 60 % 60, hours = seconds / 3600
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds % 60)
            : String(format: "%d:%02d", minutes, seconds % 60)
    }
}

/// Redraws only when the position has moved far enough to see, and never while paused.
nonisolated struct PlaybackSchedule: TimelineSchedule {
    var position: PlaybackPosition
    /// Seconds of the track between two redraws.
    var step: TimeInterval

    func entries(from start: Date, mode: Mode) -> Entries {
        // Never more often than a screen shows it.
        Entries(upcoming: start, position: position, step: max(step, 1.0 / 30))
    }

    struct Entries: Sequence, IteratorProtocol {
        var upcoming: Date?
        let position: PlaybackPosition
        let step: TimeInterval

        mutating func next() -> Date? {
            defer { upcoming = following(upcoming) }
            return upcoming
        }

        /// The next moment the elapsed time reaches a multiple of `step`, so the clock ticks on the second.
        private func following(_ date: Date?) -> Date? {
            guard let date, position.rate > 0 else { return nil }
            let elapsed = position.elapsed + date.timeIntervalSince(position.date) * position.rate
            // The small addition keeps rounding from returning the same moment again.
            let target = (floor(elapsed / step + 0.001) + 1) * step
            return date.addingTimeInterval((target - elapsed) / position.rate)
        }
    }
}
