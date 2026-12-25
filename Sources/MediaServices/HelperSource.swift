import Foundation
import IslandCore
import OSLog

/// Reads every player on the Mac through the helper inside `/usr/bin/perl`.
///
/// The helper is restarted if it dies. If it keeps dying, the stream ends, and the caller
/// can fall back to another source.
public actor HelperSource: NowPlayingSource {
    public nonisolated let updates: AsyncStream<NowPlaying?>

    private let output: AsyncStream<NowPlaying?>.Continuation
    private let library: URL
    private let log = Logger(subsystem: "local.perch", category: "media")
    private var process: Process?
    private var input: FileHandle?
    private var reading: Task<Void, Never>?
    private var isRunning = false
    private var failures = 0
    private let failureLimit: Int
    private let retryDelay: Duration

    private static let loader = """
    use DynaLoader;
    my $library = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
    my $symbol = DynaLoader::dl_find_symbol($library, "perch_now_playing") or die "missing symbol";
    DynaLoader::dl_install_xsub("main::run", $symbol);
    main::run();
    """

    public init(library: URL, failureLimit: Int = 5, retryDelay: Duration = .seconds(1)) {
        self.library = library
        self.failureLimit = failureLimit
        self.retryDelay = retryDelay
        (updates, output) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    }

    /// The helper's process, for tests and diagnostics.
    public var processIdentifier: Int32? { process?.processIdentifier }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        failures = 0
        launch()
    }

    public func stop() {
        isRunning = false
        reading?.cancel()
        reading = nil
        // Closing its input asks the helper to leave. It also leaves this way if Perch crashes.
        try? input?.close()
        input = nil
        process?.terminate()
        process = nil
        output.yield(nil)
    }

    public func send(_ command: SourceCommand) {
        let line = switch command {
        case .togglePlayPause: "toggle"
        case .next: "next"
        case .previous: "previous"
        case .seek(let time): "seek \(time)"
        case .shuffle(let on): "shuffle \(on ? 3 : 1)"
        case .repeatMode(let mode): "repeat \(mode.rawValue)"
        }
        do {
            try input?.write(contentsOf: Data((line + "\n").utf8))
        } catch {
            log.error("Could not send a command: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func launch() {
        let process = Process(), toHelper = Pipe(), fromHelper = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/perl")
        process.arguments = ["-e", Self.loader, library.path(percentEncoded: false)]
        process.standardInput = toHelper
        process.standardOutput = fromHelper
        process.standardError = FileHandle.nullDevice
        // A closed pipe must be an error, not a signal that ends the app.
        _ = fcntl(toHelper.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        let started = ContinuousClock.now
        let (chunks, feed) = AsyncStream<Data>.makeStream()
        fromHelper.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                feed.finish()
            } else {
                feed.yield(data)
            }
        }
        do {
            try process.run()
        } catch {
            log.error("Could not start the helper: \(error.localizedDescription, privacy: .public)")
            fromHelper.fileHandleForReading.readabilityHandler = nil
            feed.finish()
        }
        self.process = process
        input = toHelper.fileHandleForWriting

        reading = Task { [weak self, output, log] in
            var buffer = LineBuffer()
            let artworks = ArtworkMemory()
            let decoder = JSONDecoder()
            for await chunk in chunks {
                for line in buffer.append(chunk) {
                    guard let message = try? decoder.decode(HelperMessage.self, from: line) else {
                        log.error("Ignored a damaged line of \(line.count) bytes")
                        continue
                    }
                    if let error = message.error { log.error("Helper: \(error, privacy: .public)") }
                    output.yield(message.nowPlaying(artworks: artworks, now: .now))
                }
            }
            guard !Task.isCancelled else { return }
            await self?.helperEnded(after: ContinuousClock.now - started)
        }
    }

    private func helperEnded(after lifetime: Duration) async {
        guard isRunning else { return }
        output.yield(nil)
        // A helper that ran for a while and then died is not broken, so start counting again.
        failures = lifetime > .seconds(30) ? 1 : failures + 1
        log.error("The helper ended after \(lifetime.description, privacy: .public), failure \(self.failures)")
        guard failures < failureLimit else {
            isRunning = false
            output.finish()
            return
        }
        try? await Task.sleep(for: retryDelay * (1 << (failures - 1)))
        if isRunning { launch() }
    }
}
