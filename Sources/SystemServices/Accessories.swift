import CoreBluetooth
import Foundation
import IOBluetooth

public struct AccessoryBattery: Equatable, Sendable {
    public var left: Int?
    public var right: Int?
    public var chargingCase: Int?
    public var single: Int?

    public init(left: Int? = nil, right: Int? = nil, chargingCase: Int? = nil, single: Int? = nil) {
        // Devices report 0 for a part they know nothing about.
        func known(_ value: Int?) -> Int? { value.flatMap { (1...100).contains($0) ? $0 : nil } }
        self.left = known(left)
        self.right = known(right)
        self.chargingCase = known(chargingCase)
        self.single = known(single)
    }

    /// The level that matters: the emptier earbud, or the whole device.
    public var lowest: Int? { [left, right, single].compactMap(\.self).min() }
}

public struct Accessory: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case audio, keyboard, mouse, gamepad, phone, other }

    public var name: String
    public var kind: Kind
    public var battery: AccessoryBattery

    public init(name: String, kind: Kind, battery: AccessoryBattery = AccessoryBattery()) {
        self.name = name
        self.kind = kind
        self.battery = battery
    }

    public var symbols: [String] {
        switch kind {
        case .audio: OutputDevice.symbols(name: name, connection: .bluetooth)
        case .keyboard: ["keyboard.fill"]
        case .mouse: name.lowercased().contains("trackpad") ? ["rectangle.and.hand.point.up.left.fill"] : ["magicmouse.fill", "computermouse.fill"]
        case .gamepad: ["gamecontroller.fill"]
        case .phone: ["iphone"]
        case .other: ["dot.radiowaves.left.and.right"]
        }
    }

    /// From the standard Bluetooth class of device numbers.
    static func kind(major: UInt32, minor: UInt32) -> Kind {
        switch major {
        case 2: return .phone
        case 4: return .audio
        case 5:
            if minor & 0x10 != 0 { return .keyboard }
            if minor & 0x20 != 0 { return .mouse }
            return [1, 2].contains(minor & 0xF) ? .gamepad : .other
        default: return .other
        }
    }
}

/// Reports Bluetooth devices as they connect and disconnect, with battery levels where the
/// device shares them. macOS asks for permission the first time this starts.
@MainActor
public final class AccessoryMonitor: NSObject {
    /// Called again for the same device if its battery level arrives later.
    public var onConnect: ((Accessory) -> Void)?
    public var onDisconnect: ((Accessory) -> Void)?
    /// The user has answered macOS's question.
    public var onAccessChange: (() -> Void)?

    private var permission: CBCentralManager?
    private var connection: IOBluetoothUserNotification?
    private var disconnections: [String: IOBluetoothUserNotification] = [:]
    private var pending: [String: Task<Void, Never>] = [:]
    private var started: ContinuousClock.Instant?
    private let find: (String) -> IOBluetoothDevice?

    public override convenience init() {
        self.init(find: { IOBluetoothDevice(addressString: $0) })
    }

    init(find: @escaping (String) -> IOBluetoothDevice?) {
        self.find = find
        super.init()
    }

    public var isRunning: Bool { connection != nil }

    /// Whether macOS has allowed this. Asking does not show a prompt.
    public static var isAllowed: Bool? {
        switch CBCentralManager.authorization {
        case .allowedAlways: true
        case .denied, .restricted: false
        default: nil
        }
    }

    public func start() {
        guard connection == nil, permission == nil else { return }
        // Registering for devices blocks this thread until the user has answered macOS's question,
        // which froze the whole app. Core Bluetooth asks the same question without waiting.
        permission = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    private func answered() {
        // Called again for every change, such as Bluetooth going off, so only the first one counts.
        guard permission != nil, let allowed = Self.isAllowed else { return }
        permission = nil
        if allowed { register() }
        onAccessChange?()
    }

    private func register() {
        started = .now
        connection = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
    }

    public func stop() {
        permission = nil
        connection?.unregister()
        connection = nil
        disconnections.values.forEach { $0.unregister() }
        disconnections = [:]
        pending.values.forEach { $0.cancel() }
        pending = [:]
    }

    // macOS calls these two on a thread of its own, so they only pass the address on. Insisting on
    // the main thread here ended the app as soon as a device connected.
    @objc nonisolated private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        onMain(device.addressString) { $0.connected($1) }
    }

    @objc nonisolated private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        onMain(device.addressString) { $0.disconnected($1) }
    }

    /// A queue rather than a task, because it keeps the order of events.
    nonisolated private func onMain(_ address: String?, _ action: @escaping @MainActor (AccessoryMonitor, String) -> Void) {
        guard let address else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { if let self { action(self, address) } }
        }
    }

    private func connected(_ address: String) {
        // It may have been switched off since the call was made.
        guard let device = find(address), connection != nil else { return }
        disconnections[address]?.unregister()
        disconnections[address] = device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        // Devices that were already connected are reported at the start. They are not news.
        guard let started, ContinuousClock.now - started > .seconds(1.5) else { return }
        pending[address]?.cancel()
        pending[address] = Task { [weak self] in
            var shown: Accessory?
            // The battery level follows a few seconds after the connection.
            for delay in [0.3, 1.5, 3] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, device.isConnected() else { return }
                let accessory = Self.describe(device)
                if accessory != shown { self?.onConnect?(accessory) }
                shown = accessory
                if accessory.battery.lowest != nil { break }
            }
            self?.pending[address] = nil
        }
    }

    private func disconnected(_ address: String) {
        disconnections.removeValue(forKey: address)?.unregister()
        pending.removeValue(forKey: address)?.cancel()
        guard let device = find(address), connection != nil else { return }
        onDisconnect?(Self.describe(device))
    }

    private static func describe(_ device: IOBluetoothDevice) -> Accessory {
        // These properties are not documented, so check for each one before reading it.
        func percent(_ key: String) -> Int? {
            device.responds(to: NSSelectorFromString(key)) ? (device.value(forKey: key) as? NSNumber)?.intValue : nil
        }
        return Accessory(
            name: device.name ?? "Bluetooth device",
            kind: Accessory.kind(major: device.deviceClassMajor, minor: device.deviceClassMinor),
            battery: AccessoryBattery(
                left: percent("batteryPercentLeft"), right: percent("batteryPercentRight"),
                chargingCase: percent("batteryPercentCase"), single: percent("batteryPercentSingle")
            )
        )
    }
}

extension AccessoryMonitor: CBCentralManagerDelegate {
    public nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        // The manager was given the main queue.
        MainActor.assumeIsolated { answered() }
    }
}
