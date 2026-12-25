import CoreFoundation
import Darwin

/// A layer that macOS draws above the Lock Screen, made with SkyLight.
///
/// The approach is public knowledge, documented by github.com/Lakr233/SkyLightWindow (MIT).
/// This implementation is original.
public final class LockScreenSpace {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    // These return a number on macOS 27.2.1, but always the same one, even after hiding.
    // It means nothing, so they are treated as returning nothing.
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Void
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Void
    private typealias Destroy = @convention(c) (Int32, Int32) -> Int32

    /// The level macOS gives notifications on the Lock Screen. The Lock Screen itself is at 300.
    private static let level: Int32 = 400

    private let connection: Int32
    private let space: Int32
    private let addWindows: AddWindows
    private let hideSpaces: ShowSpaces
    private let destroy: Destroy

    /// Nil if anything is missing or refused. Nothing is then shown.
    public init?() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let main = dlsym(library, "SLSMainConnectionID"),
              let create = dlsym(library, "SLSSpaceCreate"),
              let setLevel = dlsym(library, "SLSSpaceSetAbsoluteLevel"),
              let show = dlsym(library, "SLSShowSpaces"),
              let hide = dlsym(library, "SLSHideSpaces"),
              let add = dlsym(library, "SLSSpaceAddWindowsAndRemoveFromSpaces"),
              let destroy = dlsym(library, "SLSSpaceDestroy") else { return nil }
        connection = unsafeBitCast(main, to: Connection.self)()
        addWindows = unsafeBitCast(add, to: AddWindows.self)
        hideSpaces = unsafeBitCast(hide, to: ShowSpaces.self)
        self.destroy = unsafeBitCast(destroy, to: Destroy.self)
        space = unsafeBitCast(create, to: Create.self)(connection, 1, 0)
        guard connection != 0, space != 0 else { return nil }
        guard unsafeBitCast(setLevel, to: SetLevel.self)(connection, space, Self.level) == 0 else {
            _ = self.destroy(connection, space)
            return nil
        }
        unsafeBitCast(show, to: ShowSpaces.self)(connection, [space] as CFArray)
    }

    /// If macOS ignored this, the windows would stay behind the Lock Screen, where they do no harm.
    public func add(windows: [Int]) {
        addWindows(connection, space, windows as CFArray, 7)
    }

    public func close() {
        hideSpaces(connection, [space] as CFArray)
        _ = destroy(connection, space)
    }
}
