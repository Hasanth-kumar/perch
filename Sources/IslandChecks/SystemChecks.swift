import AppCore
import AppKit
import IslandCore
import IslandWindow
import Preferences
import PrivateBridge
import SystemServices

/// Tests the real volume, brightness and battery. Every change is tiny and is put back.
final class SystemChecks {
    private let expect: (Bool, String, String) -> Void

    init(expect: @escaping (Bool, String, String) -> Void) { self.expect = expect }

    func run() async {
        let coordinator = AppCoordinator(store: PreferencesStore(defaults: MemoryDefaults()), pointerLocation: { CGPoint(x: -9999, y: -9999) })
        coordinator.updatePreferences {
            $0.showMedia = false
            $0.hudDuration = 0.6
        }
        coordinator.showsOverFullScreen = true
        coordinator.start()
        let system = SystemController(coordinator: coordinator)
        system.start()
        defer {
            system.stop()
            coordinator.stop()
        }
        guard let island = coordinator.controllers.values.first else { return expect(false, "system: an island appears", "") }
        // Longer than the quiet time after a device appears.
        await pause(1.5)
        expect(island.machine.presentation == .idle, "system: starting up announces nothing", "\(island.machine.presentation)")

        await volume(system, island, coordinator)
        await brightness(system, island, coordinator)

        coordinator.updatePreferences { $0.showVolume = false; $0.showBrightness = false }
        if let level = system.audio.volume?.level, system.audio.canSetVolume {
            nudge(level) { system.audio.setVolume($0) }
            await pause(0.3)
            expect(island.machine.transient == nil, "system: turned off means nothing is shown", "")
            system.audio.setVolume(level)
        }
        coordinator.updatePreferences { $0.showOutputChanges = false }
        expect(system.audio.device == nil, "system: audio is not watched when nothing needs it", "")
    }

    private func volume(_ system: SystemController, _ island: IslandController, _ coordinator: AppCoordinator) async {
        let audio = system.audio
        guard let original = audio.volume, audio.canSetVolume, let device = audio.device else {
            return print("SKIP volume: this output has no volume of its own")
        }
        print("     output:", device.connection, "level", String(format: "%.4f", original.level), "muted", original.isMuted)
        // Another program changing the volume, which is what a Control Center slider looks like.
        let other = AudioOutput()
        other.start()
        nudge(original.level) { other.setVolume($0) }
        let began = ContinuousClock.now
        expect(await wait { island.machine.transient?.key == "volume" }, "system: a volume change shows", "")
        print("     shown after", (ContinuousClock.now - began).formatted(.units(allowed: [.milliseconds])))
        other.setVolume(original.level)
        expect(await wait { abs((audio.volume?.level ?? -1) - original.level) < 0.005 }, "system: the volume is back", "\(audio.volume?.level ?? -1)")
        expect(await wait { island.machine.presentation == .idle }, "system: the display leaves", "\(island.machine.presentation)")
        other.stop()

        // What the keys do, in quarter steps.
        let down = MediaKeyPress(key: .volumeDown, isFine: true, isRepeat: false, isDown: true)
        let up = MediaKeyPress(key: .volumeUp, isFine: true, isRepeat: false, isDown: true)
        if original.level > 0.05, original.level < 0.95, !original.isMuted {
            expect(system.press(down), "system: the key is handled", "")
            expect(await wait { (audio.volume?.level ?? 1) < original.level }, "system: volume down lowers it", "")
            expect(original.level - (audio.volume?.level ?? 0) < 0.03, "system: by one small step", "\(audio.volume?.level ?? -1)")
            expect(island.machine.transient?.key == "volume", "system: and shows it", "")
            _ = system.press(up)
            await pause(0.2)
        }
        audio.setVolume(original.level)
        await pause(0.3)
        expect(abs((audio.volume?.level ?? -1) - original.level) < 0.005 && audio.volume?.isMuted == original.isMuted, "system: the volume ends where it began", "\(audio.volume?.level ?? -1)")
        await pause(0.8)
    }

    private func brightness(_ system: SystemController, _ island: IslandController, _ coordinator: AppCoordinator) async {
        guard let brightness = DisplayBrightness(),
              let display = coordinator.displayManager.displays.first(where: { brightness.brightness(of: $0.number) != nil })?.number,
              let original = brightness.brightness(of: display) else {
            return print("SKIP brightness: no display here can change it")
        }
        print("     brightness", String(format: "%.4f", original))
        let direction = original > 0.5 ? -1.0 : 1.0
        // Slowly, like the light sensor.
        for step in 1...10 {
            brightness.setBrightness(original + direction * 0.002 * Double(step), of: display)
            await pause(0.05)
        }
        expect(island.machine.transient == nil, "system: slow automatic changes are ignored", "")
        // Quickly, like a key.
        brightness.setBrightness(original + direction * 0.07, of: display)
        expect(await wait { island.machine.transient?.key == "brightness" }, "system: a quick brightness change shows", "")
        brightness.setBrightness(original, of: display)
        await pause(1.6)
        expect(island.machine.presentation == .idle, "system: the display leaves again", "\(island.machine.presentation)")

        expect(system.press(MediaKeyPress(key: direction > 0 ? .brightnessUp : .brightnessDown, isFine: true, isRepeat: false, isDown: true)), "system: the brightness key is handled", "")
        expect(island.machine.transient?.key == "brightness", "system: and shows it", "")
        await pause(0.3)
        let moved = abs((brightness.brightness(of: display) ?? original) - original)
        expect(moved > 0 && moved < 0.03, "system: brightness moves one small step", "\(moved)")
        brightness.setBrightness(original, of: display)
        await pause(1.2)
        expect(abs((brightness.brightness(of: display) ?? -1) - original) < 0.005, "system: the brightness ends where it began", "\(brightness.brightness(of: display) ?? -1)")
    }

    /// One percent, away from the nearer end.
    private func nudge(_ level: Double, _ set: (Double) -> Void) { set(level > 0.5 ? level - 0.01 : level + 0.01) }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func wait(_ seconds: Double = 2, _ condition: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }
}
