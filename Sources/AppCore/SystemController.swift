import AppKit
import DisplayManager
import IslandCore
import IslandUI
import OSLog
import Preferences
import PrivateBridge
import SystemServices

/// Shows volume, brightness, battery, devices and Focus on the island.
///
/// Each part runs only while its preference is on. By default macOS keeps showing its own
/// volume display too, because hiding it needs a permission that must be the user's choice.
public final class SystemController {
    private let coordinator: AppCoordinator
    private let log = Logger(subsystem: "local.perch", category: "system")

    public let audio = AudioOutput()
    private let power = PowerMonitor()
    private let accessories = AccessoryMonitor()
    /// The user has answered one of macOS's questions.
    public var onAccessChange: (() -> Void)?
    private let focus = FocusMonitor()
    private let keys = MediaKeyTap()
    private let brightness = DisplayBrightness()

    private var volumeFilter = VolumeFilter()
    private var watched: [CGDirectDisplayID] = []
    private var runaway = RunawayGuard()
    private var brightnessTarget: (display: CGDirectDisplayID, level: Double, date: Date)?
    private var brightnessRamp: Task<Void, Never>?
    private var keyRecovery: Task<Void, Never>?
    private var isAudioRunning = false
    /// Devices whose sound was played, because their battery level arrives as a second notice.
    private var announced: Set<String> = []
    private var frontAppObserver: NSObjectProtocol?

    private var preferences: Preferences { coordinator.preferences }

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        audio.onVolumeChange = { [weak self] in self?.volumeChanged($0, isOwn: $1) }
        audio.onDeviceChange = { [weak self] in self?.deviceChanged(from: $0, to: $1) }
        power.onNotice = { [weak self] in self?.show($0) }
        accessories.onConnect = { [weak self] in self?.show($0, connected: true) }
        accessories.onAccessChange = { [weak self] in self?.onAccessChange?() }
        accessories.onDisconnect = { [weak self] in self?.show($0, connected: false) }
        focus.onChange = { [weak self] in self?.focusChanged(from: $0, to: $1) }
        keys.onPress = { [weak self] in self?.press($0) ?? false }
        coordinator.onPreferencesChange.append { [weak self] _ in self?.apply() }
        coordinator.onDisplaysChange = { [weak self] _ in self?.watchBrightness() }
        coordinator.onSetVolume = { [weak self] in self?.audio.setVolume($0) }
    }

    public func start() {
        frontAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.frontAppChanged() } }
        apply()
        frontAppChanged()
    }

    public func stop() {
        if let frontAppObserver { NSWorkspace.shared.notificationCenter.removeObserver(frontAppObserver) }
        frontAppObserver = nil
        keyRecovery?.cancel()
        brightnessRamp?.cancel()
        keys.stop()
        audio.stop()
        isAudioRunning = false
        power.stop()
        accessories.stop()
        focus.stop()
        brightness?.unwatch(watched)
        watched = []
    }

    var powerState: PowerState? { power.state }

    var focusName: (name: String, symbol: String)? {
        focus.current.map { ($0.name, Self.symbol([$0.symbol, "moon.fill"])) }
    }

    // MARK: - Permissions

    public var isReplacingSystemDisplays: Bool { keys.isRunning }

    /// Tries again to start what is wanted but was not allowed before.
    public func retryPermissions() {
        if preferences.replaceSystemDisplays, !keys.isRunning, runaway.allowsHandling(at: .now) { keys.start() }
        if preferences.showFocus, focus.start() { updateFocusSymbol() }
    }

    private func updateFocusSymbol() {
        let symbol = preferences.focusReplacesWaveform ? focus.current.map { Self.symbol([$0.symbol, "moon.fill"]) } : nil
        coordinator.setFocusSymbol(symbol)
    }

    // MARK: - Preferences

    private func apply() {
        let p = preferences
        // The player needs the output device as well as the volume display.
        let needsAudio = p.showVolume || p.showOutputChanges || p.showMedia || p.replaceSystemDisplays
        if needsAudio, !isAudioRunning {
            isAudioRunning = true
            audio.start()
        } else if !needsAudio, isAudioRunning {
            isAudioRunning = false
            audio.stop()
            coordinator.setOutput(nil)
        }
        if p.showPower { power.start(lowLevels: p.lowBatteryLevels) } else { power.stop() }
        if p.showBluetooth { accessories.start() } else { accessories.stop() }
        if p.showFocus { focus.start() } else { focus.stop() }
        updateFocusSymbol()
        if p.replaceSystemDisplays { retryPermissions() } else { keys.stop() }
        watchBrightness()
    }

    private func watchBrightness() {
        guard let brightness else { return }
        let displays = coordinator.displayManager.displays.map(\.number).filter { brightness.brightness(of: $0) != nil }
        let wanted = preferences.showBrightness ? displays : []
        guard wanted != watched else { return }
        brightness.unwatch(watched)
        watched = wanted
        guard !wanted.isEmpty else { return }
        let filters = BrightnessFilterBank(Dictionary(uniqueKeysWithValues: wanted.map {
            ($0, BrightnessFilter(current: brightness.brightness(of: $0)))
        }))
        brightness.watch(wanted) { [weak self] display, value in
            let date = Date.now
            guard filters.shouldShow(value, on: display, at: date) else { return }
            Task { @MainActor in self?.brightnessChanged(display, value, at: date) }
        }
    }

    // MARK: - Volume

    private func volumeChanged(_ state: VolumeState, isOwn: Bool) {
        updateOutput()
        let isUser = volumeFilter.shouldShow(state, isBluetooth: audio.device?.connection == .bluetooth, at: .now)
        guard !isOwn else { return }
        if keys.isRunning, runaway.recordForeignChange(at: .now) { stopHandlingKeys() }
        if isUser { showVolume(state) }
    }

    private func showVolume(_ state: VolumeState) {
        guard preferences.showVolume else { return }
        coordinator.show(TransientEvent(
            key: "volume", rank: .hud, title: "Volume", symbolName: state.symbol,
            value: preferences.showPercentages ? percent(state.audible) : nil, level: state.audible,
            duration: .seconds(preferences.hudDuration)
        ))
    }

    private func deviceChanged(from old: OutputDevice?, to new: OutputDevice?) {
        volumeFilter.deviceDidChange(to: audio.volume, at: .now)
        updateOutput()
        // Bluetooth notices say the same and more, so do not show both.
        guard preferences.showOutputChanges, let old, let new, old.name != new.name || old.connection != new.connection,
              !(preferences.showBluetooth && (new.connection == .bluetooth || old.connection == .bluetooth)) else { return }
        coordinator.show(TransientEvent(
            key: "device", rank: .notification, title: new.name, symbolName: Self.symbol(new.symbols),
            value: new.isPortable ? "Connected" : "Output", showsTitle: true, duration: .seconds(preferences.noticeDuration)
        ))
        if new.isPortable { Sounds.play(.deviceConnected, preferences) }
    }

    private func updateOutput() {
        coordinator.setOutput(audio.device.map {
            OutputContent(
                name: $0.name, symbolName: Self.symbol($0.symbols),
                level: audio.volume?.audible ?? 0, canSetLevel: audio.canSetVolume
            )
        })
    }

    // MARK: - Brightness

    private func brightnessChanged(_ display: CGDirectDisplayID, _ value: Double, at date: Date) {
        // The key press already showed where this is going.
        if let target = brightnessTarget, target.display == display, date.timeIntervalSince(target.date) < 0.5 { return }
        showBrightness(value, on: display)
    }

    private func showBrightness(_ value: Double, on display: CGDirectDisplayID) {
        guard preferences.showBrightness else { return }
        coordinator.show(TransientEvent(
            key: "brightness", rank: .hud, title: "Brightness", symbolName: value < 0.5 ? "sun.min.fill" : "sun.max.fill",
            value: preferences.showPercentages ? percent(value) : nil, level: value,
            duration: .seconds(preferences.hudDuration)
        ), on: display)
    }

    // MARK: - Keys

    /// Does what a volume or brightness key does. Returns false if macOS should handle it instead.
    public func press(_ press: MediaKeyPress) -> Bool {
        guard runaway.allowsHandling(at: .now) else { return false }
        switch press.key {
        case .volumeUp, .volumeDown:
            // Without a volume to set, macOS has to deal with it.
            guard audio.canSetVolume, let volume = audio.volume else { return false }
            let up = press.key == .volumeUp
            let result = KeyStep.apply(up: up, fine: press.isFine, to: volume.audible)
            audio.setVolume(result.level)
            showVolume(VolumeState(level: result.level, isMuted: false))
            if result.isAtLimit { coordinator.bump(up: up) }
            playFeedback()
        case .mute:
            guard let volume = audio.volume, !press.isRepeat else { return audio.volume != nil }
            audio.setMuted(!volume.isMuted)
            showVolume(VolumeState(level: volume.level, isMuted: !volume.isMuted))
        case .brightnessUp, .brightnessDown:
            guard let brightness, let display = brightnessDisplay else { return false }
            let up = press.key == .brightnessUp
            // Count from where the last press was going, so fast presses all count.
            let recent = brightnessTarget.flatMap { $0.display == display && Date.now.timeIntervalSince($0.date) < 0.5 ? $0.level : nil }
            guard let level = recent ?? brightness.brightness(of: display) else { return false }
            let result = KeyStep.apply(up: up, fine: press.isFine, to: level)
            brightnessTarget = (display, result.level, .now)
            ramp(brightness, display, to: result.level)
            showBrightness(result.level, on: display)
            if result.isAtLimit { coordinator.bump(up: up) }
        }
        return true
    }

    /// The display with the pointer if its brightness can change, otherwise the first that can.
    private var brightnessDisplay: CGDirectDisplayID? {
        let pointer = NSEvent.mouseLocation
        let displays = coordinator.displayManager.displays.filter { brightness?.brightness(of: $0.number) != nil }
        return (displays.first { $0.metrics.frame.contains(pointer) } ?? displays.first { $0.isBuiltIn } ?? displays.first)?.number
    }

    /// Moves in a few quick steps, because one jump of a sixteenth is visible.
    private func ramp(_ brightness: DisplayBrightness, _ display: CGDirectDisplayID, to target: Double) {
        brightnessRamp?.cancel()
        let start = brightness.brightness(of: display) ?? target
        brightnessRamp = Task {
            for step in 1...6 {
                brightness.setBrightness(start + (target - start) * Double(step) / 6, of: display)
                try? await Task.sleep(for: .milliseconds(12))
                if Task.isCancelled { return }
            }
        }
    }

    /// macOS plays this itself when it handles the key, if the user turned it on.
    private func playFeedback() {
        guard UserDefaults.standard.integer(forKey: "com.apple.sound.beep.feedback") == 1 else { return }
        Self.feedback?.stop()
        Self.feedback?.play()
    }

    private static let feedback = NSSound(
        contentsOfFile: "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff", byReference: true
    )

    private func stopHandlingKeys() {
        log.fault("The volume is changing by itself. Perch stopped handling the volume keys.")
        keys.stop()
        keyRecovery?.cancel()
        keyRecovery = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled, let self else { return }
                if runaway.allowsHandling(at: .now) { return retryPermissions() }
            }
        }
    }

    // MARK: - Notices

    private func show(_ notice: PowerNotice) {
        func event(_ title: String, _ symbol: String, _ value: Int?, _ tone: TransientEvent.Tone, wide: Bool = false, text: String? = nil) -> TransientEvent {
            TransientEvent(
                key: "power", rank: .notification, title: title, symbolName: symbol, value: text ?? value.map { "\($0)%" },
                level: value.map { Double($0) / 100 }, tone: tone, showsTitle: wide, duration: .seconds(preferences.noticeDuration)
            )
        }
        let shown = switch notice {
        case .charging(let level): event("Charging", "bolt.fill", level, .positive)
        case .pluggedIn(let level): event("Plugged in", "powerplug.fill", level, .neutral)
        case .unplugged(let level): event("On battery", Self.batterySymbol(level), level, .neutral)
        case .low(let level): event("Low battery", Self.batterySymbol(level), level, .warning, wide: true)
        case .full: event("Fully charged", "battery.100percent.bolt", 100, .positive)
        case .lowPowerMode(let on): event("Low Power Mode", "battery.50percent", nil, on ? .warning : .neutral, wide: true, text: on ? "On" : "Off")
        }
        coordinator.show(shown)
        switch notice {
        case .charging, .pluggedIn: Sounds.play(.charging, preferences)
        case .low: Sounds.play(.lowBattery, preferences)
        default: break
        }
    }

    private func show(_ accessory: Accessory, connected: Bool) {
        if connected, announced.insert(accessory.name).inserted { Sounds.play(.deviceConnected, preferences) }
        if !connected { announced.remove(accessory.name) }
        let level = connected ? accessory.battery.lowest : nil
        coordinator.show(TransientEvent(
            key: "device", rank: .notification, title: accessory.name, symbolName: Self.symbol(accessory.symbols),
            value: level.map { "\($0)%" } ?? (connected ? "Connected" : "Disconnected"),
            level: level.map { Double($0) / 100 }, tone: level.map { $0 <= 20 } == true ? .warning : .neutral,
            showsTitle: true, duration: .seconds(preferences.noticeDuration)
        ))
    }

    private func focusChanged(from old: FocusMode?, to new: FocusMode?) {
        updateFocusSymbol()
        guard let mode = new ?? old else { return }
        coordinator.show(TransientEvent(
            key: "focus", rank: .notification, title: mode.name, symbolName: Self.symbol([mode.symbol, "moon.fill"]),
            value: new == nil ? "Off" : "On", showsTitle: true, duration: .seconds(preferences.noticeDuration)
        ))
    }

    private func frontAppChanged() {
        let url = NSWorkspace.shared.frontmostApplication?.bundleURL
        let category = url.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        coordinator.isGameInFront = Self.isGame(category)
        retryPermissions()
    }

    static func isGame(_ category: String?) -> Bool {
        category?.hasSuffix("games") == true
    }

    // MARK: - Formatting

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    static func batterySymbol(_ percent: Int) -> String {
        switch percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    /// The first symbol this version of macOS has.
    static func symbol(_ names: [String]) -> String {
        names.first { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil } ?? "speaker.wave.2.fill"
    }
}
