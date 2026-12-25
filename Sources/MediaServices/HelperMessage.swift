import Foundation
import IslandCore

/// One line from the Now Playing helper.
struct HelperMessage: Decodable {
    var error: String?
    var title: String?
    var artist: String?
    var duration: Double?
    var elapsed: Double?
    var timestamp: Double?
    var rate: Double?
    var playing: Bool?
    var live: Bool?
    var mediaType: String?
    var shuffle: Int?
    var `repeat`: Int?
    var explicit: Bool?
    var bundle: String?
    var parent: String?
    var commands: [Int]?
    var artworkKey: String?
    var artwork: Data?

    /// Numbers for true and false, as MediaRemote reports them.
    private struct Flag: Decodable {
        var value: Bool
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            value = try (try? container.decode(Bool.self)) ?? (container.decode(Double.self) != 0)
        }
    }

    private enum Key: String, CodingKey {
        case error, title, artist, duration, elapsed, timestamp, rate, playing, live, mediaType
        case shuffle, `repeat`, explicit, bundle, parent, commands, artworkKey, artwork
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        // One odd field from one player must not lose the whole update.
        func get<T: Decodable>(_ key: Key) -> T? { (try? c.decodeIfPresent(T.self, forKey: key)) ?? nil }
        func flag(_ key: Key) -> Bool? { (get(key) as Flag?)?.value }
        error = get(.error)
        title = get(.title)
        artist = get(.artist)
        duration = get(.duration)
        elapsed = get(.elapsed)
        timestamp = get(.timestamp)
        rate = get(.rate)
        playing = flag(.playing)
        live = flag(.live)
        mediaType = get(.mediaType)
        shuffle = get(.shuffle)
        `repeat` = get(.repeat)
        explicit = flag(.explicit)
        bundle = get(.bundle)
        parent = get(.parent)
        commands = get(.commands)
        artworkKey = get(.artworkKey)
        artwork = get(.artwork)
    }

    private enum Command { static let next = 4, seek = 24, shuffle = 25, repeatMode = 26 }

    /// Nil when there is nothing to show. `now` is used if the player gives no time.
    func nowPlaying(artworks: ArtworkMemory, now: Date) -> NowPlaying? {
        guard let bundle, let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        let isPlaying = playing ?? ((rate ?? 0) > 0)
        let length = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let isLive = live ?? false
        let isPodcast = mediaType?.localizedCaseInsensitiveContains("podcast") ?? false || bundle == "com.apple.podcasts"
        // Players that report no commands at all are assumed to support the usual ones.
        func supports(_ command: Int) -> Bool { commands.map { $0.isEmpty || $0.contains(command) } ?? true }
        // MediaRemote counts from 1, where 1 means off.
        let isShuffled = commands?.contains(Command.shuffle) == true ? (shuffle ?? 1) > 1 : nil
        let repeatMode = commands?.contains(Command.repeatMode) == true ? RepeatMode(rawValue: self.repeat ?? 1) ?? .off : nil

        return NowPlaying(
            app: parent.flatMap { $0.isEmpty ? nil : $0 } ?? bundle,
            title: title,
            artist: artist?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            duration: isLive ? nil : length,
            position: PlaybackPosition(
                elapsed: elapsed ?? 0,
                date: timestamp.map(Date.init(timeIntervalSince1970:)) ?? now,
                // Some players leave the rate at 1 while paused, and some never set it.
                rate: isPlaying ? (rate.flatMap { $0 > 0 ? $0 : nil } ?? 1) : 0
            ),
            isPlaying: isPlaying,
            kind: isLive ? .live : isPodcast ? .podcast : .track,
            artwork: artworks.resolve(key: artworkKey, data: artwork),
            isShuffled: isShuffled,
            repeatMode: repeatMode,
            isExplicit: explicit ?? false,
            canSkipTracks: supports(Command.next),
            canSeek: !isLive && length != nil && supports(Command.seek)
        )
    }
}

/// The helper sends each picture once, so keep the last few for when their track returns.
final class ArtworkMemory {
    private var stored: [ArtworkData] = []
    private let limit = 2

    func resolve(key: String?, data: Data?) -> ArtworkData? {
        guard let key, !key.isEmpty else { return nil }
        if let data {
            stored.removeAll { $0.key == key }
            stored.append(ArtworkData(key: key, data: data))
            if stored.count > limit { stored.removeFirst() }
        }
        return stored.first { $0.key == key }
    }
}

/// Splits a stream of bytes into lines.
struct LineBuffer {
    private var pending = Data()
    /// A line this long is damage, not data.
    private let limit = 4_000_000

    mutating func append(_ data: Data) -> [Data] {
        pending.append(data)
        var lines: [Data] = []
        while let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
            lines.append(Data(pending[pending.startIndex..<end]))
            pending = Data(pending[pending.index(after: end)...])
        }
        if pending.count > limit { pending = Data() }
        return lines.filter { !$0.isEmpty }
    }
}
