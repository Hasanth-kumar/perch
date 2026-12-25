import Foundation
import IslandCore

public struct MediaSettings: Equatable, Sendable {
    /// Only show this app, or any app when nil.
    public var onlyApp: String?
    /// How long a paused player stays. Nil keeps it until it ends.
    public var pausedTimeout: Duration? = .seconds(30)
    public var peeksOnTrackChange = true
    public var tidiesTitles = true
    /// Hide while the player itself is the front app.
    public var hidesWhenPlayerIsFront = false

    public init() {}
}

public enum MediaPolicyEvent: Equatable, Sendable {
    case update(NowPlaying?)
    case frontApp(String?)
    case settings(MediaSettings)
    case timerFired(MediaTimer)
}

public enum MediaTimer: Hashable, Sendable { case paused, artwork }

public enum MediaPolicyOutput: Equatable, Sendable {
    case show(NowPlaying)
    case hide
    case peek
    case startTimer(MediaTimer, Duration)
    case cancelTimer(MediaTimer)
}

/// Decides whether and what the island shows about media. Pure, like `IslandMachine`.
public struct MediaPolicy: Sendable {
    public private(set) var settings: MediaSettings
    /// What is on the island now.
    public private(set) var shown: NowPlaying?

    private var latest: NowPlaying?
    private var frontApp: String?
    /// The user has not touched it since it was paused, so it left the island.
    private var timedOut = false
    private var pausedTimerRuns = false
    private var artworkTimerRuns = false
    private var lastIdentity: String?

    /// Apps that report media the user did not choose to listen to.
    private static let unsuitable: Set<String> = [
        "com.apple.MobileSMS", "com.apple.FaceTime", "com.apple.finder", "com.apple.quicklook.QuickLookUIService",
        "com.apple.Preview", "com.apple.Photos", "com.apple.systempreferences",
    ]
    private static let shortestClip: TimeInterval = 10
    private static let artworkPatience = Duration.milliseconds(400)

    public init(settings: MediaSettings = MediaSettings()) {
        self.settings = settings
    }

    public mutating func handle(_ event: MediaPolicyEvent) -> [MediaPolicyOutput] {
        var out: [MediaPolicyOutput] = []
        switch event {
        case .update(let update):
            receive(update, &out)
        case .frontApp(let app):
            frontApp = app
            refresh(&out)
        case .settings(let new):
            settings = new
            refresh(&out)
        case .timerFired(.paused):
            pausedTimerRuns = false
            if let latest, !latest.isPlaying {
                timedOut = true
                refresh(&out)
            }
        case .timerFired(.artwork):
            artworkTimerRuns = false
            refresh(&out)
        }
        return out
    }

    private func isSuitable(_ media: NowPlaying) -> Bool {
        if let only = settings.onlyApp { return media.app == only }
        if Self.unsuitable.contains(media.app) { return false }
        // Interface sounds and message previews. Live streams have no length.
        if let duration = media.duration, duration < Self.shortestClip { return false }
        return true
    }

    private mutating func receive(_ update: NowPlaying?, _ out: inout [MediaPolicyOutput]) {
        guard let update else {
            latest = nil
            timedOut = false
            refresh(&out)
            return
        }
        guard isSuitable(update) else {
            // A message preview should not push music away. It only takes over from nothing.
            if latest?.isPlaying != true { latest = nil }
            refresh(&out)
            return
        }
        let isNew = update.identity != latest?.identity
        // Something already paused when first seen is not news.
        if update.isPlaying { timedOut = false } else if latest == nil || (isNew && timedOut) { timedOut = true }

        if update.artwork == nil, !artworkTimerRuns, isNew || latest?.artwork != nil {
            // The picture usually follows a moment later. Keep the old one until then.
            artworkTimerRuns = true
            out.append(.startTimer(.artwork, Self.artworkPatience))
        }
        latest = update
        refresh(&out)
    }

    private mutating func refresh(_ out: inout [MediaPolicyOutput]) {
        updatePausedTimer(&out)
        guard var media = latest, isSuitable(media), !timedOut,
              !(settings.hidesWhenPlayerIsFront && media.app == frontApp) else {
            if shown != nil {
                shown = nil
                out.append(.hide)
            }
            if latest == nil { lastIdentity = nil }
            return
        }
        if media.artwork != nil, artworkTimerRuns {
            artworkTimerRuns = false
            out.append(.cancelTimer(.artwork))
        } else if media.artwork == nil, artworkTimerRuns {
            media.artwork = shown?.artwork
        }
        let identity = media.identity
        if settings.tidiesTitles { media.title = TitleCleaner.clean(media.title) }
        if media != shown {
            shown = media
            out.append(.show(media))
        }
        if let lastIdentity, lastIdentity != identity, media.isPlaying, settings.peeksOnTrackChange { out.append(.peek) }
        lastIdentity = identity
    }

    private mutating func updatePausedTimer(_ out: inout [MediaPolicyOutput]) {
        let shouldRun = latest.map { !$0.isPlaying } == true && !timedOut && settings.pausedTimeout != nil
        guard shouldRun != pausedTimerRuns else { return }
        pausedTimerRuns = shouldRun
        if shouldRun, let timeout = settings.pausedTimeout {
            out.append(.startTimer(.paused, timeout))
        } else {
            out.append(.cancelTimer(.paused))
        }
    }
}
