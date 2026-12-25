import CoreFoundation
import Darwin

/// Which displays are currently showing a full-screen Space.
public struct FullScreenReport: Equatable, Sendable {
    /// Display UUIDs, or "Main" when all displays share one set of Spaces.
    public var displays: Set<String>

    public init(displays: Set<String>) {
        self.displays = displays
    }

    public func contains(_ displayUUID: String) -> Bool {
        displays.contains(displayUUID) || displays.contains("Main")
    }
}

/// Reads the current Space of each display from SkyLight. Read only.
///
/// Public window lists cannot tell: on a Mac with a notch, a full-screen window and a zoomed
/// window can have exactly the same frame. Measured on macOS 27.2.1, both 1470 x 923.
public struct SpaceReader: Sendable {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private let mainConnection: MainConnection
    private let copySpaces: CopySpaces

    /// Nil if macOS no longer has these functions. The feature is then off.
    public init?() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let library = dlopen(path, RTLD_LAZY),
              let connection = dlsym(library, "SLSMainConnectionID"),
              let copy = dlsym(library, "SLSCopyManagedDisplaySpaces") else { return nil }
        mainConnection = unsafeBitCast(connection, to: MainConnection.self)
        copySpaces = unsafeBitCast(copy, to: CopySpaces.self)
    }

    public func fullScreenReport() -> FullScreenReport {
        let spaces = copySpaces(mainConnection())?.takeRetainedValue() as? [[String: Any]]
        return Self.parse(spaces ?? [])
    }

    static func parse(_ displays: [[String: Any]]) -> FullScreenReport {
        let fullScreenSpaceType = 4
        var found: Set<String> = []
        for display in displays {
            guard let id = display["Display Identifier"] as? String,
                  let current = display["Current Space"] as? [String: Any],
                  current["type"] as? Int == fullScreenSpaceType else { continue }
            found.insert(id)
        }
        return FullScreenReport(displays: found)
    }
}
