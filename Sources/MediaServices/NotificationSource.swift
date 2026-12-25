import AppKit
import IslandCore

/// The fallback, used only if the helper stops working. Apple Music and Spotify announce
/// track changes to everyone, so listening needs no permission. Controlling them uses
/// AppleScript, and macOS asks the user the first time.
///
/// There is no artwork, and the position is estimated for Apple Music, which does not send it.
public final class NotificationSource: NSObject, NowPlayingSource, @unchecked Sendable {
    public let updates: AsyncStream<NowPlaying?>
    private let output: AsyncStream<NowPlaying?>.Continuation
    private let lock = NSLock()
    private var last: NowPlaying?

    static let music = "com.apple.Music", spotify = "com.spotify.client"

    public override init() {
        (updates, output) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    }

    public func start() async {
        let center = DistributedNotificationCenter.default()
        center.addObserver(self, selector: #selector(musicChanged(_:)), name: Notification.Name("com.apple.Music.playerInfo"), object: nil)
        center.addObserver(self, selector: #selector(spotifyChanged(_:)), name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
    }

    public func stop() async {
        DistributedNotificationCenter.default().removeObserver(self)
        output.yield(nil)
    }

    @objc private func musicChanged(_ note: Notification) { receive(note.userInfo, app: Self.music) }
    @objc private func spotifyChanged(_ note: Notification) { receive(note.userInfo, app: Self.spotify) }

    private func receive(_ info: [AnyHashable: Any]?, app: String) {
        let update = lock.withLock {
            last = Self.parse(info ?? [:], app: app, previous: last, now: .now)
            return last
        }
        output.yield(update)
    }

    static func parse(_ info: [AnyHashable: Any], app: String, previous: NowPlaying?, now: Date) -> NowPlaying? {
        guard let state = info["Player State"] as? String, state != "Stopped", let title = info["Name"] as? String else { return nil }
        let isPlaying = state == "Playing"
        let milliseconds = (info["Total Time"] ?? info["Duration"]) as? NSNumber
        let duration = milliseconds.map { $0.doubleValue / 1000 }.flatMap { $0 > 0 ? $0 : nil }
        var media = NowPlaying(
            app: app, title: title, artist: info["Artist"] as? String ?? "", duration: duration,
            position: PlaybackPosition(elapsed: 0, date: now, rate: isPlaying ? 1 : 0), isPlaying: isPlaying
        )
        if let position = info["Playback Position"] as? NSNumber {
            media.position.elapsed = position.doubleValue
        } else if let previous, previous.identity == media.identity {
            // Carry on from where it was when it was paused or resumed.
            media.position.elapsed = previous.position.elapsed(at: now, duration: duration)
        }
        return media
    }

    public func send(_ command: SourceCommand) async {
        guard let app = lock.withLock({ last?.app }), let script = Self.script(for: command, app: app) else { return }
        // Addressing a player that has quit would open it again.
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: app).isEmpty else { return }
        Self.run(script)
    }

    /// In a process of its own, because `NSAppleScript` needs the main thread and would freeze the
    /// island while macOS asks for permission or the player does not answer.
    @discardableResult
    static func run(_ script: String) -> Process? {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        return process
    }

    static func script(for command: SourceCommand, app: String) -> String? {
        let action: String? = switch command {
        case .togglePlayPause: "playpause"
        case .next: "next track"
        case .previous: "previous track"
        case .seek(let time): "set player position to \(Int(time))"
        case .shuffle(let on): app == music ? "set shuffle enabled to \(on)" : "set shuffling to \(on)"
        case .repeatMode(let mode):
            app == music
                ? "set song repeat to \(mode == .off ? "off" : mode == .one ? "one" : "all")"
                : "set repeating to \(mode != .off)"
        }
        return action.map { "tell application id \"\(app)\" to \($0)" }
    }
}
