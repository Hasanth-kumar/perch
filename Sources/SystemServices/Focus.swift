import Foundation

public struct FocusMode: Equatable, Sendable {
    public var identifier: String
    public var name: String
    public var symbol: String

    public init(identifier: String, name: String, symbol: String) {
        self.identifier = identifier
        self.name = name
        self.symbol = symbol
    }

    private static let builtIn: [String: (name: String, symbol: String)] = [
        "com.apple.donotdisturb.mode.default": ("Do Not Disturb", "moon.fill"),
        "com.apple.sleep.sleep-mode": ("Sleep", "bed.double.fill"),
        "com.apple.focus.work": ("Work", "person.lanyardcard.fill"),
        "com.apple.focus.personal-time": ("Personal", "person.fill"),
        "com.apple.donotdisturb.mode.driving": ("Driving", "car.fill"),
        "com.apple.focus.reduce-interruptions": ("Reduce Interruptions", "apple.intelligence"),
    ]

    /// Reads the files macOS keeps in `~/Library/DoNotDisturb/DB`. Their format is not
    /// documented, so anything unexpected means "unknown" rather than an error.
    static func current(assertions: Data, configurations: Data?) -> FocusMode? {
        guard let root = try? JSONSerialization.jsonObject(with: assertions) as? [String: Any],
              let store = (root["data"] as? [[String: Any]])?.first,
              let record = (store["storeAssertionRecords"] as? [[String: Any]])?.last,
              let details = record["assertionDetails"] as? [String: Any],
              let identifier = details["assertionDetailsModeIdentifier"] as? String else { return nil }
        var name: String?, symbol: String?
        if let configurations, let root = try? JSONSerialization.jsonObject(with: configurations) as? [String: Any],
           let modes = (root["data"] as? [[String: Any]])?.first?["modeConfigurations"] as? [String: Any],
           let mode = (modes[identifier] as? [String: Any])?["mode"] as? [String: Any] {
            name = mode["name"] as? String
            symbol = mode["symbolImageName"] as? String
        }
        let known = builtIn[identifier]
        return FocusMode(identifier: identifier, name: name ?? known?.name ?? "Focus", symbol: symbol ?? known?.symbol ?? "moon.fill")
    }
}

/// Reports when a Focus is turned on, off or changed. macOS protects these files, so the
/// user must choose the folder once. A Focus that turns on by a schedule is not recorded there.
@MainActor
public final class FocusMonitor {
    public static let folder = URL.homeDirectory.appending(path: "Library/DoNotDisturb/DB", directoryHint: .isDirectory)

    public private(set) var current: FocusMode?
    /// The previous and the new Focus.
    public var onChange: ((FocusMode?, FocusMode?) -> Void)?
    private var source: DispatchSourceFileSystemObject?
    private var pending: Task<Void, Never>?

    public init() {}

    public static var isAllowed: Bool {
        (try? FileHandle(forReadingFrom: folder.appending(path: "Assertions.json")).close()) != nil
    }

    /// Returns false if macOS does not allow reading the folder.
    @discardableResult
    public func start() -> Bool {
        guard source == nil else { return true }
        guard Self.isAllowed else { return false }
        let descriptor = open(Self.folder.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return false }
        current = Self.read()
        // macOS replaces the files, so watch the folder rather than one of them.
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
        return true
    }

    public func stop() {
        source?.cancel()
        source = nil
        pending?.cancel()
        current = nil
    }

    private func changed() {
        // One change writes several files.
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }
            let latest = Self.read(), previous = current
            guard latest != previous else { return }
            current = latest
            onChange?(previous, latest)
        }
    }

    private static func read() -> FocusMode? {
        guard let assertions = try? Data(contentsOf: folder.appending(path: "Assertions.json")) else { return nil }
        return FocusMode.current(assertions: assertions, configurations: try? Data(contentsOf: folder.appending(path: "ModeConfigurations.json")))
    }
}
