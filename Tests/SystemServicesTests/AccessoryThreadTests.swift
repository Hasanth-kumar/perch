import Foundation
import Testing
@testable import SystemServices

/// Stands in for a Bluetooth device, so the test needs neither one nor the permission.
private final class FakeDevice: NSObject {
    @objc let addressString: String
    init(_ address: String) { addressString = address }
}

@MainActor @Suite struct AccessoryThreadTests {
    /// macOS reports devices on a background thread. That once ended the app.
    @Test func survivesCallsFromABackgroundThread() async {
        var asked: [String] = []
        let monitor = AccessoryMonitor(find: { asked.append($0); return nil })
        nonisolated(unsafe) let target: NSObject = monitor
        await withCheckedContinuation { done in
            DispatchQueue(label: "bluetooth").async {
                _ = target.perform(NSSelectorFromString("connected:device:"), with: NSObject(), with: FakeDevice("one"))
                _ = target.perform(NSSelectorFromString("disconnected:device:"), with: NSObject(), with: FakeDevice("two"))
                DispatchQueue.main.async { done.resume() }
            }
        }
        #expect(asked == ["one", "two"])
        // Nothing may be registered before macOS has given permission.
        #expect(!monitor.isRunning)
    }
}
