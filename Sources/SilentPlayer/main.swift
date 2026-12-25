import AppKit
import AVFoundation
import MediaPlayer

// A player that makes no sound, for testing media features. Developer tool, not shipped.
// It behaves like a real one: macOS shows it as Now Playing and it obeys commands.
// It prints each command it receives, and reads "track 2", "live", "podcast", "pause",
// "play" or "quit" from stdin.

final class SilentPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let center = MPNowPlayingInfoCenter.default()
    private var info: [String: Any] = [:]

    init() throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
        silence.frameLength = 44_100 // A new buffer is all zeros.
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        node.scheduleBuffer(silence, at: nil, options: .loops)
        node.play()

        let commands = MPRemoteCommandCenter.shared()
        on(commands.playCommand, "play") { $0.setPlaying(true) }
        on(commands.pauseCommand, "pause") { $0.setPlaying(false) }
        on(commands.togglePlayPauseCommand, "toggle") { $0.setPlaying($0.center.playbackState != .playing) }
        on(commands.nextTrackCommand, "next") { $0.track(2) }
        on(commands.previousTrackCommand, "previous") { $0.track(1) }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime ?? 0
            print("command seek \(Int(position.rounded()))")
            self?.info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = position
            self?.publish()
            return .success
        }
        commands.changeShuffleModeCommand.addTarget { event in
            print("command shuffle \((event as? MPChangeShuffleModeCommandEvent)?.shuffleType.rawValue ?? -1)")
            return .success
        }
        commands.changeRepeatModeCommand.addTarget { event in
            print("command repeat \((event as? MPChangeRepeatModeCommandEvent)?.repeatType.rawValue ?? -1)")
            return .success
        }
    }

    private func on(_ command: MPRemoteCommand, _ name: String, _ action: @escaping (SilentPlayer) -> Void) {
        command.addTarget { [weak self] _ in
            print("command", name)
            if let self { action(self) }
            return .success
        }
    }

    func track(_ number: Int) {
        info = [
            MPMediaItemPropertyTitle: "Silent Track \(number)",
            MPMediaItemPropertyArtist: "Perch Test",
            MPMediaItemPropertyPlaybackDuration: 200.0 + Double(number),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: 30.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPMediaItemPropertyArtwork: Self.artwork(number == 1 ? .systemRed : .systemBlue),
        ]
        setPlaying(true)
    }

    func live() {
        info = [MPMediaItemPropertyTitle: "Silent Radio", MPNowPlayingInfoPropertyIsLiveStream: true]
        setPlaying(true)
    }

    func setPlaying(_ playing: Bool) {
        info[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
        center.playbackState = playing ? .playing : .paused
        publish()
    }

    private func publish() { center.nowPlayingInfo = info }

    // macOS asks for the picture on a background thread.
    nonisolated private static func artwork(_ color: NSColor) -> MPMediaItemArtwork {
        let size = CGSize(width: 1200, height: 1200)
        return MPMediaItemArtwork(boundsSize: size) { _ in
            NSImage(size: size, flipped: false) { color.setFill(); $0.fill(); return true }
        }
    }

    func handle(_ line: String) {
        switch line {
        case "track 1": track(1)
        case "track 2": track(2)
        case "live": live()
        case "pause": setPlaying(false)
        case "play": setPlaying(true)
        case "quit": exit(0)
        default: break
        }
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let player = try SilentPlayer()
player.track(1)
FileHandle.standardInput.readabilityHandler = { handle in
    let data = handle.availableData
    if data.isEmpty { exit(0) }
    let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    DispatchQueue.main.async { MainActor.assumeIsolated { lines.forEach(player.handle) } }
}
app.run()
