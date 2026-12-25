import Foundation
import IslandCore

public struct ArtworkData: Equatable, Sendable {
    public var key: String
    public var data: Data

    public init(key: String, data: Data) {
        self.key = key
        self.data = data
    }

    public static func == (a: Self, b: Self) -> Bool { a.key == b.key }
}

/// What a player reports, whichever way it was read.
public struct NowPlaying: Equatable, Sendable {
    public enum Kind: Sendable { case track, podcast, live }

    /// The app the user knows. For a browser this is the browser, not its helper process.
    public var app: String
    public var title: String
    public var artist: String
    public var duration: TimeInterval?
    public var position: PlaybackPosition
    public var isPlaying: Bool
    public var kind: Kind
    public var artwork: ArtworkData?
    public var isShuffled: Bool?
    public var repeatMode: RepeatMode?
    public var isExplicit: Bool
    public var canSkipTracks: Bool
    public var canSeek: Bool

    public init(
        app: String, title: String, artist: String, duration: TimeInterval?, position: PlaybackPosition,
        isPlaying: Bool, kind: Kind = .track, artwork: ArtworkData? = nil, isShuffled: Bool? = nil,
        repeatMode: RepeatMode? = nil, isExplicit: Bool = false, canSkipTracks: Bool = true, canSeek: Bool = true
    ) {
        self.app = app
        self.title = title
        self.artist = artist
        self.duration = duration
        self.position = position
        self.isPlaying = isPlaying
        self.kind = kind
        self.artwork = artwork
        self.isShuffled = isShuffled
        self.repeatMode = repeatMode
        self.isExplicit = isExplicit
        self.canSkipTracks = canSkipTracks
        self.canSeek = canSeek
    }

    /// Starts or stops the clock where it is now.
    public mutating func setPlaying(_ playing: Bool, at date: Date) {
        guard playing != isPlaying else { return }
        position = PlaybackPosition(elapsed: position.elapsed(at: date, duration: duration), date: date, rate: playing ? 1 : 0)
        isPlaying = playing
    }

    /// The same for every update of one track. Players change their own identifiers mid-track.
    var identity: String { "\(app)\n\(title)\n\(artist)" }
}

/// A way of reading and controlling players.
public protocol NowPlayingSource: Sendable {
    /// Nil when nothing is playing. Ends if the source stops working.
    var updates: AsyncStream<NowPlaying?> { get }
    func start() async
    func stop() async
    func send(_ command: SourceCommand) async
}

public enum SourceCommand: Equatable, Sendable {
    case togglePlayPause, next, previous
    case seek(TimeInterval)
    case shuffle(Bool)
    case repeatMode(RepeatMode)
}
