import CoreGraphics
import Foundation

/// Remembers on disk that something is on the Lock Screen.
///
/// If Perch crashes, hangs or is stopped by force while the Mac is locked, the mark is still
/// there at the next start. The feature then turns itself off.
public struct LockMarker: Sendable {
    private let file: URL

    public init(file: URL = URL.applicationSupportDirectory.appending(path: "Perch/lock-screen-in-use")) {
        self.file = file
    }

    public var isSet: Bool { FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) }

    /// Returns false if it could not be written. Nothing may be shown then.
    public func set() -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: file)
            // Written through to the disk, so it survives a power cut too.
            let handle = try FileHandle(forWritingTo: file)
            try handle.synchronize()
            try handle.close()
            return isSet
        } catch {
            return false
        }
    }

    public func clear() { try? FileManager.default.removeItem(at: file) }
}

/// Ends the whole app if its main thread stops answering, and notices if the widgets are up
/// when they should not be.
///
/// A window belongs to its app, so when the app ends macOS removes the window. This works even
/// if every other safeguard is stuck, because it runs on a thread of its own.
public final class Watchdog: @unchecked Sendable {
    private let limit: Double
    private let onHang: @Sendable () -> Void
    /// Checked on every beat, without relying on any notification.
    private let isStillLocked: @Sendable () -> Bool
    private var misses = 0
    /// Called on the main thread when the Mac turns out to be unlocked.
    public var onUnexpectedUnlock: (@MainActor @Sendable () -> Void)?
    private let queue = DispatchQueue(label: "perch.watchdog", qos: .userInteractive)
    private var timer: (any DispatchSourceTimer)?
    /// In time that stands still while the Mac sleeps, so sleeping is not mistaken for hanging.
    private var lastAnswer = DispatchTime.now()

    public init(
        limit: Double = 3, isStillLocked: @escaping @Sendable () -> Bool = Watchdog.isScreenLocked,
        onHang: @escaping @Sendable () -> Void = { _exit(70) }
    ) {
        self.limit = limit
        self.isStillLocked = isStillLocked
        self.onHang = onHang
    }

    public static let isScreenLocked: @Sendable () -> Bool = {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    public func start() {
        queue.sync {
            guard timer == nil else { return }
            lastAnswer = .now()
            misses = 0
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 0.5, repeating: 0.5, leeway: .milliseconds(50))
            // Holds on to itself while it runs. An emergency exit must not vanish because
            // the object that started it did.
            timer.setEventHandler { self.check() }
            timer.resume()
            self.timer = timer
        }
    }

    public func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
        }
    }

    private func check() {
        let silence = Double(DispatchTime.now().uptimeNanoseconds - lastAnswer.uptimeNanoseconds) / 1e9
        if silence > limit { return onHang() }
        // Twice in a row, because the state changes a moment before or after the notification.
        misses = isStillLocked() ? 0 : misses + 1
        if misses >= 2 {
            misses = 0
            let action = onUnexpectedUnlock
            DispatchQueue.main.async { MainActor.assumeIsolated { action?() } }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            queue.async { self.lastAnswer = .now() }
        }
    }
}
