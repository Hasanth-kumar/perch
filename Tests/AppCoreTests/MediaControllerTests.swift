import Foundation
import IslandCore
import IslandUI
import MediaServices
import Preferences
import Testing
@testable import AppCore

/// A player under the test's control.
private final class FakeSource: NowPlayingSource, @unchecked Sendable {
    let updates: AsyncStream<NowPlaying?>
    let output: AsyncStream<NowPlaying?>.Continuation
    private let lock = NSLock()
    private var log: [SourceCommand] = []
    private var stopped = false

    init() { (updates, output) = AsyncStream.makeStream() }
    var commands: [SourceCommand] { lock.withLock { log } }
    var isStopped: Bool { lock.withLock { stopped } }
    func start() async {}
    func stop() async { lock.withLock { stopped = true } }
    func send(_ command: SourceCommand) async { lock.withLock { log.append(command) } }
}

private func track(_ title: String = "Song", playing: Bool = true, elapsed: TimeInterval = 50) -> NowPlaying {
    NowPlaying(
        app: "player", title: title, artist: "Artist", duration: 200,
        position: PlaybackPosition(elapsed: elapsed, date: .now, rate: playing ? 1 : 0),
        isPlaying: playing, isShuffled: false, repeatMode: .off
    )
}

@MainActor @Suite(.serialized) struct MediaControllerTests {
    private func make(_ change: (inout Preferences) -> Void = { _ in }) -> (AppCoordinator, MediaController, () -> [FakeSource], () -> Void) {
        let store = PreferencesStore(defaults: MemoryDefaults())
        var preferences = Preferences()
        change(&preferences)
        store.save(preferences)
        // Never started, so no windows appear.
        let coordinator = AppCoordinator(store: store)
        var sources: [FakeSource] = []
        let media = MediaController(coordinator: coordinator) {
            sources.append(FakeSource())
            return sources.last
        }
        return (coordinator, media, { sources }, {
            media.stop()
        })
    }

    private func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    @Test func showsWhatTheSourceReports() async {
        let (_, media, sources, finish) = make()
        defer { finish() }
        media.start()
        sources()[0].output.yield(track())
        #expect(await wait { media.current?.title == "Song" })
        sources()[0].output.yield(nil)
        #expect(await wait { media.current == nil })
    }

    @Test func turnsButtonsIntoPlayerCommands() async {
        let (_, media, sources, finish) = make()
        defer { finish() }
        media.start()
        let source = sources()[0]
        source.output.yield(track(playing: true, elapsed: 50))
        _ = await wait { media.current != nil }
        media.perform(.togglePlayPause)
        _ = await wait { source.commands.count == 1 }
        media.perform(.seek(0.25))
        _ = await wait { source.commands.count == 2 }
        media.perform(.toggleShuffle)
        _ = await wait { source.commands.count == 3 }
        media.perform(.cycleRepeat)
        #expect(await wait { source.commands.count == 4 })
        #expect(source.commands == [.togglePlayPause, .seek(50), .shuffle(true), .repeatMode(.all)])
        // The island shows the change before the player confirms it.
        #expect(media.current?.isShuffled == true && media.current?.repeatMode == .all)
    }

    @Test func thePlayButtonAnswersBeforeThePlayer() async {
        let (_, media, sources, finish) = make()
        defer { finish() }
        media.start()
        let source = sources()[0]
        source.output.yield(track(playing: true, elapsed: 50))
        _ = await wait { media.current != nil }
        media.perform(.togglePlayPause)
        #expect(media.current?.isPlaying == false && media.isAwaitingPlayer)
        // The clock stops where it was.
        let elapsed = media.current?.position.elapsed(at: .now + 60, duration: 200) ?? 0
        #expect(abs(elapsed - 50) < 2)
        // News that was already on its way does not flip it back.
        source.output.yield(track(playing: true, elapsed: 51))
        try? await Task.sleep(for: .milliseconds(80))
        #expect(media.current?.isPlaying == false && media.isAwaitingPlayer)
        source.output.yield(track(playing: false, elapsed: 51))
        #expect(await wait { !media.isAwaitingPlayer })
        #expect(media.current?.isPlaying == false)
    }

    @Test func aPlayerThatIgnoresTheButtonIsBelieved() async {
        let (_, media, sources, finish) = make()
        defer { finish() }
        media.start()
        sources()[0].output.yield(track(playing: true))
        _ = await wait { media.current != nil }
        media.perform(.togglePlayPause)
        #expect(media.current?.isPlaying == false)
        #expect(await wait { media.current?.isPlaying == true })
        #expect(!media.isAwaitingPlayer)
    }

    @Test func skippingStaysInsideTheTrack() async {
        let (_, media, sources, finish) = make()
        defer { finish() }
        media.start()
        let source = sources()[0]
        source.output.yield(track(playing: false, elapsed: 5))
        source.output.yield(track(playing: true, elapsed: 5))
        _ = await wait { media.current != nil }
        media.perform(.skip(-15))
        _ = await wait { source.commands.count == 1 }
        media.perform(.skip(9999))
        _ = await wait { source.commands.count == 2 }
        #expect(source.commands == [.seek(0), .seek(200)])
    }

    @Test func offMeansNothingRuns() async {
        let (coordinator, media, sources, finish) = make { $0.showMedia = false }
        defer { finish() }
        media.start()
        #expect(sources().isEmpty)
        coordinator.updatePreferences { $0.showMedia = true }
        #expect(sources().count == 1)
        sources()[0].output.yield(track())
        _ = await wait { media.current != nil }
        coordinator.updatePreferences { $0.showMedia = false }
        #expect(media.current == nil)
        #expect(await wait { sources()[0].isStopped })
        // Late news from a stopped source must be ignored.
        sources()[0].output.yield(track("Late"))
        try? await Task.sleep(for: .milliseconds(50))
        #expect(media.current == nil)
    }

    @Test func fallsBackWhenTheSourceGivesUp() async {
        let (_, media, sources, finish) = make()
        defer { finish() }
        media.start()
        #expect(!media.isUsingFallback)
        sources()[0].output.finish()
        #expect(await wait { media.isUsingFallback })
    }

    @Test func pausedMusicLeavesAfterTheChosenTime() async {
        let (_, media, sources, finish) = make { $0.pausedTimeout = 0.1 }
        defer { finish() }
        media.start()
        sources()[0].output.yield(track())
        _ = await wait { media.current != nil }
        sources()[0].output.yield(track(playing: false))
        #expect(await wait { media.current?.isPlaying == false })
        #expect(await wait { media.current == nil })
    }
}
