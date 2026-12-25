import AppCore
import AppKit
import DisplayManager
import IslandCore
import IslandUI
import IslandWindow
import NotchGeometry
import Preferences

// Exercises the real window on the real screen and prints one line per check.
// Usage: IslandChecks [--snapshots <folder>] [--frames] [--full-screen] [--mission-control]
//        IslandChecks --frames-only        only times opening and closing
//        IslandChecks --media              tests media with a silent player
//        IslandChecks --system             tests volume, brightness and power with tiny changes
//        IslandChecks --lock-rehearsal     tests the Lock Screen widgets on the desktop
//        IslandChecks --gallery <folder>   draws every state, measures text contrast and exits

final class Checks {
    /// Stands in for the pointer, so results do not depend on where the mouse is.
    static var pointer = CGPoint(x: -9999, y: -9999)
    private(set) var failures = 0
    private(set) var wasSkipped = false
    private let arguments = CommandLine.arguments

    func expect(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
        if !condition { failures += 1 }
        print(condition ? "PASS" : "FAIL", name, condition ? "" : "- " + detail())
    }

    func run() async {
        if arguments.contains("--media") {
            wasSkipped = await !MediaChecks(expect: { self.expect($0, $1, $2) }).run()
            return
        }
        if arguments.contains("--lock-rehearsal") {
            return await LockRehearsal(expect: { self.expect($0, $1, $2) }).run()
        }
        if arguments.contains("--system") {
            return await SystemChecks(expect: { self.expect($0, $1, $2) }).run()
        }
        if AppCoordinator.isScreenLocked {
            print("The screen is locked, so the island cannot open. Unlock it and try again.")
            wasSkipped = true
            return
        }
        // Settings in memory, so the user's own are neither read nor changed.
        let coordinator = AppCoordinator(store: PreferencesStore(defaults: MemoryDefaults()), pointerLocation: { Self.pointer })
        coordinator.start()
        guard let (id, island) = coordinator.controllers.first,
              let display = coordinator.displayManager.displays.first(where: { $0.id == id }) else {
            return expect(false, "an island appears")
        }
        await pause(0.3)
        if arguments.contains("--frames-only") {
            coordinator.showsOverFullScreen = true
            await frames(island)
            coordinator.stop()
            return
        }
        geometry(island, display)
        await transitions(island)
        await scrolling(island)
        // These need the island in view even if a full-screen app is in front.
        coordinator.showsOverFullScreen = true
        await updatesDuringAnimation(island)
        await followsFingers(island)
        await calendar(island)
        await movement(island)
        coordinator.showsOverFullScreen = false
        await pill()
        await stress(island)
        await options()
        if let folder = value(after: "--snapshots") { await snapshots(island, URL(filePath: folder)) }
        if arguments.contains("--frames") { await frames(island) }
        if arguments.contains("--full-screen") { await fullScreen(coordinator, id) }
        if arguments.contains("--mission-control") { await missionControl(island) }
        if AppCoordinator.isScreenLocked { print("The screen was locked during the run, so failures above mean nothing.") }
        coordinator.stop()
        await pause(0.1)
        expect(!island.panel.isVisible, "stopping removes the window")
    }

    // MARK: - Checks

    private func geometry(_ island: IslandController, _ display: DisplaySnapshot) {
        let panel = island.panel, screen = display.metrics.frame, notch = island.layout.housing.rect
        print("     housing", island.layout.housing.kind, notch, "panel", panel.frame, "full-screen app in front:", display.isFullScreen)
        expect(panel.frame.maxY == screen.maxY || island.layout.housing.kind == .pill, "touches the top of the screen")
        expect(panel.frame.midX == notch.midX, "is centred on the notch")
        expect(panel.frame.contains(notch) && panel.frame.width - notch.width <= 1, "covers the notch and no more", "\(panel.frame)")
        expect(panel.level.rawValue > NSWindow.Level.mainMenu.rawValue, "sits above the menu bar")
        expect(!panel.canBecomeKey, "cannot take keyboard focus")
        expect(owns(island, CGPoint(x: notch.midX, y: notch.midY)), "receives clicks on the notch")
        expect(!owns(island, CGPoint(x: notch.minX - 3, y: notch.midY)), "lets clicks through left of the notch")
        expect(!owns(island, CGPoint(x: notch.maxX + 3, y: notch.midY)), "lets clicks through right of the notch")
        expect(!owns(island, CGPoint(x: notch.midX, y: notch.minY - 10)), "lets clicks through below the notch")
    }

    private func transitions(_ island: IslandController) async {
        let notch = island.layout.housing.rect
        let resting = island.panel.frame
        let below = CGPoint(x: notch.midX, y: notch.minY - 40)

        Self.pointer = CGPoint(x: notch.midX, y: notch.midY)
        click(island, Self.pointer)
        expect(island.machine.presentation == .expanded, "a click expands")
        await pause(1.2)
        let expected = island.layout.panelFrame(for: island.layout.shape(for: IslandDesign.extent(for: .expanded, ContentTraits())))
        expect(island.panel.frame == expected, "expanded window fits its content", "\(island.panel.frame) not \(expected)")
        expect(owns(island, below), "receives clicks when expanded")
        expect(!owns(island, CGPoint(x: expected.minX - 5, y: notch.midY)), "lets clicks through beside the expanded island")
        expect(!owns(island, CGPoint(x: expected.midX, y: expected.minY - 5)), "lets clicks through under the expanded island")
        expect(island.machine.presentation == .expanded, "stays open while the pointer is inside")

        // People throw the pointer at the top edge, so that has to count as inside.
        Self.pointer = CGPoint(x: notch.midX, y: notch.maxY)
        island.syncPointer()
        await pause(1)
        expect(island.machine.presentation == .expanded, "stays open with the pointer at the top edge")

        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        await pause(1.6)
        expect(isResting(island), "closes after the pointer leaves", "\(island.machine.presentation)")
        expect(island.panel.frame == resting, "returns to the resting size", "\(island.panel.frame)")
        expect(!owns(island, below), "lets clicks through again")

        // Opens with the pointer nowhere near, so nothing will report it leaving.
        island.send(.clicked)
        await pause(1.6)
        expect(isResting(island) && island.panel.frame == resting, "never stays stuck open", "\(island.machine.presentation)")
    }

    /// Changes settings the way the settings window does, and looks at what the island then does.
    private func options() async {
        let coordinator = AppCoordinator(store: PreferencesStore(defaults: MemoryDefaults()), pointerLocation: { Self.pointer })
        coordinator.showsOverFullScreen = true
        coordinator.start()
        defer { coordinator.stop() }
        guard let (id, island) = coordinator.controllers.first else { return expect(false, "an island for the options") }
        let resting = island.panel.frame, notch = island.layout.housing.rect
        let away = CGPoint(x: -9999, y: -9999), inside = CGPoint(x: notch.midX, y: notch.midY)

        func openAndClose() async -> Duration {
            let start = ContinuousClock.now, goal = island.layout.panelFrame(for: island.layout.shape(for: IslandDesign.extent(for: .expanded, ContentTraits())))
            Self.pointer = inside
            click(island, inside)
            while island.panel.frame != goal, ContinuousClock.now - start < .seconds(3) { try? await Task.sleep(for: .milliseconds(5)) }
            let time = ContinuousClock.now - start
            Self.pointer = away
            island.syncPointer()
            await pause(1.6)
            return time
        }

        let normal = await openAndClose()
        coordinator.updatePreferences { $0.energySaving = .always }
        let saving = await openAndClose()
        expect(saving < normal * 0.8, "saving energy shortens opening", "\(saving) against \(normal)")
        coordinator.updatePreferences { $0.energySaving = .never }

        coordinator.updatePreferences { $0.reducesMotion = true }
        Self.pointer = inside
        scroll(island, dy: 0, phase: 1)
        for _ in 0..<2 { scroll(island, dy: 6, phase: 2) }
        expect(island.shape == island.layout.shape(for: .idle), "with less motion, the island does not follow the fingers")
        scroll(island, dy: 0, phase: 4)
        coordinator.updatePreferences { $0.reducesMotion = false }

        coordinator.updatePreferences { $0.expandOnHover = false }
        island.syncPointer()
        await pause(0.6)
        expect(island.machine.presentation == .idle, "hovering does nothing once it is off", "\(island.machine.presentation)")
        Self.pointer = away
        island.syncPointer()
        coordinator.updatePreferences { $0.expandOnHover = true }
        Self.pointer = inside
        island.syncPointer()
        await pause(0.6)
        expect(island.machine.presentation == .expanded, "and opens the island again once it is on", "\(island.machine.presentation)")
        Self.pointer = away
        island.syncPointer()
        await pause(1.6)

        coordinator.updatePreferences { $0.opensOnlyWhenActive = true }
        island.send(.clicked)
        expect(island.machine.presentation == .idle, "stays shut while nothing is going on", "\(island.machine.presentation)")
        coordinator.updatePreferences { $0.opensOnlyWhenActive = false }

        coordinator.updatePreferences { $0.adjustments[id] = NotchAdjustment(width: 10, height: 4) }
        await pause(0.3)
        expect(island.panel.frame.width == resting.width + 10 && island.panel.frame.height == resting.height + 4, "the notch size can be corrected", "\(island.panel.frame)")
        coordinator.updatePreferences { $0.adjustments[id] = nil }
        await pause(0.3)
        expect(island.panel.frame == resting, "and goes back", "\(island.panel.frame)")

        // macOS reports every value as it is saved. One change must still count once, and never be undone.
        let store = MemoryDefaults()
        store.announcesChanges = true
        let live = AppCoordinator(store: PreferencesStore(defaults: store), pointerLocation: { away })
        live.start()
        live.updatePreferences { $0.showVolume = false }
        var seen: [Double] = []
        live.onPreferencesChange.append { seen.append($0.hudDuration) }
        for step in 1...5 { live.updatePreferences { $0.hudDuration = 2 + Double(step) / 10 } }
        await pause(0.1)
        expect(seen == [2.1, 2.2, 2.3, 2.4, 2.5], "each step of a slider counts once", "\(seen)")
        live.stop()

        // Something is on the island, to see that it survives the change of window.
        let song = Activity(id: ActivityID("check"), priority: .media, title: "Song", symbolName: "music.note")
        coordinator.broadcast(.activityStarted(song))
        for (hides, name) in [(true, "macOS leaves it out of recordings"), (false, "and includes it again"), (true, "and leaves it out a second time")] {
            coordinator.updatePreferences { $0.hidesFromCapture = hides }
            guard let current = coordinator.controllers[id] else { return expect(false, name) }
            await pause(0.3)
            expect(sharing(current) == (hides ? 0 : 1), name, "\(sharing(current) ?? -1)")
            expect(current.machine.selected?.id == song.id && current.panel.isVisible, "with the same content")
        }
        guard let current = coordinator.controllers[id] else { return }
        current.send(.clicked)
        await pause(0.4)
        expect(sharing(current) == 0, "and stays out while it opens", "\(sharing(current) ?? -1)")
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let own = windows.filter { $0[kCGWindowOwnerPID as String] as? Int32 == getpid() && $0[kCGWindowNumber as String] as? Int == current.panel.windowNumber }
        expect(own.count == 1 && !island.panel.isVisible, "and the old window is gone")
    }

    private func scrolling(_ island: IslandController) async {
        let notch = island.layout.housing.rect
        Self.pointer = CGPoint(x: notch.midX, y: notch.midY)
        swipe(island, dy: 12)
        expect(island.machine.presentation == .expanded, "swiping down expands")
        await pause(0.9)
        swipe(island, dy: -12)
        expect(isResting(island), "swiping up collapses", "\(island.machine.presentation)")
        await pause(0.9)
        for _ in 0..<20 { scroll(island, dy: 30, phase: 0) }
        expect(isResting(island), "a mouse wheel does nothing", "\(island.machine.presentation)")
        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        await pause(0.9)
    }

    private func updatesDuringAnimation(_ island: IslandController) async {
        let notch = island.layout.housing.rect
        let id = SampleContent.music.id
        Self.pointer = CGPoint(x: notch.midX, y: notch.midY)
        island.setMedia(SampleContent.media, for: id)
        island.send(.activityStarted(SampleContent.music))
        await pause(1.1)
        click(island, Self.pointer)
        let final = island.layout.panelFrame(for: island.layout.shape(for: IslandDesign.extent(for: .expanded, .player)))
        var later = SampleContent.media
        later.position.elapsed += 1
        island.setMedia(later, for: id)
        expect(island.panel.frame.contains(final), "progress during opening does not cut it off", "\(island.panel.frame)")
        await pause(1.1)
        expect(island.panel.frame == final, "opened player fits its content", "\(island.panel.frame) not \(final)")
        island.send(.swiped(.up))
        await pause(1.1)
    }

    /// A swipe that is started, held, taken back and let go.
    private func followsFingers(_ island: IslandController) async {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return print("SKIP following fingers: Reduce Motion is on") }
        let rest = island.shape
        let restFrame = island.panel.frame
        scroll(island, dy: 0, phase: 1)
        for _ in 0..<3 { scroll(island, dy: 11, phase: 2) }
        await pause(0.3)
        let pulled = island.shape
        expect(pulled.size.height > rest.size.height + 10, "the island follows a swipe", "\(rest.size) to \(pulled.size)")
        expect(island.machine.presentation != .expanded, "but does not open before the threshold")
        for _ in 0..<2 { scroll(island, dy: -11, phase: 2) }
        await pause(0.2)
        expect(island.shape.size.height < pulled.size.height, "it follows the fingers back")
        scroll(island, dy: 0, phase: 4)
        await pause(1.1)
        expect(island.shape == rest && island.panel.frame == restFrame, "letting go returns it exactly", "\(island.panel.frame) not \(restFrame)")

        var received: [MediaCommand] = []
        island.onCommand = { received.append($0) }
        func sideways(_ dx: Int32, _ steps: Int) {
            scroll(island, dy: 0, phase: 1)
            for _ in 0..<steps { scroll(island, dy: 0, dx: dx, phase: 2) }
        }
        sideways(-11, 3)
        expect(island.nudge < -5 && island.shape == rest, "a sideways swipe leans the content", "\(island.nudge)")
        scroll(island, dy: 0, phase: 4)
        await pause(0.6)
        expect(island.nudge == 0 && received.isEmpty, "letting go early skips nothing", "\(received)")
        sideways(-11, 6)
        scroll(island, dy: 0, phase: 4)
        expect(received == [.next], "a full swipe asks for the next track", "\(received)")
        var fixed = SampleContent.media
        fixed.canSkipTracks = false
        island.setMedia(fixed, for: SampleContent.music.id)
        sideways(-11, 3)
        expect(island.nudge == 0, "it does not lean when the player cannot skip", "\(island.nudge)")
        for _ in 0..<4 { scroll(island, dy: 0, dx: -11, phase: 2) }
        scroll(island, dy: 0, phase: 4)
        expect(received == [.next], "and asks for nothing")
        island.onCommand = nil
        await pause(0.5)

        island.send(.activityEnded(SampleContent.music.id))
        island.setMedia(nil, for: SampleContent.music.id)
        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        await pause(1)
    }

    private func calendar(_ island: IslandController) async {
        let notch = island.layout.housing.rect, resting = island.panel.frame
        let month = Activity(id: ActivityID("month"), priority: .ambient, title: "Calendar", symbolName: "calendar", panel: .calendar)
        island.setCalendar(SampleContent.calendar())
        island.send(.activityStarted(month))
        await pause(0.8)
        expect(island.panel.frame == resting, "calendar: does not widen the resting notch", "\(island.panel.frame)")
        Self.pointer = CGPoint(x: notch.midX, y: notch.midY)
        click(island, Self.pointer)
        await pause(1.1)
        let expected = island.layout.panelFrame(for: island.layout.shape(for: IslandDesign.extent(for: .expanded, ContentTraits(panel: .calendar))))
        expect(island.panel.frame == expected, "calendar: opens at its own size", "\(island.panel.frame) not \(expected)")
        // Clicking inside must reach the days, not close or move the island.
        let day = CGPoint(x: expected.minX + 90, y: expected.minY + 60)
        let plain = pixels(island)
        hover(island, day)
        await pause(0.4)
        let hovered = pixels(island)
        expect(hovered != plain, "calendar: a day lights up under the pointer")
        click(island, day)
        await pause(0.4)
        expect(pixels(island) != hovered, "calendar: clicking a day shows it")
        expect(island.machine.presentation == .expanded, "calendar: clicking a day keeps it open")

        // An event that starts while the month is open, then one in progress on its own.
        let now = Date.now
        let event = Activity(
            id: ActivityID("event"), priority: .calendar, title: "Check", symbolName: "calendar", panel: .calendar,
            countdown: now + 600, timeline: (now - 600)...(now + 600)
        )
        island.send(.activityStarted(event))
        await pause(0.3)
        expect(island.machine.presentation == .expanded, "calendar: a new event does not close it")
        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        await pause(1.4)
        expect(island.machine.presentation == .compact && island.panel.frame.height > notch.height, "calendar: an event in progress shows its line", "\(island.panel.frame)")
        island.send(.activityEnded(event.id))
        island.send(.activityEnded(month.id))
        island.setCalendar(nil)
        await pause(1)
        expect(island.panel.frame == resting, "calendar: leaves nothing behind", "\(island.panel.frame)")
    }

    /// Changes in place have to move, not jump. Measured from the length of the line that is really drawn.
    private func movement(_ island: IslandController) async {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return print("SKIP movement: Reduce Motion is on") }
        func volume(_ level: Double) { island.send(.transient(TransientEvent(key: "volume", rank: .hud, title: "Volume", symbolName: "speaker.wave.2.fill", level: level))) }
        volume(0.2)
        await pause(0.7)
        let low = lineLength(island)
        volume(0.8)
        await pause(0.05)
        let between = lineLength(island)
        await pause(0.6)
        let high = lineLength(island)
        expect(low < between && between < high, "a level glides to its new value", "\(low), \(between), \(high)")
        await pause(2.5)

        var media = SampleContent.media
        media.duration = 40
        media.position = PlaybackPosition(elapsed: 5, date: .now, rate: 1)
        let song = SampleContent.music
        island.setMedia(media, for: song.id)
        island.send(.activityStarted(song))
        Self.pointer = CGPoint(x: island.layout.housing.rect.midX, y: island.layout.housing.rect.midY)
        click(island, Self.pointer)
        await pause(1)
        var lengths: Set<Int> = []
        for _ in 0..<10 {
            lengths.insert(lineLength(island))
            await pause(0.09)
        }
        expect(lengths.count >= 7, "the line of an open song moves all the time", "\(lengths.count) lengths in a second")
        let areas = trackingAreas(island.panel.contentView)
        expect(areas.contains { $0.owner !== island.panel.contentView && $0.options.contains([.activeAlways, .mouseMoved]) }, "buttons see the pointer while another app is in front", "\(areas.map(\.options.rawValue))")
        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        island.send(.activityEnded(song.id))
        island.setMedia(nil, for: song.id)
        await pause(1)
    }

    /// The pill, in the middle of this screen because no display without a notch is attached.
    private func pill() async {
        guard let screen = NSScreen.main?.frame else { return }
        let rect = CGRect(x: screen.midX - 60, y: screen.midY, width: 120, height: 20)
        var rules = IslandRules()
        rules.canExpandWhileHidden = false
        let island = IslandController(housing: Housing(kind: .pill, rect: rect), rules: rules, pointerLocation: { Self.pointer })
        island.setHidesInMissionControl(true)
        island.show()
        await pause(0.4)
        expect(island.panel.frame == rect, "pill: window fits it exactly", "\(island.panel.frame)")
        expect(owns(island, CGPoint(x: rect.midX, y: rect.midY)), "pill: receives clicks")
        expect(!owns(island, CGPoint(x: rect.midX, y: rect.maxY + 3)), "pill: lets clicks through above it")
        Self.pointer = CGPoint(x: rect.midX, y: rect.midY)
        click(island, Self.pointer)
        await pause(1.1)
        expect(island.machine.presentation == .expanded, "pill: opens")
        expect(island.panel.frame.midX == rect.midX && island.panel.frame.maxY == rect.maxY, "pill: grows down from its place")
        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        await pause(1.4)
        expect(island.panel.frame == rect, "pill: closes again")
        island.send(.setHidden(true))
        await pause(0.8)
        expect(!owns(island, CGPoint(x: rect.midX, y: rect.midY)), "pill: lets clicks through while hidden")
        island.close()
        var style = IslandStyle()
        style.hidesWhenIdle = true
        let shy = IslandController(housing: Housing(kind: .pill, rect: rect), rules: rules, pointerLocation: { Self.pointer })
        shy.update(style: style)
        shy.show()
        await pause(0.8)
        expect(!owns(shy, CGPoint(x: rect.midX, y: rect.midY)), "pill: can hide while idle")
        shy.close()
    }

    private func stress(_ island: IslandController) async {
        let resting = island.panel.frame
        let music = Activity(id: ActivityID("check"), priority: .media, title: "Check", symbolName: "music.note")
        let hud = TransientEvent(key: "v", rank: .hud, title: "50%", symbolName: "speaker.wave.2", duration: .milliseconds(200))
        let events: [IslandEvent] = [
            .clicked, .swiped(.down), .swiped(.up), .pointerEntered, .pointerExited, .activityStarted(music),
            .activityEnded(music.id), .transient(hud), .setHidden(true), .setHidden(false), .setLocked(true), .setLocked(false),
        ]
        for _ in 0..<400 {
            island.send(events.randomElement()!)
            if Int.random(in: 0..<6) == 0 { await pause(0.01) }
        }
        for event in [IslandEvent.setHidden(false), .setLocked(false), .activityEnded(music.id), .pointerExited] { island.send(event) }
        await pause(3)
        // Hidden is right if a full-screen app is in front, because the coordinator says so again.
        expect(isResting(island), "settles after 400 rapid events", "\(island.machine.presentation)")
        expect(island.panel.frame == resting, "window settles too", "\(island.panel.frame)")
    }

    /// Opens and closes the player and the calendar while timing the display's own refresh callback. This
    /// shows whether the app keeps up on its side. It does not see the window server, which needs Instruments.
    private func frames(_ island: IslandController) async {
        let song = SampleContent.music
        island.setMedia(SampleContent.media, for: song.id)
        await frames(island, "player", song)
        island.setMedia(nil, for: song.id)
        island.setCalendar(SampleContent.calendar())
        await frames(island, "calendar", Activity(id: ActivityID("month"), priority: .ambient, title: "Calendar", symbolName: "calendar", panel: .calendar))
        island.setCalendar(nil)
        await pause(1)
    }

    private func frames(_ island: IslandController, _ name: String, _ activity: Activity) async {
        guard let view = island.panel.contentView else { return }
        island.send(.activityStarted(activity))
        await pause(1)
        let timer = FrameTimer()
        let link = view.displayLink(target: timer, selector: #selector(FrameTimer.tick(_:)))
        link.add(to: .main, forMode: .common)
        await pause(0.3)
        timer.reset()
        for _ in 0..<10 {
            Self.pointer = CGPoint(x: island.layout.housing.rect.midX, y: island.layout.housing.rect.midY)
            island.syncPointer()
            timer.phase = "opening"
            timer.measure { island.send(.clicked) }
            await pause(0.55)
            Self.pointer = CGPoint(x: -9999, y: -9999)
            timer.phase = "closing"
            timer.measure { island.send(.swiped(.up)) }
            await pause(0.55)
        }
        link.invalidate()
        let late = timer.frames.filter { $0.interval > timer.refresh * 1.5 }
        let share = Double(late.count) / Double(max(timer.frames.count, 1)) * 100
        let slowest = timer.frames.map(\.interval).max() ?? 0
        print(String(format: "     %@: %d frames at %.0f Hz, %d late (%.1f%%), slowest %.1f ms", name, timer.frames.count, 1 / timer.refresh, late.count, share, slowest * 1000))
        for frame in late.prefix(24) { print(String(format: "       %@ %.0f ms in: %.1f ms", frame.phase, frame.since * 1000, frame.interval * 1000)) }
        for phase in ["opening", "closing"] {
            let costs = timer.costs.filter { $0.phase == phase }.map { $0.seconds * 1000 }
            print("       \(phase) itself takes", costs.map { String(format: "%.1f", $0) }.joined(separator: " "), "ms")
        }
        expect(timer.frames.count > 500 && share < 2, "the app keeps up while opening and closing the \(name)")
        island.syncPointer()
        island.send(.activityEnded(activity.id))
        await pause(1)
    }

    private func fullScreen(_ coordinator: AppCoordinator, _ id: String) async {
        expect(coordinator.displayManager.canDetectFullScreen, "full-screen detection is available")
        let island = coordinator.controllers[id]!
        NSApp.setActivationPolicy(.regular)
        let window = NSWindow(
            contentRect: CGRect(x: 200, y: 200, width: 500, height: 300),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        window.title = "Perch full-screen check"
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .fullScreenPrimary
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        await pause(0.8)
        window.zoom(nil)
        await pause(0.6)
        print("     zoomed frame     ", window.frame)
        expect(!island.machine.isHidden, "a zoomed window does not hide the island")
        window.toggleFullScreen(nil)
        await pause(2.5)
        print("     full-screen frame", window.frame, "entered:", window.styleMask.contains(.fullScreen))
        expect(window.styleMask.contains(.fullScreen), "the test window entered full screen")
        expect(island.machine.isHidden, "a full-screen app hides the island")
        window.toggleFullScreen(nil)
        await pause(2.5)
        expect(!island.machine.isHidden, "leaving full screen brings it back")
        expect(island.panel.isVisible && island.panel.isOnActiveSpace, "it is on the current Space")
        window.close()
        NSApp.setActivationPolicy(.accessory)
        await pause(0.5)
    }

    private func missionControl(_ island: IslandController) async {
        for hides in [true, false] {
            island.setHidesInMissionControl(hides)
            await pause(0.4)
            let before = windowInfo(island)
            await toggleMissionControl()
            let during = windowInfo(island)
            await toggleMissionControl()
            let after = windowInfo(island)
            print("     \(hides ? "transient " : "stationary") before \(before) | during \(during) | after \(after)")
        }
        island.setHidesInMissionControl(true)
    }

    private func snapshots(_ island: IslandController, _ folder: URL) async {
        let music = Activity(id: ActivityID("s1"), priority: .media, title: "Sample activity", symbolName: "music.note")
        let meeting = Activity(id: ActivityID("s2"), priority: .calendar, title: "Second activity", symbolName: "calendar")
        island.send(.activityStarted(music))
        island.send(.activityStarted(meeting))
        await pause(0.9)
        save(island, folder, "compact")
        island.send(.transient(TransientEvent(key: "p", rank: .notification, title: "Charging", symbolName: "bolt.fill", duration: .seconds(3))))
        await pause(0.9)
        save(island, folder, "transient")
        await pause(3)
        Self.pointer = CGPoint(x: island.layout.housing.rect.midX, y: island.layout.housing.rect.midY)
        island.syncPointer()
        island.send(.clicked)
        await pause(1.1)
        save(island, folder, "expanded")
        Self.pointer = CGPoint(x: -9999, y: -9999)
        island.syncPointer()
        island.send(.activityEnded(music.id))
        island.send(.activityEnded(meeting.id))
        await pause(1.5)
    }

    // MARK: - Helpers

    /// At rest the island is idle, or hidden if a full-screen app was already in front.
    private func isResting(_ island: IslandController) -> Bool {
        island.machine.presentation == (island.machine.isHidden ? .hidden : .idle)
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func value(after flag: String) -> String? {
        arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }

    /// Asks the window server which window a click at this point would reach.
    private func owns(_ island: IslandController, _ point: CGPoint) -> Bool {
        NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == island.panel.windowNumber
    }

    private func click(_ island: IslandController, _ point: CGPoint) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: island.panel.convertPoint(fromScreen: point), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: island.panel.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )
            if let event { island.panel.sendEvent(event) }
        }
    }

    /// Tells the views the pointer came in and moved, without touching the real one.
    private func hover(_ island: IslandController, _ point: CGPoint) {
        guard let view = island.panel.contentView?.subviews.first, let area = view.trackingAreas.first else { return }
        let place = island.panel.convertPoint(fromScreen: point), now = ProcessInfo.processInfo.systemUptime, window = island.panel.windowNumber
        // SwiftUI ignores movement until the pointer has entered.
        let entered = NSEvent.enterExitEvent(
            with: .mouseEntered, location: place, modifierFlags: [], timestamp: now, windowNumber: window, context: nil,
            eventNumber: 0, trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil
        )
        let moved = NSEvent.mouseEvent(
            with: .mouseMoved, location: place, modifierFlags: [], timestamp: now, windowNumber: window, context: nil,
            eventNumber: 0, clickCount: 0, pressure: 0
        )
        if let entered, let moved {
            view.mouseEntered(with: entered)
            view.mouseMoved(with: moved)
        }
    }

    private func trackingAreas(_ view: NSView?) -> [NSTrackingArea] {
        guard let view else { return [] }
        return view.trackingAreas + view.subviews.flatMap { trackingAreas($0) }
    }

    private func drawing(_ island: IslandController) -> NSBitmapImageRep? {
        guard let view = island.panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        if let data = rep.bitmapData { memset(data, 0, rep.bytesPerRow * rep.pixelsHigh) }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    private func pixels(_ island: IslandController) -> Data? {
        drawing(island).flatMap { rep in rep.bitmapData.map { Data(bytes: $0, count: rep.bytesPerRow * rep.pixelsHigh) } }
    }

    /// Lit pixels in the lowest points of the island, where only the line is.
    private func lineLength(_ island: IslandController) -> Int {
        guard let rep = drawing(island) else { return 0 }
        let scale = CGFloat(rep.pixelsHigh) / rep.size.height, bottom = Int(island.shape.size.height * scale)
        var lit = 0
        for y in (bottom - Int(9 * scale))..<min(bottom, rep.pixelsHigh) {
            for x in 0..<rep.pixelsWide where (rep.colorAt(x: x, y: y)?.brightnessComponent ?? 0) > 0.5 { lit += 1 }
        }
        return lit
    }

    /// `dy` is finger movement, positive downwards. Phases: 1 began, 2 changed, 4 ended.
    private func scroll(_ island: IslandController, dy: Int32, dx: Int32 = 0, phase: Int64) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -dy, wheel2: -dx, wheel3: 0
        ) else { return }
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        if let converted = NSEvent(cgEvent: event) { island.panel.contentView?.scrollWheel(with: converted) }
    }

    private func swipe(_ island: IslandController, dy: Int32) {
        scroll(island, dy: 0, phase: 1)
        for _ in 0..<6 { scroll(island, dy: dy, phase: 2) }
        scroll(island, dy: 0, phase: 4)
    }

    private func toggleMissionControl() async {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/open")
        process.arguments = ["-a", "Mission Control"]
        try? process.run()
        await pause(1.8)
    }

    /// What the window server says: 0 is left out of captures, 1 is included.
    private func sharing(_ island: IslandController) -> Int? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(island.panel.windowNumber)) as? [[String: Any]]
        return list?.first?[kCGWindowSharingState as String] as? Int
    }

    private func windowInfo(_ island: IslandController) -> String {
        let id = CGWindowID(island.panel.windowNumber)
        guard let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first else { return "gone" }
        let onScreen = info[kCGWindowIsOnscreen as String] as? Bool ?? false
        let bounds = (info[kCGWindowBounds as String] as? [String: Double]).map { "\(Int($0["X"] ?? 0)),\(Int($0["Y"] ?? 0)) \(Int($0["Width"] ?? 0))x\(Int($0["Height"] ?? 0))" }
        return "onscreen=\(onScreen) alpha=\(info[kCGWindowAlpha as String] ?? "?") \(bounds ?? "?")"
    }

    /// Draws our own view into an image. It does not capture the screen, so it needs no permission.
    private func save(_ island: IslandController, _ folder: URL, _ name: String) {
        guard let view = island.panel.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return expect(false, "snapshot \(name)") }
        // A new bitmap starts out white. Clear it, or the corners look filled when they are not.
        if let data = rep.bitmapData { memset(data, 0, rep.bytesPerRow * rep.pixelsHigh) }
        view.cacheDisplay(in: view.bounds, to: rep)
        let corner = rep.colorAt(x: 1, y: rep.pixelsHigh - 2)?.alphaComponent ?? 1
        let middle = rep.colorAt(x: rep.pixelsWide / 2, y: 4)
        expect(corner == 0, "\(name): transparent outside the rounded corner", "alpha \(corner)")
        expect(middle?.alphaComponent == 1 && (middle?.brightnessComponent ?? 1) < 0.01, "\(name): solid black over the notch")
        let image = NSImage(size: view.bounds.insetBy(dx: -30, dy: -15).size, flipped: false) { area in
            NSColor(white: 0.75, alpha: 1).setFill()
            area.fill()
            rep.draw(
                in: CGRect(x: 30, y: area.height - view.bounds.height, width: view.bounds.width, height: view.bounds.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil
            )
            return true
        }
        guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: folder.appending(path: name + ".png"))
    }
}

final class FrameTimer: NSObject {
    /// `since` counts from the start of the phase.
    private(set) var frames: [(interval: Double, phase: String, since: Double)] = []
    private(set) var costs: [(phase: String, seconds: Double)] = []
    private(set) var refresh = 1.0 / 60
    var phase = "" { didSet { began = CACurrentMediaTime() } }
    private var began: CFTimeInterval = 0
    private var last: CFTimeInterval?

    func reset() {
        frames = []
        costs = []
        last = nil
    }

    /// Times work that has to finish before the next frame.
    func measure(_ work: () -> Void) {
        let start = CACurrentMediaTime()
        work()
        costs.append((phase, CACurrentMediaTime() - start))
    }

    @objc func tick(_ link: CADisplayLink) {
        refresh = link.duration
        let now = CACurrentMediaTime()
        if let last { frames.append((now - last, phase, now - began)) }
        last = now
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
setvbuf(stdout, nil, _IOLBF, 0)
if let index = CommandLine.arguments.firstIndex(of: "--gallery"), CommandLine.arguments.count > index + 1 {
    LockRehearsal.savePicture(to: URL(filePath: CommandLine.arguments[index + 1]))
    Gallery.save(to: URL(filePath: CommandLine.arguments[index + 1]))
    exit(ContrastCheck.run() == 0 ? 0 : 1)
}
if let index = CommandLine.arguments.firstIndex(of: "--lock-child"), CommandLine.arguments.count > index + 2 {
    LockRehearsal.child(CommandLine.arguments[index + 1], marker: URL(filePath: CommandLine.arguments[index + 2]))
    app.run()
}
if let index = CommandLine.arguments.firstIndex(of: "--settings-pictures"), CommandLine.arguments.count > index + 1 {
    Task {
        await SettingsPictures.save(to: URL(filePath: CommandLine.arguments[index + 1]))
        exit(0)
    }
    app.run()
}
Task {
    let checks = Checks()
    await checks.run()
    print(checks.wasSkipped ? "SKIPPED" : checks.failures == 0 ? "ALL CHECKS PASSED" : "\(checks.failures) FAILED")
    exit(checks.failures == 0 ? 0 : 1)
}
app.run()
