import AppKit
import ArtworkColor
import IslandCore
import IslandUI
import MediaServices
import Preferences
import SwiftUI

/// Puts what is playing on the island, and sends the island's buttons back to the player.
///
/// While media is turned off, nothing runs: no helper process, no observers and no timers.
public final class MediaController {
    public static let activityID = ActivityID("media")

    /// What the island shows, for the menu.
    public private(set) var current: NowPlaying?
    public private(set) var isUsingFallback = false

    private let coordinator: AppCoordinator
    private let makeSource: () -> (any NowPlayingSource)?
    private var policy = MediaPolicy()
    private var source: (any NowPlayingSource)?
    private var listening: Task<Void, Never>?
    private var timers: [MediaTimer: Task<Void, Never>] = [:]
    private var frontAppObserver: NSObjectProtocol?
    private var picture: (key: String, image: Image, tint: Color)?
    private var loading: Task<Void, Never>?
    /// What the play button was just asked for, until the player says the same or time runs out.
    private var expectsPlaying: Bool?
    private var expectation: Task<Void, Never>?
    private static let playerPatience = Duration.milliseconds(1500)

    /// `makeSource` is called each time media is turned on. It can be replaced in tests.
    public init(coordinator: AppCoordinator, makeSource: (() -> (any NowPlayingSource)?)? = nil) {
        self.coordinator = coordinator
        self.makeSource = makeSource ?? { Self.helperLibrary.map { HelperSource(library: $0) } }
        coordinator.onCommand = { [weak self] in self?.perform($0) }
        coordinator.onPreferencesChange.append { [weak self] in self?.apply($0) }
    }

    public static var helperLibrary: URL? {
        ProcessInfo.processInfo.environment["PERCH_HELPER"].map { URL(filePath: $0) }
            ?? Bundle.main.url(forResource: "NowPlayingHelper", withExtension: "dylib")
    }

    /// For checks and diagnostics.
    public var helperProcessIdentifier: Int32? {
        get async { await (source as? HelperSource)?.processIdentifier }
    }

    public func start() { apply(coordinator.preferences) }

    public func stop() {
        listening?.cancel()
        listening = nil
        loading?.cancel()
        expect(playing: nil)
        timers.values.forEach { $0.cancel() }
        timers = [:]
        if let frontAppObserver { NSWorkspace.shared.notificationCenter.removeObserver(frontAppObserver) }
        frontAppObserver = nil
        if let source { Task { await source.stop() } }
        source = nil
        handle(.update(nil))
    }

    private func apply(_ preferences: Preferences) {
        var settings = MediaSettings()
        settings.onlyApp = preferences.mediaApp
        settings.pausedTimeout = preferences.pausedTimeout > 0 ? .seconds(preferences.pausedTimeout) : nil
        settings.peeksOnTrackChange = preferences.peekOnTrackChange
        settings.tidiesTitles = preferences.tidyTitles
        settings.hidesWhenPlayerIsFront = preferences.hideWhenPlayerIsFront
        handle(.settings(settings))
        switch (preferences.showMedia, source != nil) {
        case (true, false): begin()
        case (false, true): stop()
        default: break
        }
    }

    private func begin() {
        frontAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.handle(.frontApp(app)) }
        }
        handle(.frontApp(NSWorkspace.shared.frontmostApplication?.bundleIdentifier))
        isUsingFallback = false
        listen(to: makeSource())
    }

    private func listen(to first: (any NowPlayingSource)?) {
        listening?.cancel()
        listening = Task { [weak self] in
            if let first {
                self?.source = first
                await first.start()
                for await update in first.updates { self?.handle(.update(update)) }
            }
            // The helper is missing or keeps failing, so use what the players announce themselves.
            guard !Task.isCancelled, let self else { return }
            let fallback = NotificationSource()
            source = fallback
            isUsingFallback = true
            await fallback.start()
            for await update in fallback.updates { handle(.update(update)) }
        }
    }

    // MARK: - Showing

    private func handle(_ event: MediaPolicyEvent) {
        for output in policy.handle(event) {
            switch output {
            case .show(let media): show(media)
            case .hide:
                expect(playing: nil)
                current = nil
                coordinator.broadcast(.activityEnded(Self.activityID))
                coordinator.setMedia(nil, for: Self.activityID)
            case .peek:
                coordinator.broadcast(.peek(Self.activityID))
            case .startTimer(let timer, let delay):
                timers[timer]?.cancel()
                timers[timer] = Task { [weak self] in
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                    self?.handle(.timerFired(timer))
                }
            case .cancelTimer(let timer):
                timers.removeValue(forKey: timer)?.cancel()
            }
        }
    }

    private func show(_ reported: NowPlaying) {
        var media = reported
        if let expectsPlaying {
            // News from before the press must not flip the button back for a moment.
            if media.isPlaying == expectsPlaying { expect(playing: nil) } else { media.setPlaying(expectsPlaying, at: .now) }
        }
        let isFirst = current == nil
        current = media
        load(media.artwork)
        coordinator.setMedia(content(for: media), for: Self.activityID)
        let activity = Activity(id: Self.activityID, priority: .media, title: media.title, symbolName: "music.note", panel: .player)
        coordinator.broadcast(isFirst ? .activityStarted(activity) : .activityUpdated(activity))
    }

    private func content(for media: NowPlaying) -> MediaContent {
        let hasPicture = media.artwork != nil
        var content = MediaContent(
            title: media.title, artist: media.artist,
            artwork: hasPicture ? picture?.image : nil, artworkKey: hasPicture ? picture?.key : nil,
            tint: hasPicture ? picture?.tint ?? .white : .white,
            position: media.position, duration: media.duration, isPlaying: media.isPlaying
        )
        content.isLive = media.kind == .live
        content.isExplicit = media.isExplicit
        content.skipsByInterval = media.kind == .podcast
        content.canSkipTracks = media.canSkipTracks
        content.canSeek = media.canSeek
        content.isShuffled = media.isShuffled
        content.repeatMode = media.repeatMode
        return content
    }

    /// Decodes a new picture away from the main thread. The old one stays until it is ready.
    private func load(_ artwork: ArtworkData?) {
        guard let artwork, artwork.key != picture?.key else { return }
        loading?.cancel()
        loading = Task { [weak self] in
            let result = await Self.decode(artwork.data)
            guard !Task.isCancelled, let self, let (image, tint) = result else { return }
            picture = (artwork.key, Image(decorative: image, scale: 2), Color(tint))
            if let current { coordinator.setMedia(content(for: current), for: Self.activityID) }
        }
    }

    @concurrent
    private static func decode(_ data: Data) async -> (CGImage, ArtworkTint.RGB)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return (image, ArtworkTint.tint(for: image))
    }

    // MARK: - Commands

    /// Whether the island shows something the player has not confirmed yet.
    public var isAwaitingPlayer: Bool { expectsPlaying != nil }

    private func expect(playing: Bool?) {
        expectation?.cancel()
        expectation = nil
        expectsPlaying = playing
        guard playing != nil else { return }
        expectation = Task { [weak self] in
            try? await Task.sleep(for: Self.playerPatience)
            guard !Task.isCancelled, let self else { return }
            expectsPlaying = nil
            // The player ignored it, so go back to what it says.
            if let truth = policy.shown, current != nil { show(truth) }
        }
    }

    public func perform(_ command: MediaCommand) {
        guard var media = current, let source else { return }
        let now = Date.now
        let elapsed = media.position.elapsed(at: now, duration: media.duration)
        let request: SourceCommand
        switch command {
        case .togglePlayPause:
            media.setPlaying(!media.isPlaying, at: now)
            expect(playing: media.isPlaying)
            request = .togglePlayPause
        case .next: request = .next
        case .previous: request = .previous
        case .seek(let fraction):
            guard let duration = media.duration else { return }
            request = .seek(fraction * duration)
        case .skip(let seconds):
            request = .seek(min(max(elapsed + seconds, 0), media.duration ?? .infinity))
        case .toggleShuffle:
            let on = !(media.isShuffled ?? false)
            media.isShuffled = on
            request = .shuffle(on)
        case .cycleRepeat:
            let mode = (media.repeatMode ?? .off).next
            media.repeatMode = mode
            request = .repeatMode(mode)
        case .openSource:
            openPlayer(media.app)
            return
        }
        if case .seek(let time) = request { media.position = PlaybackPosition(elapsed: time, date: now, rate: media.position.rate) }
        // Show the change at once. The player confirms it a moment later.
        current = media
        coordinator.setMedia(content(for: media), for: Self.activityID)
        Task { await source.send(request) }
    }

    private func openPlayer(_ app: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
