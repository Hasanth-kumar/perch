import CoreGraphics
import Darwin
import Foundation

/// Reads, sets and watches the brightness of built-in and Apple displays.
public final class DisplayBrightness: Sendable {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias Register = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, CGDirectDisplayID) -> Int32

    private let get: Get
    private let set: Set
    private let canChange: CanChange
    private let register: Register
    private let unregister: Unregister

    /// Called on any thread. The C callback cannot carry a context, so there is one for the app.
    private static let handler = Handler()
    private nonisolated(unsafe) static let valueKey: CFString = "value" as CFString

    private final class Handler: @unchecked Sendable {
        private let lock = NSLock()
        private var action: (@Sendable (CGDirectDisplayID, Double) -> Void)?
        func set(_ new: (@Sendable (CGDirectDisplayID, Double) -> Void)?) { lock.withLock { action = new } }
        func call(_ display: CGDirectDisplayID, _ value: Double) { lock.withLock { action }?(display, value) }
    }

    /// Nil if macOS no longer has these functions. Brightness features are then off.
    public init?() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_LAZY),
              let get = dlsym(library, "DisplayServicesGetBrightness"),
              let set = dlsym(library, "DisplayServicesSetBrightness"),
              let canChange = dlsym(library, "DisplayServicesCanChangeBrightness"),
              let register = dlsym(library, "DisplayServicesRegisterForBrightnessChangeNotifications"),
              let unregister = dlsym(library, "DisplayServicesUnregisterForBrightnessChangeNotifications") else { return nil }
        self.get = unsafeBitCast(get, to: Get.self)
        self.set = unsafeBitCast(set, to: Set.self)
        self.canChange = unsafeBitCast(canChange, to: CanChange.self)
        self.register = unsafeBitCast(register, to: Register.self)
        self.unregister = unsafeBitCast(unregister, to: Unregister.self)
    }

    public func brightness(of display: CGDirectDisplayID) -> Double? {
        var value: Float = -1
        guard canChange(display), get(display, &value) == 0, value >= 0 else { return nil }
        return Double(value)
    }

    public func setBrightness(_ value: Double, of display: CGDirectDisplayID) {
        _ = set(display, Float(min(max(value, 0), 1)))
    }

    /// `action` runs on a background thread.
    public func watch(_ displays: [CGDirectDisplayID], _ action: @escaping @Sendable (CGDirectDisplayID, Double) -> Void) {
        Self.handler.set(action)
        for display in displays {
            _ = register(display, display) { _, observer, _, _, info in
                // This can run many times a second, so read the one value without converting the dictionary.
                guard let info, let raw = CFDictionaryGetValue(info, Unmanaged.passUnretained(DisplayBrightness.valueKey).toOpaque()) else { return }
                let number = Unmanaged<CFTypeRef>.fromOpaque(raw).takeUnretainedValue()
                var value = 0.0
                guard CFGetTypeID(number) == CFNumberGetTypeID(), CFNumberGetValue((number as! CFNumber), .doubleType, &value) else { return }
                let display = CGDirectDisplayID(truncatingIfNeeded: Int(bitPattern: observer))
                DisplayBrightness.handler.call(display, value)
            }
        }
    }

    public func unwatch(_ displays: [CGDirectDisplayID]) {
        for display in displays { _ = unregister(display, display) }
        Self.handler.set(nil)
    }
}
