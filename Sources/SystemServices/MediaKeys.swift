import AppKit
import CoreGraphics

public enum MediaKey: Equatable, Sendable {
    case volumeUp, volumeDown, mute, brightnessUp, brightnessDown
}

public struct MediaKeyPress: Equatable, Sendable {
    public var key: MediaKey
    /// Option and Shift together move in quarter steps, as macOS does.
    public var isFine: Bool
    public var isRepeat: Bool
    public var isDown: Bool

    public init(key: MediaKey, isFine: Bool, isRepeat: Bool, isDown: Bool) {
        self.key = key
        self.isFine = isFine
        self.isRepeat = isRepeat
        self.isDown = isDown
    }

    /// Decodes the event macOS sends for the keys above the number row.
    static func decode(subtype: Int16, data1: Int, flags: NSEvent.ModifierFlags) -> MediaKeyPress? {
        guard subtype == 8 else { return nil }
        let key: MediaKey
        switch (data1 & 0xFFFF_0000) >> 16 {
        case 0: key = .volumeUp
        case 1: key = .volumeDown
        case 7: key = .mute
        case 2: key = .brightnessUp
        case 3: key = .brightnessDown
        default: return nil
        }
        let state = data1 & 0xFFFF
        return make(key, flags, isDown: (state & 0xFF00) >> 8 == 0x0A, isRepeat: state & 1 == 1)
    }

    /// Some keyboards send brightness as ordinary keys.
    static func decode(keyCode: Int64, flags: NSEvent.ModifierFlags, isDown: Bool, isRepeat: Bool) -> MediaKeyPress? {
        switch keyCode {
        case 144: make(.brightnessUp, flags, isDown: isDown, isRepeat: isRepeat)
        case 145: make(.brightnessDown, flags, isDown: isDown, isRepeat: isRepeat)
        default: nil
        }
    }

    private static func make(_ key: MediaKey, _ flags: NSEvent.ModifierFlags, isDown: Bool, isRepeat: Bool) -> MediaKeyPress? {
        let used = flags.intersection([.option, .shift, .control, .command])
        // Option alone opens System Settings, and Control or Command have other uses. Leave those to macOS.
        guard used.isEmpty || used == .shift || used == [.option, .shift] else { return nil }
        return MediaKeyPress(key: key, isFine: used == [.option, .shift], isRepeat: isRepeat, isDown: isDown)
    }
}

/// The steps the keys move in: sixteenths, or quarters of those.
public enum KeyStep {
    public struct Result: Equatable, Sendable {
        public var level: Double
        /// The key was pressed with the level already at its limit.
        public var isAtLimit: Bool
    }

    public static func apply(up: Bool, fine: Bool, to level: Double) -> Result {
        let steps = fine ? 64.0 : 16.0
        let position = level * steps
        // The small margin keeps rounding from turning a full step into a tiny one.
        let target = up ? floor(position + 0.02) + 1 : ceil(position - 0.02) - 1
        let new = min(max(target / steps, 0), 1)
        return Result(level: new, isAtLimit: abs(new - level) < 0.0005)
    }
}

/// Takes the volume and brightness keys before macOS does, so its own display never appears.
/// It never touches Control Center. macOS asks the user to allow this.
@MainActor
public final class MediaKeyTap {
    /// Return true if the key was handled. Otherwise macOS receives it as usual.
    public var onPress: ((MediaKeyPress) -> Bool)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// Keys whose press was handled, so their release is not sent on alone.
    private var held: Set<MediaKeyRaw> = []

    private struct MediaKeyRaw: Hashable { var key: String }

    public init() {}

    public static var isAllowed: Bool { CGPreflightPostEventAccess() }

    /// Shows the system's own request, or does nothing if the user already answered.
    public static func requestAccess() { _ = CGRequestPostEventAccess() }

    public var isRunning: Bool { tap != nil }

    /// Returns false if macOS does not allow it.
    @discardableResult
    public func start() -> Bool {
        guard tap == nil else { return true }
        let systemDefined = CGEventMask(1) << 14
        let keys = CGEventMask(1) << CGEventType.keyDown.rawValue | CGEventMask(1) << CGEventType.keyUp.rawValue
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard Self.isAllowed, let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: systemDefined | keys,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let keyTap = Unmanaged<MediaKeyTap>.fromOpaque(context).takeUnretainedValue()
                let consumed = MainActor.assumeIsolated { keyTap.handle(type, event) }
                return consumed ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: context
        ) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    public func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        held = []
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        let press: MediaKeyPress?
        if type == .keyDown || type == .keyUp {
            // Every other key passes through here untouched and unread.
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            guard code == 144 || code == 145 else { return false }
            press = MediaKeyPress.decode(
                keyCode: code, flags: NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue)),
                isDown: type == .keyDown, isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            )
        } else {
            guard let converted = NSEvent(cgEvent: event), converted.type == .systemDefined else { return false }
            press = MediaKeyPress.decode(subtype: converted.subtype.rawValue, data1: converted.data1, flags: converted.modifierFlags)
        }
        guard let press else { return false }
        let raw = MediaKeyRaw(key: "\(press.key)")
        guard press.isDown else { return held.remove(raw) != nil }
        guard onPress?(press) == true else { return false }
        held.insert(raw)
        return true
    }
}
