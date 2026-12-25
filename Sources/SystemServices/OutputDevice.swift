import CoreAudio
import Foundation

public struct OutputDevice: Equatable, Sendable {
    public enum Connection: Equatable, Sendable { case builtIn, headphoneJack, bluetooth, airPlay, usb, display, other }

    public var id: AudioDeviceID
    public var name: String
    public var connection: Connection
    /// Bluetooth and AirPlay devices come and go, so they are worth announcing.
    public var isPortable: Bool { connection == .bluetooth || connection == .airPlay || connection == .headphoneJack }

    /// SF Symbols to try in order. Newer ones may be missing on older systems.
    public var symbols: [String] { Self.symbols(name: name, connection: connection) }

    static func connection(transport: UInt32, dataSource: UInt32?) -> Connection {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: dataSource == 0x6864_706E /* 'hdpn' */ ? .headphoneJack : .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeAirPlay: .airPlay
        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt: .usb
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: .display
        default: .other
        }
    }

    static func symbols(name: String, connection: Connection) -> [String] {
        let name = name.lowercased()
        func has(_ word: String) -> Bool { name.contains(word) }
        if has("airpods max") { return ["airpods.max", "headphones"] }
        if has("airpods pro") { return ["airpods.pro", "airpods", "headphones"] }
        if has("airpods") { return ["airpods.gen4", "airpods.gen3", "airpods", "headphones"] }
        if has("homepod") { return ["homepod.fill", "hifispeaker.fill"] }
        if has("beats") { return ["beats.headphones", "headphones"] }
        if has("apple tv") { return ["appletv.fill", "tv"] }
        switch connection {
        case .builtIn: return ["laptopcomputer"]
        case .headphoneJack: return ["headphones"]
        case .bluetooth: return has("speaker") || has("soundbar") || has("boom") ? ["hifispeaker.fill"] : ["headphones"]
        case .airPlay: return ["airplay.audio", "hifispeaker.fill"]
        case .usb: return ["hifispeaker.fill"]
        case .display: return ["display"]
        case .other: return ["speaker.wave.2.fill"]
        }
    }
}

public struct VolumeState: Equatable, Sendable {
    /// From 0 to 1, as set by the user, even while muted.
    public var level: Double
    public var isMuted: Bool

    public init(level: Double, isMuted: Bool) {
        self.level = min(max(level, 0), 1)
        self.isMuted = isMuted
    }

    /// What can be heard.
    public var audible: Double { isMuted ? 0 : level }

    public var symbol: String {
        switch audible {
        case ...0.0001: "speaker.slash.fill"
        case ..<0.34: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }
}
