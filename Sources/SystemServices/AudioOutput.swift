import AudioToolbox
import CoreAudio
import Foundation

/// The current output device and its volume. Event driven, and needs no permission.
///
/// This is the only place in Perch that writes the volume. It never writes in response to a
/// volume change, so it cannot take part in a loop with macOS.
@MainActor
public final class AudioOutput {
    public private(set) var device: OutputDevice?
    /// Nil when the device has no volume of its own, such as many HDMI displays.
    public private(set) var volume: VolumeState?
    public private(set) var canSetVolume = false

    /// `isOwn` is true when the change is the one Perch just made.
    public var onVolumeChange: ((VolumeState, _ isOwn: Bool) -> Void)?
    /// The previous device is nil at the start.
    public var onDeviceChange: ((OutputDevice?, OutputDevice?) -> Void)?

    private typealias Listener = (object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)
    private var systemListeners: [Listener] = []
    private var deviceListeners: [Listener] = []
    private var lastWrite: (level: Double?, isMuted: Bool?, date: ContinuousClock.Instant)?

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let defaultDevice = address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let level = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
    private static let mute = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
    private static let source = address(kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput)

    public init() {}

    public func start() {
        guard systemListeners.isEmpty else { return }
        listen(to: Self.system, Self.defaultDevice, into: \.systemListeners) { $0.readDevice() }
        readDevice()
    }

    public func stop() {
        remove(\.systemListeners)
        remove(\.deviceListeners)
        device = nil
        volume = nil
        canSetVolume = false
    }

    // MARK: - Writing

    /// Sets the volume because the user asked for it. Unmutes if the level is above zero.
    public func setVolume(_ level: Double) {
        guard let device, canSetVolume else { return }
        let level = min(max(level, 0), 1)
        lastWrite = (level, nil, .now)
        var address = Self.level, value = Float32(level)
        AudioObjectSetPropertyData(device.id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        if level > 0, volume?.isMuted == true { setMuted(false) }
    }

    public func setMuted(_ muted: Bool) {
        guard let device else { return }
        lastWrite = (nil, muted, .now)
        var address = Self.mute, value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(device.id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    // MARK: - Reading

    private func readDevice() {
        let previous = device
        var current: OutputDevice?
        if let id: AudioDeviceID = Self.get(Self.system, Self.defaultDevice, 0), id != kAudioObjectUnknown {
            let transport: UInt32 = Self.get(id, Self.address(kAudioDevicePropertyTransportType), 0) ?? 0
            current = OutputDevice(
                id: id, name: Self.name(of: id),
                connection: OutputDevice.connection(transport: transport, dataSource: Self.get(id, Self.source, 0))
            )
        }
        guard current != previous else { return }
        remove(\.deviceListeners)
        device = current
        volume = nil
        canSetVolume = false
        if let id = current?.id {
            var address = Self.level, settable: DarwinBoolean = false
            canSetVolume = AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
            volume = readVolume(id)
            listen(to: id, Self.level, into: \.deviceListeners) { $0.volumeChanged() }
            listen(to: id, Self.mute, into: \.deviceListeners) { $0.volumeChanged() }
            // Plugging headphones into the jack changes the source, not the device.
            listen(to: id, Self.source, into: \.deviceListeners) { $0.readDevice() }
        }
        onDeviceChange?(previous, current)
    }

    private func readVolume(_ id: AudioDeviceID) -> VolumeState? {
        guard let level: Float32 = Self.get(id, Self.level, 0) else { return nil }
        let muted: UInt32 = Self.get(id, Self.mute, 0) ?? 0
        return VolumeState(level: Double(level), isMuted: muted != 0)
    }

    private func volumeChanged() {
        // Core Audio reports each change twice.
        guard let id = device?.id, let latest = readVolume(id), latest != volume else { return }
        let previous = volume
        volume = latest
        var isOwn = false
        if let lastWrite, ContinuousClock.now - lastWrite.date < .milliseconds(400) {
            // Devices round to their own steps, so compare loosely.
            if let level = lastWrite.level, latest.level != previous?.level { isOwn = abs(level - latest.level) < 0.04 }
            if let muted = lastWrite.isMuted, latest.isMuted != previous?.isMuted { isOwn = muted == latest.isMuted }
        }
        onVolumeChange?(latest, isOwn)
    }

    // MARK: - Core Audio

    private static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var address = address, value = initial, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func name(of id: AudioDeviceID) -> String {
        var address = address(kAudioObjectPropertyName), size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var name: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let name else { return "Speakers" }
        return name.takeRetainedValue() as String
    }

    private func listen(
        to object: AudioObjectID, _ address: AudioObjectPropertyAddress,
        into list: ReferenceWritableKeyPath<AudioOutput, [Listener]>, _ action: @escaping @MainActor (AudioOutput) -> Void
    ) {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        var address = address
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return }
        self[keyPath: list].append((object, address, block))
    }

    private func remove(_ list: ReferenceWritableKeyPath<AudioOutput, [Listener]>) {
        for var listener in self[keyPath: list] {
            AudioObjectRemovePropertyListenerBlock(listener.object, &listener.address, .main, listener.block)
        }
        self[keyPath: list] = []
    }
}
