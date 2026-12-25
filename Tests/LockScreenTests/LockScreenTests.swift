import CoreGraphics
import Foundation
import Testing
@testable import LockScreen

@Suite struct LockPolicyTests {
    private static let ready: LockPolicy = {
        var p = LockPolicy()
        (p.isEnabled, p.isArmed, p.isLocked, p.hasContent) = (true, true, true, true)
        return p
    }()

    @Test func theStartingStateShowsNothing() {
        #expect(!LockPolicy().mayShow)
        #expect(Self.ready.mayShow)
    }

    /// Every combination of the eight conditions, against the rule written out separately.
    @Test func everyConditionIsNeeded() {
        var shown = 0
        for bits in 0..<256 {
            func bit(_ i: Int) -> Bool { bits & (1 << i) != 0 }
            var p = LockPolicy()
            p.isEnabled = bit(0)
            p.isArmed = bit(1)
            p.setLocked(bit(2))
            p.isSessionActive = bit(3)
            p.isDisplayAsleep = bit(4)
            p.isScreenSaverRunning = bit(5)
            p.showsOverScreenSaver = bit(6)
            p.hasContent = bit(7)
            let isBlocked = !bit(0) || !bit(1) || !bit(2) || !bit(3) || bit(4) || (bit(5) && !bit(6)) || !bit(7)
            #expect(p.mayShow == !isBlocked)
            if p.mayShow { shown += 1 }
        }
        #expect(shown == 3)
    }

    @Test func neverShowsUnlessArmed() {
        var p = Self.ready
        p.isArmed = false
        #expect(!p.mayShow)
    }

    @Test func theTimeLimitLastsUntilTheNextLock() {
        var p = Self.ready
        p.timeOut()
        #expect(!p.mayShow)
        p.setLocked(true)
        #expect(!p.mayShow)
        p.setLocked(false)
        #expect(!p.mayShow)
        p.setLocked(true)
        #expect(p.mayShow)
    }

    @Test func aFailureIsFinal() {
        var p = Self.ready
        p.fail()
        p.setLocked(false)
        p.setLocked(true)
        #expect(!p.mayShow)
    }
}

@Suite struct LockLayoutTests {
    private let player = CGSize(width: 364, height: 124)

    @Test func neverReachesTheClockOrThePasswordField() {
        for width in stride(from: 640.0, through: 6016, by: 97) {
            for height in stride(from: 400.0, through: 3384, by: 61) {
                for origin in [CGPoint.zero, CGPoint(x: -1920, y: 300), CGPoint(x: 0.5, y: -900)] {
                    let screen = CGRect(origin: origin, size: CGSize(width: width, height: height))
                    let top = screen.maxY - height * LockLayout.clockShare, bottom = screen.minY + height * LockLayout.loginShare
                    for (hasRow, size) in [(true, player), (false, player), (true, nil), (false, nil)] as [(Bool, CGSize?)] {
                        let layout = LockLayout(screen: screen, hasRow: hasRow, playerSize: size)
                        for frame in [layout.row, layout.player].compactMap(\.self) {
                            #expect(frame.maxY <= top + 1 && frame.minY >= bottom - 1)
                            #expect(frame.minX >= screen.minX && frame.maxX <= screen.maxX)
                        }
                        if let row = layout.row, let player = layout.player { #expect(!row.intersects(player)) }
                        if size == nil { #expect(layout.player == nil) }
                        if !hasRow { #expect(layout.row == nil) }
                    }
                }
            }
        }
    }

    @Test func fitsOnThisMac() throws {
        let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let layout = LockLayout(screen: screen, hasRow: true, playerSize: player)
        let row = try #require(layout.row), box = try #require(layout.player)
        #expect(row.midX == 735 && box.midX == 735)
        // At least a third of the screen stays free for logging in.
        #expect(box.minY >= 956 / 3)
    }

    @Test func showsNothingRatherThanSqueezing() {
        let tiny = LockLayout(screen: CGRect(x: 0, y: 0, width: 300, height: 200), hasRow: true, playerSize: player)
        #expect(tiny.row == nil && tiny.player == nil)
        let short = LockLayout(screen: CGRect(x: 0, y: 0, width: 1280, height: 420), hasRow: true, playerSize: player)
        #expect(short.row == nil && short.player != nil)
        #expect(LockLayout(screen: .zero, hasRow: true, playerSize: player).player == nil)
    }
}

@Suite struct LockMarkerTests {
    private let file = URL.temporaryDirectory.appending(path: "perch-tests-\(UUID().uuidString)/mark")

    @Test func remembersAndForgets() {
        let marker = LockMarker(file: file)
        #expect(!marker.isSet)
        #expect(marker.set() && marker.isSet)
        #expect(marker.set())
        // A new start of the app reads the same file.
        #expect(LockMarker(file: file).isSet)
        marker.clear()
        marker.clear()
        #expect(!marker.isSet)
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    @Test func saysWhenItCannotWrite() {
        #expect(!LockMarker(file: URL(filePath: "/System/perch-test/mark")).set())
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false
    var value: Bool { lock.withLock { stored } }
    func raise() { lock.withLock { stored = true } }
}

@Suite(.serialized) struct WatchdogTests {
    @Test func leavesAHealthyAppAlone() async {
        let hung = Flag()
        let watchdog = Watchdog(limit: 0.8, isStillLocked: { true }) { hung.raise() }
        watchdog.start()
        try? await Task.sleep(for: .seconds(2.5))
        watchdog.stop()
        #expect(!hung.value)
    }

    @Test func noticesABlockedMainThread() async {
        let hung = Flag()
        let watchdog = Watchdog(limit: 0.8, isStillLocked: { true }) { hung.raise() }
        watchdog.start()
        DispatchQueue.main.async { Thread.sleep(forTimeInterval: 2.5) }
        try? await Task.sleep(for: .seconds(2))
        #expect(hung.value)
        watchdog.stop()
    }

    @Test func noticesAnUnlockNobodyReported() async {
        let told = Flag()
        let watchdog = Watchdog(limit: 5, isStillLocked: { false }) {}
        watchdog.onUnexpectedUnlock = { told.raise() }
        watchdog.start()
        try? await Task.sleep(for: .seconds(1.8))
        watchdog.stop()
        #expect(told.value)
    }

    /// This failed in the first rehearsal: the watchdog was freed, and a frozen app stayed up.
    @Test func worksEvenIfNobodyKeepsIt() async {
        let hung = Flag()
        Watchdog(limit: 0.8, isStillLocked: { true }) { hung.raise() }.start()
        DispatchQueue.main.async { Thread.sleep(forTimeInterval: 2.5) }
        try? await Task.sleep(for: .seconds(2))
        #expect(hung.value)
        try? await Task.sleep(for: .seconds(1))
    }

    @Test func stoppingEndsIt() async {
        let hung = Flag()
        let watchdog = Watchdog(limit: 0.3, isStillLocked: { true }) { hung.raise() }
        watchdog.start()
        watchdog.stop()
        DispatchQueue.main.async { Thread.sleep(forTimeInterval: 1) }
        try? await Task.sleep(for: .seconds(1.3))
        #expect(!hung.value)
    }
}
