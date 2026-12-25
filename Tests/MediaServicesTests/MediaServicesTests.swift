import Foundation
import IslandCore
import Testing
@testable import MediaServices

private let now = Date(timeIntervalSince1970: 1_000_000)

private func track(
    _ title: String = "Song", app: String = "player", playing: Bool = true, artwork: String? = "a", duration: TimeInterval? = 200
) -> NowPlaying {
    NowPlaying(
        app: app, title: title, artist: "Artist", duration: duration,
        position: PlaybackPosition(elapsed: 10, date: now, rate: playing ? 1 : 0), isPlaying: playing,
        artwork: artwork.map { ArtworkData(key: $0, data: Data()) }
    )
}

@Suite struct HelperMessageTests {
    private func decode(_ json: String, artworks: ArtworkMemory = ArtworkMemory()) throws -> NowPlaying? {
        try JSONDecoder().decode(HelperMessage.self, from: Data(json.utf8)).nowPlaying(artworks: artworks, now: now)
    }

    @Test func readsATrack() throws {
        let media = try #require(try decode("""
        {"title":"Song","artist":"Band","duration":201,"elapsed":30.5,"timestamp":999990,"rate":1,"playing":true,
         "bundle":"com.apple.Music","commands":[0,1,2,4,5,24,25,26],"shuffle":3,"repeat":2,"explicit":1}
        """))
        #expect(media.app == "com.apple.Music" && media.title == "Song" && media.artist == "Band")
        #expect(media.position.elapsed(at: now, duration: media.duration) == 40.5)
        #expect(media.isShuffled == true && media.repeatMode == .one && media.isExplicit)
        #expect(media.canSeek && media.canSkipTracks && media.kind == .track)
    }

    @Test func namesTheBrowserNotItsHelper() throws {
        #expect(try decode(#"{"title":"Video","bundle":"com.apple.WebKit.GPU","parent":"com.apple.Safari"}"#)?.app == "com.apple.Safari")
    }

    @Test func pausedPlayersDoNotAdvance() throws {
        // Some players leave the rate at 1 while paused.
        let media = try #require(try decode(#"{"title":"T","bundle":"b","elapsed":5,"timestamp":0,"rate":1,"playing":false,"duration":60}"#))
        #expect(media.position.elapsed(at: now, duration: 60) == 5)
    }

    @Test func liveStreamsHaveNoLength() throws {
        let media = try #require(try decode(#"{"title":"Radio","bundle":"b","live":true,"duration":99999,"playing":true}"#))
        #expect(media.kind == .live && media.duration == nil && !media.canSeek)
    }

    @Test(arguments: ["{}", #"{"bundle":"b"}"#, #"{"bundle":"b","title":"  "}"#, #"{"title":"No app"}"#])
    func nothingToShow(json: String) throws {
        #expect(try decode(json) == nil)
    }

    @Test func oneOddFieldDoesNotLoseTheRest() throws {
        let media = try #require(try decode(#"{"title":"T","bundle":"b","duration":"long","shuffle":"x","artist":7,"playing":1}"#))
        #expect(media.title == "T" && media.duration == nil && media.artist == "" && media.isPlaying)
    }

    @Test func hidesModesThePlayerLacks() throws {
        let media = try #require(try decode(#"{"title":"T","bundle":"b","commands":[0,1,2],"duration":60}"#))
        #expect(media.isShuffled == nil && media.repeatMode == nil && !media.canSkipTracks && !media.canSeek)
    }

    @Test func assumesUsualCommandsWhenNoneAreReported() throws {
        for commands in ["", #","commands":[]"#] {
            let media = try #require(try decode(#"{"title":"T","bundle":"b","duration":60\#(commands)}"#))
            #expect(media.canSkipTracks && media.canSeek)
        }
    }

    @Test func remembersArtworkSentEarlier() throws {
        let memory = ArtworkMemory()
        let picture = Data([1, 2, 3]).base64EncodedString()
        #expect(try decode(#"{"title":"A","bundle":"b","artworkKey":"k","artwork":"\#(picture)"}"#, artworks: memory)?.artwork?.data == Data([1, 2, 3]))
        #expect(try decode(#"{"title":"A","bundle":"b","artworkKey":"k"}"#, artworks: memory)?.artwork?.key == "k")
        #expect(try decode(#"{"title":"A","bundle":"b","artworkKey":""}"#, artworks: memory)?.artwork == nil)
        #expect(try decode(#"{"title":"A","bundle":"b","artworkKey":"unknown"}"#, artworks: memory)?.artwork == nil)
    }
}

@Suite struct LineBufferTests {
    @Test func joinsLinesThatArriveInPieces() {
        var buffer = LineBuffer()
        #expect(buffer.append(Data("one\ntw".utf8)) == [Data("one".utf8)])
        #expect(buffer.append(Data("o\n\nthree\n".utf8)) == [Data("two".utf8), Data("three".utf8)])
        #expect(buffer.append(Data()).isEmpty)
    }

    @Test func doesNotGrowForever() {
        var buffer = LineBuffer()
        for _ in 0..<5 { _ = buffer.append(Data(repeating: 65, count: 1_000_000)) }
        #expect(buffer.append(Data("\nok\n".utf8)).last == Data("ok".utf8))
    }
}

@Suite struct TitleCleanerTests {
    @Test(arguments: [
        ("Heroes (2017 Remaster)", "Heroes"), ("Heroes - 2017 Remaster", "Heroes"),
        ("Song (Official Video) [HD]", "Song"), ("Song [4K]", "Song"), ("Song - Single Version", "Song"),
        ("Song (Live at the Arena)", "Song (Live at the Arena)"), ("Song (Someone Remix)", "Song (Someone Remix)"),
        ("Song (feat. Somebody)", "Song (feat. Somebody)"), ("Song (Reprise)", "Song (Reprise)"),
        ("Stereo Hearts", "Stereo Hearts"), ("(Remastered)", "(Remastered)"), ("Monologue (Shd)", "Monologue (Shd)"),
        ("Artist - Title", "Artist - Title"), ("", ""),
    ])
    func cleans(input: String, expected: String) {
        #expect(TitleCleaner.clean(input) == expected)
    }
}

@Suite struct MediaPolicyTests {
    private func policy(_ change: (inout MediaSettings) -> Void = { _ in }) -> MediaPolicy {
        var settings = MediaSettings()
        change(&settings)
        return MediaPolicy(settings: settings)
    }

    @Test func showsAndHides() {
        var p = policy()
        #expect(p.handle(.update(track())) == [.show(track())])
        #expect(p.handle(.update(track())).isEmpty)
        #expect(p.handle(.update(nil)) == [.hide])
        #expect(p.handle(.update(nil)).isEmpty)
    }

    @Test func peeksForANewTrackButNotTheFirst() {
        var p = policy()
        #expect(!p.handle(.update(track("One"))).contains(.peek))
        #expect(p.handle(.update(track("Two"))).contains(.peek))
        #expect(!p.handle(.update(track("Two"))).contains(.peek))
        #expect(!p.handle(.update(track("Three", playing: false))).contains(.peek))
        var quiet = policy { $0.peeksOnTrackChange = false }
        _ = quiet.handle(.update(track("One")))
        #expect(!quiet.handle(.update(track("Two"))).contains(.peek))
    }

    @Test func somethingAlreadyPausedIsNotShown() {
        var p = policy()
        #expect(p.handle(.update(track(playing: false))).isEmpty)
        #expect(p.handle(.update(track())) == [.show(track())])
    }

    @Test func pausedPlayerLeavesAfterAWhileAndReturnsOnPlay() {
        var p = policy()
        _ = p.handle(.update(track()))
        #expect(p.handle(.update(track(playing: false))).contains(.startTimer(.paused, .seconds(30))))
        #expect(p.handle(.timerFired(.paused)) == [.hide])
        // Another report of the same pause must not bring it back.
        #expect(p.handle(.update(track(playing: false))).isEmpty)
        #expect(p.handle(.update(track())) == [.show(track())])
    }

    @Test func playingAgainCancelsTheTimer() {
        var p = policy()
        _ = p.handle(.update(track()))
        _ = p.handle(.update(track(playing: false)))
        #expect(p.handle(.update(track())).contains(.cancelTimer(.paused)))
        #expect(p.handle(.timerFired(.paused)).isEmpty)
    }

    @Test func pausedPlayerCanStayForever() {
        var p = policy { $0.pausedTimeout = nil }
        _ = p.handle(.update(track()))
        #expect(p.handle(.update(track(playing: false))) == [.show(track(playing: false))])
    }

    @Test func keepsTheOldPictureUntilTheNewOneArrives() {
        var p = policy()
        _ = p.handle(.update(track("One", artwork: "a")))
        let first = p.handle(.update(track("Two", artwork: nil)))
        #expect(first.contains { if case .startTimer(.artwork, _) = $0 { true } else { false } })
        #expect(p.shown?.artwork?.key == "a" && p.shown?.title == "Two")
        #expect(p.handle(.update(track("Two", artwork: "b"))).contains(.cancelTimer(.artwork)))
        #expect(p.shown?.artwork?.key == "b")
    }

    @Test func givesUpOnAPictureThatNeverComes() {
        var p = policy()
        _ = p.handle(.update(track("One", artwork: "a")))
        _ = p.handle(.update(track("Two", artwork: nil)))
        _ = p.handle(.timerFired(.artwork))
        #expect(p.shown?.title == "Two" && p.shown?.artwork == nil)
    }

    @Test func ignoresShortClipsAndMessagePreviews() {
        var p = policy()
        #expect(p.handle(.update(track(duration: 3))).isEmpty)
        #expect(p.handle(.update(track(app: "com.apple.MobileSMS"))).isEmpty)
        _ = p.handle(.update(track("Music")))
        #expect(p.handle(.update(track("Ping", duration: 2))).isEmpty)
        #expect(p.shown?.title == "Music")
    }

    @Test func canBeLimitedToOneApp() {
        var p = policy { $0.onlyApp = "com.apple.Music" }
        #expect(p.handle(.update(track(app: "browser"))).isEmpty)
        #expect(p.handle(.update(track(app: "com.apple.Music"))).count == 1)
        var any = policy()
        _ = any.handle(.update(track(app: "browser")))
        var settings = MediaSettings()
        settings.onlyApp = "com.apple.Music"
        #expect(any.handle(.settings(settings)) == [.hide])
        #expect(any.handle(.settings(MediaSettings())) == [.show(track(app: "browser"))])
    }

    @Test func canHideWhileThePlayerIsInFront() {
        var p = policy { $0.hidesWhenPlayerIsFront = true }
        _ = p.handle(.update(track(app: "player")))
        #expect(p.handle(.frontApp("player")) == [.hide])
        #expect(p.handle(.frontApp("editor")) == [.show(track(app: "player"))])
    }

    @Test func neverStaysStuck() {
        let updates: [NowPlaying?] = [
            nil, track("A"), track("A", playing: false), track("A", artwork: nil), track("B"), track("B", playing: false, artwork: nil),
            track("C", app: "com.apple.MobileSMS"), track("D", duration: 2), track("E", app: "browser", artwork: "e", duration: nil),
        ]
        var random = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            var p = policy { $0.hidesWhenPlayerIsFront = Bool.random() }
            var running: Set<MediaTimer> = []
            var visible = false
            func apply(_ outputs: [MediaPolicyOutput]) {
                for output in outputs {
                    switch output {
                    case .show: visible = true
                    case .hide: visible = false
                    case .peek: #expect(visible)
                    case .startTimer(let t, _): running.insert(t)
                    case .cancelTimer(let t): running.remove(t)
                    }
                }
            }
            for _ in 0..<60 {
                switch Int.random(in: 0..<6, using: &random) {
                case 0 where !running.isEmpty:
                    let timer = running.randomElement()!
                    running.remove(timer)
                    apply(p.handle(.timerFired(timer)))
                case 1: apply(p.handle(.frontApp(["player", "browser", nil].randomElement()!)))
                default: apply(p.handle(.update(updates.randomElement()!)))
                }
                #expect(visible == (p.shown != nil))
                // A paused player that is shown always has a way to leave.
                if let shown = p.shown, !shown.isPlaying, shown.title != "Music" { #expect(running.contains(.paused)) }
            }
            apply(p.handle(.frontApp(nil)))
            apply(p.handle(.update(nil)))
            #expect(!visible)
        }
    }
}

@Suite struct NotificationSourceTests {
    @Test func readsAppleMusic() throws {
        let info: [AnyHashable: Any] = ["Player State": "Playing", "Name": "Song", "Artist": "Band", "Total Time": 180_000]
        let media = try #require(NotificationSource.parse(info, app: NotificationSource.music, previous: nil, now: now))
        #expect(media.title == "Song" && media.duration == 180 && media.isPlaying)
        // Paused 20 seconds later: Apple Music sends no position, so it is carried on.
        var paused = info
        paused["Player State"] = "Paused"
        let later = NotificationSource.parse(paused, app: NotificationSource.music, previous: media, now: now + 20)
        #expect(later?.position.elapsed == 20 && later?.isPlaying == false)
    }

    @Test func readsSpotify() {
        let info: [AnyHashable: Any] = ["Player State": "Playing", "Name": "S", "Duration": 200_000, "Playback Position": 42.5]
        #expect(NotificationSource.parse(info, app: NotificationSource.spotify, previous: nil, now: now)?.position.elapsed == 42.5)
    }

    @Test func stoppedMeansNothing() {
        #expect(NotificationSource.parse(["Player State": "Stopped", "Name": "S"], app: "x", previous: nil, now: now) == nil)
        #expect(NotificationSource.parse([:], app: "x", previous: nil, now: now) == nil)
    }

    @Test func scriptsNameThePlayer() {
        #expect(NotificationSource.script(for: .seek(12.7), app: NotificationSource.spotify) == "tell application id \"com.spotify.client\" to set player position to 12")
        #expect(NotificationSource.script(for: .repeatMode(.one), app: NotificationSource.music)?.hasSuffix("set song repeat to one") == true)
    }
}

@Suite struct HelperSourceTests {
    @Test(.timeLimit(.minutes(1))) func givesUpOnABrokenHelper() async {
        let source = HelperSource(library: URL(filePath: "/nonexistent.dylib"), failureLimit: 3, retryDelay: .milliseconds(10))
        await source.start()
        // The stream ending is what lets the caller switch to the fallback.
        for await update in source.updates { #expect(update == nil) }
        await source.stop()
    }

    @Test func positionStopsAtTheEnd() {
        let position = PlaybackPosition(elapsed: 190, date: now, rate: 1)
        #expect(position.elapsed(at: now + 60, duration: 200) == 200)
        #expect(position.elapsed(at: now - 500, duration: 200) == 0)
    }

    @Test func repeatGoesRound() {
        #expect(RepeatMode.off.next == .all && RepeatMode.all.next == .one && RepeatMode.one.next == .off)
    }
}

@Suite struct FallbackScriptTests {
    @Test func runsScriptsWithoutWaiting() throws {
        let start = ContinuousClock.now
        let process = try #require(NotificationSource.run("delay 0.5"))
        #expect(ContinuousClock.now - start < .milliseconds(400))
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
