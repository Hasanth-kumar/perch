import AppKit
import CoreAudio
import Foundation
import Testing
@testable import SystemServices

private let start = Date(timeIntervalSince1970: 1_000_000)

@Suite struct RunawayGuardTests {
    /// Feeds changes at a steady rate and returns when handling was stopped.
    private func stop(rate: Double, seconds: Double, _ g: inout RunawayGuard) -> Double? {
        for i in 0..<Int(rate * seconds) {
            let t = Double(i) / rate
            if g.recordForeignChange(at: start + t) { return t }
        }
        return nil
    }

    /// The rate in the public bug report: about 30 changes a second, without end.
    @Test func stopsWhenTheVolumeRunsAway() throws {
        var g = RunawayGuard()
        let stopped = try #require(stop(rate: 30, seconds: 10, &g))
        #expect(stopped < 2.5)
        #expect(g.isTripped)
        #expect(g.allowsHandling(at: start + stopped) == false)
    }

    @Test func ignoresNormalUse() {
        // Holding a key, and a quick drag of the slider.
        for (rate, seconds) in [(12.0, 30.0), (60.0, 0.9)] {
            var g = RunawayGuard()
            #expect(stop(rate: rate, seconds: seconds, &g) == nil)
            #expect(g.allowsHandling(at: start + seconds) == true)
        }
    }

    @Test func recoversOnlyOnceItIsCalm() throws {
        var g = RunawayGuard()
        let stopped = try #require(stop(rate: 30, seconds: 10, &g))
        #expect(g.allowsHandling(at: start + stopped + 4) == false)
        // It is still going, so the wait starts again.
        _ = g.recordForeignChange(at: start + stopped + 4)
        #expect(g.allowsHandling(at: start + stopped + 8) == false)
        #expect(g.allowsHandling(at: start + stopped + 10) == true)
    }

    @Test func canStopASecondTime() throws {
        var g = RunawayGuard()
        _ = try #require(stop(rate: 30, seconds: 10, &g))
        #expect(g.allowsHandling(at: start + 60) == true)
        var again = false
        for i in 0..<120 where g.recordForeignChange(at: start + 100 + Double(i) / 30) { again = true }
        #expect(again)
    }
}

@Suite struct KeyStepTests {
    @Test func walksTheWholeRangeInSixteenSteps() {
        var level = 0.0
        for i in 1...16 {
            level = KeyStep.apply(up: true, fine: false, to: level).level
            #expect(abs(level - Double(i) / 16) < 0.0001)
        }
        #expect(KeyStep.apply(up: true, fine: false, to: level).isAtLimit)
        for _ in 0..<16 { level = KeyStep.apply(up: false, fine: false, to: level).level }
        #expect(level == 0 && KeyStep.apply(up: false, fine: false, to: level).isAtLimit)
    }

    /// One press must never be a large jump, whatever the level was.
    @Test func neverMovesMoreThanOneStep() {
        for i in 0...1000 {
            let level = Double(i) / 1000
            for fine in [true, false] {
                let up = KeyStep.apply(up: true, fine: fine, to: level).level
                let down = KeyStep.apply(up: false, fine: fine, to: level).level
                let step = fine ? 1.0 / 64 : 1.0 / 16
                #expect(up >= level - 0.0001 && up - level <= step * 1.03)
                #expect(down <= level + 0.0001 && level - down <= step * 1.03)
            }
        }
    }

    @Test func snapsToTheGrid() {
        #expect(KeyStep.apply(up: true, fine: false, to: 0.61).level == 0.625)
        #expect(KeyStep.apply(up: false, fine: false, to: 0.61).level == 0.5625)
        // Values read back from a device are slightly off.
        #expect(KeyStep.apply(up: true, fine: false, to: 0.62500006).level == 0.6875)
        #expect(KeyStep.apply(up: true, fine: false, to: 0.6249999).level == 0.6875)
    }
}

@Suite struct MediaKeyTests {
    private func decode(_ key: Int, down: Bool = true, repeats: Bool = false, _ flags: NSEvent.ModifierFlags = []) -> MediaKeyPress? {
        MediaKeyPress.decode(subtype: 8, data1: key << 16 | (down ? 0x0A : 0x0B) << 8 | (repeats ? 1 : 0), flags: flags)
    }

    @Test func readsTheKeys() {
        #expect(decode(0) == MediaKeyPress(key: .volumeUp, isFine: false, isRepeat: false, isDown: true))
        #expect(decode(1)?.key == .volumeDown && decode(7)?.key == .mute)
        #expect(decode(2)?.key == .brightnessUp && decode(3)?.key == .brightnessDown)
        #expect(decode(0, down: false)?.isDown == false && decode(0, repeats: true)?.isRepeat == true)
        #expect(MediaKeyPress.decode(keyCode: 144, flags: [], isDown: true, isRepeat: false)?.key == .brightnessUp)
    }

    @Test func leavesOtherKeysAlone() {
        // Play, next, previous, Caps Lock and the keyboard backlight.
        for key in [4, 16, 17, 18, 19, 20, 21, 22, 23] { #expect(decode(key) == nil) }
        #expect(MediaKeyPress.decode(subtype: 7, data1: 0x0A00, flags: []) == nil)
        for code in Int64(0)..<128 { #expect(MediaKeyPress.decode(keyCode: code, flags: [], isDown: true, isRepeat: false) == nil) }
    }

    @Test func respectsModifiers() {
        #expect(decode(0, [.option, .shift])?.isFine == true)
        #expect(decode(0, .shift)?.isFine == false)
        // Option alone opens System Settings.
        for flags in [NSEvent.ModifierFlags.option, .control, .command] { #expect(decode(0, flags) == nil) }
    }
}

@Suite struct VolumeFilterTests {
    private func state(_ level: Double, muted: Bool = false) -> VolumeState { VolumeState(level: level, isMuted: muted) }

    @Test func showsUserChanges() {
        var f = VolumeFilter()
        f.deviceDidChange(to: state(0.5), at: start - 10)
        #expect(f.shouldShow(state(0.5625), isBluetooth: false, at: start) == true)
        #expect(f.shouldShow(state(0.5625), isBluetooth: false, at: start + 0.1) == false)
        #expect(f.shouldShow(state(0.51), isBluetooth: false, at: start + 1) == true)
        #expect(f.shouldShow(state(0.51, muted: true), isBluetooth: true, at: start + 2) == true)
    }

    @Test func staysQuietWhileADeviceConnects() {
        var f = VolumeFilter()
        f.deviceDidChange(to: state(0.5), at: start)
        #expect(f.shouldShow(state(0.8), isBluetooth: true, at: start + 0.5) == false)
        #expect(f.shouldShow(state(0.875), isBluetooth: true, at: start + 2) == true)
    }

    @Test func ignoresHeadphonesLoweringMusicWhileYouTalk() {
        var f = VolumeFilter()
        f.deviceDidChange(to: state(0.75), at: start - 10)
        for (i, level) in [0.731, 0.702, 0.668, 0.641, 0.607].enumerated() {
            #expect(f.shouldShow(state(level), isBluetooth: true, at: start + Double(i) * 0.05) == false)
        }
        #expect(f.shouldShow(state(0.6875), isBluetooth: true, at: start + 5) == true)
    }
}

@Suite struct BrightnessFilterTests {
    @Test func showsAKeyPress() {
        var f = BrightnessFilter(current: 0.5, at: start - 5)
        // macOS moves a sixteenth in a few quick steps.
        let shown = [0.515, 0.53, 0.55, 0.5625].enumerated().map { f.shouldShow($1, at: start + Double($0) * 0.02) }
        #expect(shown.contains(true) && shown.last == true)
    }

    @Test func ignoresAutomaticBrightness() {
        var f = BrightnessFilter(current: 0.3, at: start - 5)
        // From dim to bright over three seconds, which is fast for the sensor.
        for i in 0..<180 {
            #expect(f.shouldShow(0.3 + 0.4 * Double(i) / 180, at: start + Double(i) / 60) == false)
        }
    }

    @Test func eachDisplayIsSeparate() {
        let bank = BrightnessFilterBank([1: BrightnessFilter(current: 0.5, at: start - 5), 2: BrightnessFilter(current: 0.9, at: start - 5)])
        #expect(bank.shouldShow(0.6, on: 1, at: start) == true)
        #expect(bank.shouldShow(0.901, on: 2, at: start) == false)
        #expect(bank.shouldShow(0.1, on: 3, at: start) == false)
    }

    @Test func followsSmallStepsOnceShown() {
        var f = BrightnessFilter(current: 0.5, at: start - 5)
        #expect(f.shouldShow(0.5625, at: start) == true)
        #expect(f.shouldShow(0.57, at: start + 0.5) == true)
        #expect(f.shouldShow(0.575, at: start + 3) == false)
    }
}

@Suite struct PowerPolicyTests {
    private func on(_ percent: Int, charging: Bool = true, full: Bool = false) -> PowerState {
        PowerState(percent: percent, isPluggedIn: true, isCharging: charging, isFull: full)
    }
    private func off(_ percent: Int) -> PowerState { PowerState(percent: percent, isPluggedIn: false, isCharging: false) }

    @Test func pluggingInAndOut() {
        var p = PowerPolicy()
        #expect(p.update(off(50)) == nil)
        #expect(p.update(on(50)) == .charging(50))
        #expect(p.update(on(51)) == nil)
        #expect(p.update(off(51)) == .unplugged(51))
    }

    @Test func chargingThatStartsLateIsStillAnnounced() {
        var p = PowerPolicy()
        _ = p.update(off(50))
        #expect(p.update(on(50, charging: false)) == .pluggedIn(50))
        #expect(p.update(on(50)) == .charging(50))
    }

    @Test func eachLowLevelOnce() {
        var p = PowerPolicy()
        _ = p.update(off(23))
        let notices = stride(from: 22, through: 1, by: -1).compactMap { p.update(off($0)) }
        #expect(notices == [.low(20), .low(10), .low(5)])
    }

    @Test func warnsAgainAfterCharging() {
        var p = PowerPolicy()
        _ = p.update(off(21))
        #expect(p.update(off(20)) == .low(20))
        _ = p.update(on(22))
        #expect(p.update(off(22)) == .unplugged(22))
        #expect(p.update(off(20)) == .low(20))
    }

    @Test func startingLowDoesNotAnnounceOldLevels() {
        var p = PowerPolicy()
        #expect(p.update(off(8)) == nil)
        #expect(p.update(off(7)) == nil)
        #expect(p.update(off(5)) == .low(5))
    }

    @Test func fullAndLowPowerMode() {
        var p = PowerPolicy()
        _ = p.update(on(99))
        #expect(p.update(on(100, charging: false, full: true)) == .full)
        #expect(p.update(isLowPowerMode: false) == nil)
        #expect(p.update(isLowPowerMode: true) == .lowPowerMode(true))
        #expect(p.update(isLowPowerMode: true) == nil)
        #expect(p.update(isLowPowerMode: false) == .lowPowerMode(false))
    }
}

@Suite struct DeviceTests {
    @Test func batteryUsesTheEmptierSide() {
        #expect(AccessoryBattery(left: 80, right: 55, chargingCase: 20).lowest == 55)
        // Zero means the device does not know.
        #expect(AccessoryBattery(left: 0, right: 0, chargingCase: 0, single: 0).lowest == nil)
        #expect(AccessoryBattery(left: 0, right: 70).lowest == 70)
        #expect(AccessoryBattery(single: 250).single == nil)
    }

    @Test func recognisesKinds() {
        #expect(Accessory.kind(major: 4, minor: 6) == .audio)
        #expect(Accessory.kind(major: 5, minor: 0x10) == .keyboard)
        #expect(Accessory.kind(major: 5, minor: 0x20) == .mouse)
        #expect(Accessory.kind(major: 5, minor: 2) == .gamepad)
        #expect(Accessory.kind(major: 1, minor: 0) == .other)
    }

    @Test func recognisesConnections() {
        #expect(OutputDevice.connection(transport: kAudioDeviceTransportTypeBuiltIn, dataSource: nil) == .builtIn)
        #expect(OutputDevice.connection(transport: kAudioDeviceTransportTypeBuiltIn, dataSource: 0x6864_706E) == .headphoneJack)
        #expect(OutputDevice.connection(transport: kAudioDeviceTransportTypeBluetooth, dataSource: nil) == .bluetooth)
    }

    @Test @MainActor func everyDeviceHasASymbolThatExists() {
        for name in ["AirPods Max", "Sam's AirPods Pro", "AirPods", "Kitchen HomePod", "Beats Studio", "Living Room Apple TV", "JBL Boombox", "X"] {
            for connection in [OutputDevice.Connection.builtIn, .headphoneJack, .bluetooth, .airPlay, .usb, .display, .other] {
                let symbols = OutputDevice.symbols(name: name, connection: connection)
                #expect(symbols.contains { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }, "\(name) \(connection)")
            }
        }
        for kind in [Accessory.Kind.keyboard, .mouse, .gamepad, .phone, .other] {
            #expect(Accessory(name: "Magic Trackpad", kind: kind).symbols.contains { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }, "\(kind)")
        }
    }
}

@Suite struct FocusModeTests {
    private let assertions = Data(#"{"data":[{"storeAssertionRecords":[{"assertionDetails":{"assertionDetailsModeIdentifier":"com.example.reading"}}]}]}"#.utf8)

    @Test func readsACustomFocus() {
        let configurations = Data(#"{"data":[{"modeConfigurations":{"com.example.reading":{"mode":{"name":"Reading","symbolImageName":"book.fill"}}}}]}"#.utf8)
        #expect(FocusMode.current(assertions: assertions, configurations: configurations) == FocusMode(identifier: "com.example.reading", name: "Reading", symbol: "book.fill"))
    }

    @Test func managesWithoutTheSecondFile() {
        #expect(FocusMode.current(assertions: assertions, configurations: nil)?.name == "Focus")
        let known = Data(#"{"data":[{"storeAssertionRecords":[{"assertionDetails":{"assertionDetailsModeIdentifier":"com.apple.donotdisturb.mode.default"}}]}]}"#.utf8)
        #expect(FocusMode.current(assertions: known, configurations: Data("broken".utf8))?.name == "Do Not Disturb")
    }

    @Test(arguments: ["", "{}", #"{"data":[]}"#, #"{"data":[{}]}"#, #"{"data":[{"storeAssertionRecords":[]}]}"#, "[1,2]"])
    func noFocus(json: String) {
        #expect(FocusMode.current(assertions: Data(json.utf8), configurations: nil) == nil)
    }
}
