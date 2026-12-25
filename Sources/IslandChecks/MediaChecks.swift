import AppCore
import AppKit
import IslandCore
import IslandWindow
import MediaServices
import Preferences

/// Drives the real helper and the real island with a player that makes no sound.
/// It never sends a command unless that player is the one macOS would send it to.
final class MediaChecks {
    private static let player = "local.perch.silent-player"
    private let expect: (Bool, String, String) -> Void

    init(expect: @escaping (Bool, String, String) -> Void) { self.expect = expect }

    /// Returns false if it could not run.
    func run() async -> Bool {
        guard let path = ProcessInfo.processInfo.environment["PERCH_SILENT_PLAYER"], MediaController.helperLibrary != nil else {
            expect(false, "media: run this through Scripts/check.sh --media", "")
            return true
        }
        let coordinator = AppCoordinator(store: PreferencesStore(defaults: MemoryDefaults()), pointerLocation: { CGPoint(x: -9999, y: -9999) })
        coordinator.showsOverFullScreen = true
        coordinator.start()
        let media = MediaController(coordinator: coordinator)
        media.start()
        defer {
            media.stop()
            coordinator.stop()
        }
        await pause(2)
        if media.current?.isPlaying == true {
            await observe(media, coordinator)
            print("Something is really playing, so commands were not tested. Pause it and run this again.")
            return false
        }
        guard let island = coordinator.controllers.values.first else {
            expect(false, "media: an island appears", "")
            return true
        }

        let process = Process(), input = Pipe()
        process.executableURL = URL(filePath: path)
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        do { try process.run() } catch {
            expect(false, "media: the silent player starts", "\(error)")
            return true
        }
        defer { process.terminate() }
        func tell(_ line: String) { input.fileHandleForWriting.write(Data((line + "\n").utf8)) }
        func isTarget() -> Bool { media.current?.app == Self.player }

        let began = ContinuousClock.now
        // macOS scans a newly built app the first time it runs, which takes a while.
        expect(await wait(12) { isTarget() && media.current?.title == "Silent Track 1" }, "media: a new player appears by itself", "\(media.current?.app ?? "nothing")")
        guard isTarget() else { return true }
        print("     appeared after", (ContinuousClock.now - began).formatted(.units(allowed: [.milliseconds])))
        expect(await wait { island.machine.presentation == .compact }, "media: the island shows it", "\(island.machine.presentation)")
        expect(await wait { media.current?.artwork != nil }, "media: with its artwork", "")
        expect(media.current?.duration == 201 && media.current?.isShuffled != nil, "media: with its length and modes", "")
        let start = media.current?.position.elapsed(at: .now, duration: nil) ?? 0
        await pause(1)
        let moved = (media.current?.position.elapsed(at: .now, duration: nil) ?? 0) - start
        expect(abs(moved - 1) < 0.2, "media: the position moves by itself", "\(moved) s in 1 s")

        func command(_ command: MediaCommand, _ name: String, until done: @escaping () -> Bool) async {
            guard isTarget() else { return expect(false, "media: \(name)", "not sent, another player is in front") }
            media.perform(command)
            expect(await wait(3, done), "media: \(name)", "\(String(describing: media.current))".prefix(200).description)
        }
        await command(.togglePlayPause, "pause reaches the player and comes back") { media.current?.isPlaying == false && !media.isAwaitingPlayer }
        await command(.togglePlayPause, "play too") { media.current?.isPlaying == true && !media.isAwaitingPlayer }
        let firstKey = media.current?.artwork?.key
        await command(.next, "next track") { media.current?.title == "Silent Track 2" }
        if AppCoordinator.isScreenLocked {
            print("     the screen is locked, so the peek was not tested")
        } else {
            expect(await wait { island.machine.presentation == .peek }, "media: a new track peeks", "\(island.machine.presentation)")
        }
        expect(await wait { media.current?.artwork != nil && media.current?.artwork?.key != firstKey }, "media: and brings its own artwork", "")
        expect(await wait(5) { island.machine.presentation == .compact }, "media: the peek ends", "\(island.machine.presentation)")
        await command(.seek(0.5), "seeking") { abs((media.current?.position.elapsed(at: .now, duration: nil) ?? 0) - 101) < 4 }
        await command(.skip(-15), "skipping back 15 seconds") { abs((media.current?.position.elapsed(at: .now, duration: nil) ?? 0) - 86) < 5 }

        guard isTarget() else { return true }
        if !AppCoordinator.isScreenLocked {
            island.send(.swiped(.right))
            expect(await wait { media.current?.title == "Silent Track 1" }, "media: a swipe to the right goes back a track", "")
        }

        tell("live")
        expect(await wait { media.current?.kind == .live && media.current?.duration == nil }, "media: a live stream has no length", "")
        tell("track 1")
        _ = await wait { media.current?.kind == .track }

        // A paused player leaves after a while, and playing brings it back.
        coordinator.updatePreferences { $0.pausedTimeout = 1 }
        tell("pause")
        expect(await wait(4) { media.current == nil && island.machine.presentation == .idle }, "media: a paused player leaves", "\(island.machine.presentation)")
        tell("play")
        expect(await wait { isTarget() }, "media: and returns when it plays", "")

        coordinator.updatePreferences { $0.mediaApp = "com.apple.Music" }
        expect(await wait { media.current == nil }, "media: can be limited to one app", "")
        coordinator.updatePreferences { $0.mediaApp = nil }
        expect(await wait { isTarget() }, "media: and opened to all again", "")

        await recovery(media, coordinator, island, isTarget)
        tell("quit")
        expect(await wait(4) { !isTarget() }, "media: leaves when the player quits", "")
        return true
    }

    /// Checks a real player without touching it. Prints no titles.
    private func observe(_ media: MediaController, _ coordinator: AppCoordinator) async {
        guard let playing = media.current, let island = coordinator.controllers.values.first else { return }
        print("     real player:", playing.app, playing.kind, "length", playing.duration.map { "\(Int($0)) s" } ?? "none")
        expect(!playing.title.isEmpty, "real player: has a title", "")
        expect(await wait { island.machine.presentation == .compact || island.machine.presentation == .peek }, "real player: is on the island", "\(island.machine.presentation)")
        expect(await wait { playing.artwork == nil || island.media(for: MediaController.activityID)?.artwork != nil }, "real player: artwork is decoded and drawn", "")
        let content = island.media(for: MediaController.activityID)
        let before = content?.progress(at: .now), after = content?.progress(at: .now + 10)
        if let before, let after, let duration = content?.duration {
            expect(before > 0 && before <= 1 && abs((after - before) * duration - 10) < 0.5, "real player: the line moves at the right speed", "")
        }
        expect(NSWorkspace.shared.urlForApplication(withBundleIdentifier: playing.app) != nil, "real player: can be opened from the island", playing.app)
        // Restarting the helper only interrupts reading. The player does not notice.
        await recovery(media, coordinator, island, { media.current?.app == playing.app })
    }

    private func recovery(_ media: MediaController, _ coordinator: AppCoordinator, _ island: IslandController, _ isTarget: @escaping () -> Bool) async {
        guard let helper = await media.helperProcessIdentifier else { return expect(false, "media: the helper is running", "") }
        kill(helper, SIGKILL)
        let began = ContinuousClock.now
        await pause(0.3)
        let recovered = await wait(6) { isTarget() }
        let replacement = await media.helperProcessIdentifier
        expect(recovered && replacement != nil && replacement != helper, "media: recovers when the helper is killed", "")
        print("     recovered after", (ContinuousClock.now - began).formatted(.units(allowed: [.milliseconds])))

        coordinator.updatePreferences { $0.showMedia = false }
        let gone = await wait(3) { kill(replacement ?? 1, 0) != 0 }
        expect(gone, "media: turning it off ends the helper", "")
        expect(await wait { island.machine.presentation == .idle }, "media: and clears the island", "\(island.machine.presentation)")
        coordinator.updatePreferences { $0.showMedia = true }
        expect(await wait(4) { isTarget() }, "media: turning it on brings it back", "")
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func wait(_ seconds: Double = 2.5, _ condition: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }
}
