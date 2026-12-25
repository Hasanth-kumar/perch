import AppKit
import Preferences

/// Plays the sounds that come with macOS.
public enum Sounds {
    public static let names: [String] = {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return files.map { URL(filePath: $0).deletingPathExtension().lastPathComponent }.sorted()
    }()

    public static func play(_ name: String) {
        // An unknown name, for example from another Mac's settings file, is silent.
        guard names.contains(name), let sound = NSSound(named: name) else { return }
        sound.stop()
        sound.play()
    }

    static func play(_ moment: SoundMoment, _ preferences: Preferences) {
        if let name = preferences.sounds[moment], isDue(moment) { play(name) }
    }

    private static var lastTimes: [SoundMoment: ContinuousClock.Instant] = [:]

    /// Headphones arrive twice, as a sound output and as a Bluetooth device, but should be heard once.
    static func isDue(_ moment: SoundMoment, at now: ContinuousClock.Instant = .now) -> Bool {
        if let last = lastTimes[moment], now - last < .seconds(5) { return false }
        lastTimes[moment] = now
        return true
    }
}
