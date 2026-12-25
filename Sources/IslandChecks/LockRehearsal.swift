import AppCore
import AppKit
import IslandCore
import IslandUI
import LockScreen
import PrivateBridge
import SwiftUI

/// Tests the Lock Screen widgets and their emergency exits on the normal desktop.
/// Nothing here can appear on the Lock Screen: the test ends at once if the Mac is locked.
final class LockRehearsal {
    private let expect: (Bool, String, String) -> Void
    private let folder = URL.temporaryDirectory.appending(path: "perch-lock-rehearsal")

    init(expect: @escaping (Bool, String, String) -> Void) { self.expect = expect }

    private static var held: LockPresenter?

    private static func model() -> LockModel {
        let model = LockModel()
        model.setMedia(SampleContent.media)
        model.pills = [
            LockPill(id: "power", symbolName: "battery.50percent", text: "49%", level: 0.49),
            LockPill(id: "event", symbolName: "calendar", text: "Event", countdown: .now + 720),
            LockPill(id: "focus", symbolName: "moon.fill", text: "Do Not Disturb"),
        ]
        return model
    }

    /// The other half of the tests below: shows the widgets, then freezes or waits to be killed.
    static func child(_ mode: String, marker: URL) {
        let presenter = LockPresenter(
            model: model(), surface: DesktopSurface(), marker: LockMarker(file: marker),
            watchdog: Watchdog(isStillLocked: { true }), timeLimit: nil
        )
        guard let screen = NSScreen.screens.first?.frame, presenter.show(on: screen) else { exit(1) }
        held = presenter
        guard mode == "freeze" else { return }
        // Long enough for the windows to be drawn, then nothing answers any more.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { while true { sleep(1000) } }
    }

    func run() async {
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in _exit(0) }
        guard !AppCoordinator.isScreenLocked, let screen = NSScreen.screens.first?.frame else { return print("The Mac is locked, so nothing was tested.") }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        await windows(screen)
        await exits(screen)
        await children()
        await space(screen)
    }

    private func windows(_ screen: CGRect) async {
        let marker = LockMarker(file: folder.appending(path: "a"))
        let presenter = LockPresenter(
            model: Self.model(), surface: DesktopSurface(), marker: marker, watchdog: Watchdog(isStillLocked: { true }), timeLimit: nil
        )
        expect(presenter.show(on: screen), "lock: the widgets appear", "")
        await pause(0.6)
        expect(marker.isSet, "lock: the mark is on disk while they do", "")
        guard let row = presenter.layout?.row, let player = presenter.layout?.player else { return expect(false, "lock: both parts fit", "") }
        expect(presenter.windows.allSatisfy { !$0.canBecomeKey && !$0.isKeyWindow }, "lock: they cannot take the keyboard", "")
        let numbers = Set(presenter.windows.map(\.windowNumber))
        func isOurs(_ x: CGFloat, _ y: CGFloat) -> Bool { numbers.contains(NSWindow.windowNumber(at: CGPoint(x: x, y: y), belowWindowWithWindowNumber: 0)) }
        expect(isOurs(player.midX, player.midY), "lock: the player takes clicks", "")
        expect(!isOurs(row.midX, row.midY), "lock: the row lets clicks through", "")
        expect(!isOurs(player.midX, player.minY - 3) && !isOurs(player.minX - 3, player.midY), "lock: nothing around the player takes clicks", "")
        var blocked = 0, tested = 0
        for x in stride(from: screen.minX + 5, to: screen.maxX, by: 21) {
            for y in stride(from: screen.minY + 5, to: screen.minY + screen.height * LockLayout.loginShare, by: 13) {
                tested += 1
                if isOurs(x, y) { blocked += 1 }
            }
        }
        expect(blocked == 0, "lock: \(tested) points around the password field are all free", "\(blocked) blocked")
        presenter.hide()
        presenter.hide()
        await pause(0.2)
        expect(!presenter.isShowing && !isOurs(player.midX, player.midY) && !marker.isSet, "lock: hiding leaves nothing behind", "")
    }

    private func exits(_ screen: CGRect) async {
        var timedOut = false
        let limited = LockPresenter(
            model: Self.model(), surface: DesktopSurface(), marker: LockMarker(file: folder.appending(path: "b")),
            watchdog: Watchdog(isStillLocked: { true }), timeLimit: .seconds(1)
        )
        limited.onTimeOut = { timedOut = true }
        limited.show(on: screen)
        await pause(1.5)
        expect(!limited.isShowing && timedOut, "lock: the time limit removes them", "")

        // This Mac is not locked now, so the independent check has to take them down by itself.
        let real = LockPresenter(model: Self.model(), surface: DesktopSurface(), marker: LockMarker(file: folder.appending(path: "c")), timeLimit: nil)
        real.show(on: screen)
        let appeared = real.isShowing
        await pause(2)
        expect(appeared && !real.isShowing, "lock: they leave an unlocked Mac without being told", "")

        final class Refusing: LockSurface {
            func raise(_ windows: [NSWindow]) -> Bool { false }
            func lower() {}
        }
        let refused = LockPresenter(model: Self.model(), surface: Refusing(), marker: LockMarker(file: folder.appending(path: "d")), timeLimit: nil)
        expect(!refused.show(on: screen) && !refused.isShowing && !LockMarker(file: folder.appending(path: "d")).isSet, "lock: if macOS refuses, nothing stays", "")
    }

    private func children() async {
        for mode in ["freeze", "wait"] {
            let mark = folder.appending(path: mode), process = Process()
            process.executableURL = Bundle.main.executableURL
            process.arguments = ["--lock-child", mode, mark.path(percentEncoded: false)]
            process.standardOutput = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return expect(false, "lock: the test copy starts", "") }
            let pid = process.processIdentifier
            let appeared = await wait(5) { Self.windowCount(pid) == 2 }
            expect(appeared, "lock: a test copy shows its widgets", "\(Self.windowCount(pid)) windows")
            let began = ContinuousClock.now
            if mode == "wait" { kill(pid, SIGKILL) }
            let ended = await wait(8) { !process.isRunning }
            let time = (ContinuousClock.now - began).formatted(.units(allowed: [.seconds, .milliseconds]))
            if mode == "freeze" {
                expect(ended && process.terminationStatus == 70, "lock: frozen, it ends itself", "running: \(process.isRunning)")
                print("     ended after", time)
            }
            if !ended { process.terminate(); kill(pid, SIGKILL) }
            expect(await wait(2) { Self.windowCount(pid) == 0 }, "lock: and its windows are gone (\(mode == "freeze" ? "frozen" : "killed"))", "")
            expect(LockMarker(file: mark).isSet, "lock: and the mark tells the next start", "")
        }
    }

    /// The private functions, on the unlocked desktop, with two tiny windows for less than a second.
    /// macOS does not say whether they worked, so look at which window ends up in front.
    private func space(_ screen: CGRect) async {
        func make(_ level: NSWindow.Level) -> NSPanel {
            let frame = CGRect(x: screen.midX - 20, y: screen.midY, width: 40, height: 4)
            let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.ignoresMouseEvents = true
            window.backgroundColor = .black
            window.level = level
            window.orderFrontRegardless()
            return window
        }
        func lowIsInFront(_ low: NSWindow, _ high: NSWindow) -> Bool? {
            let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [])
                .compactMap { $0[kCGWindowNumber as String] as? Int }
            guard let a = list.firstIndex(of: low.windowNumber), let b = list.firstIndex(of: high.windowNumber) else { return nil }
            return a < b
        }
        let low = make(.normal), high = make(.screenSaver)
        await pause(0.2)
        expect(lowIsInFront(low, high) == false, "lock: a low window starts behind a high one", "")
        guard let space = LockScreenSpace() else { return expect(false, "lock: SkyLight makes a layer", "") }
        space.add(windows: [low.windowNumber])
        await pause(0.2)
        expect(lowIsInFront(low, high) == true, "lock: SkyLight's layer lifts it above", "")
        space.close()
        await pause(0.2)
        expect(lowIsInFront(low, high) == false, "lock: closing the layer puts it back behind", "")

        // The order Perch uses: windows first, then the layer.
        if let again = LockScreenSpace() {
            again.add(windows: [low.windowNumber])
            await pause(0.2)
            low.orderOut(nil)
            low.close()
            again.close()
            await pause(0.2)
        }
        expect(lowIsInFront(low, high) == nil, "lock: taking down the window first leaves nothing", "")
        high.close()
    }

    private static func windowCount(_ pid: pid_t) -> Int {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid }.count
    }

    /// A picture of the widgets in place, over a stand-in Lock Screen.
    static func savePicture(to folder: URL) {
        let size = CGSize(width: 1470, height: 956), layout = LockLayout(screen: CGRect(origin: .zero, size: size), hasRow: true, playerSize: LockModel.playerSize)
        guard let row = layout.row, let player = layout.player else { return }
        let model = model()
        func place(_ view: some View, _ frame: CGRect) -> some View {
            view.frame(width: frame.width, height: frame.height).position(x: frame.midX, y: size.height - frame.midY)
        }
        let picture = ZStack {
            LinearGradient(colors: [Color(red: 0.16, green: 0.24, blue: 0.42), Color(red: 0.62, green: 0.46, blue: 0.58), Color(red: 0.30, green: 0.34, blue: 0.42)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                Text("Friday 25 December").font(.system(size: 22, weight: .semibold))
                Text("15:24").font(.system(size: 120, weight: .semibold))
                Spacer()
                Circle().fill(.white.opacity(0.35)).frame(width: 60, height: 60)
                Text("Name").font(.system(size: 14, weight: .semibold)).padding(.top, 8)
                Capsule().fill(.white.opacity(0.25)).frame(width: 190, height: 32).padding(.top, 10)
            }
            .foregroundStyle(.white.opacity(0.85))
            .padding(.vertical, 62)
            place(LockRowView(model: model), row)
            place(IslandView(model: model.player), player)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.isStaticRender, true)
        let renderer = ImageRenderer(content: picture)
        guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: folder.appending(path: "lock.png"))
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func wait(_ seconds: Double, _ condition: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }
}
