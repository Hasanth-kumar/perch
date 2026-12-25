// swift-tools-version: 6.2
import PackageDescription

// Modules that touch AppKit or SwiftUI run on the main actor by default.
// The pure modules do not, so their tests need no screen.
let ui: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "Perch",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Perch", targets: ["Perch"]),
    ],
    targets: [
        // Pure
        .target(name: "NotchGeometry"),
        .target(name: "GestureEngine"),
        .target(name: "ArtworkColor"),
        .target(name: "IslandCore", dependencies: ["GestureEngine"]),
        .target(name: "Preferences", dependencies: ["NotchGeometry", "IslandCore"]),

        // System
        .target(name: "PrivateBridge"),
        .target(name: "MediaServices", dependencies: ["IslandCore"]),
        .target(name: "SystemServices", dependencies: ["PrivateBridge"]),
        .target(name: "CalendarServices"),
        .target(name: "AnimationEngine"),
        .target(name: "DisplayManager", dependencies: ["NotchGeometry", "PrivateBridge"], swiftSettings: ui),
        .target(name: "IslandUI", dependencies: ["IslandCore", "NotchGeometry", "ArtworkColor"], swiftSettings: ui),
        .target(
            name: "IslandWindow",
            dependencies: ["IslandUI", "IslandCore", "NotchGeometry", "GestureEngine", "AnimationEngine"],
            swiftSettings: ui
        ),
        .target(
            name: "LockScreen", dependencies: ["IslandUI", "NotchGeometry", "PrivateBridge"], swiftSettings: []
        ),
        .target(
            name: "AppCore",
            dependencies: ["IslandWindow", "IslandUI", "IslandCore", "NotchGeometry", "DisplayManager", "Preferences", "MediaServices", "SystemServices", "CalendarServices", "LockScreen", "ArtworkColor"],
            swiftSettings: ui
        ),
        .target(
            name: "SettingsUI",
            dependencies: ["AppCore", "CalendarServices", "SystemServices", "IslandCore", "NotchGeometry", "Preferences"], swiftSettings: ui
        ),
        .executableTarget(name: "Perch", dependencies: ["AppCore", "SettingsUI", "IslandCore", "Preferences", "SystemServices"], swiftSettings: ui),

        // Drives the real window on a real screen. Developer tool, not shipped.
        .executableTarget(
            name: "IslandChecks",
            dependencies: ["AppCore", "SettingsUI", "Preferences", "AnimationEngine", "MediaServices", "SystemServices", "CalendarServices", "LockScreen", "PrivateBridge", "IslandWindow", "IslandUI", "IslandCore", "NotchGeometry", "DisplayManager"],
            swiftSettings: ui
        ),

        // Plays silence so media features can be tested without making a sound. Not shipped.
        .executableTarget(name: "SilentPlayer", swiftSettings: ui),

        .testTarget(name: "NotchGeometryTests", dependencies: ["NotchGeometry"]),
        .testTarget(name: "ArtworkColorTests", dependencies: ["ArtworkColor"]),
        .testTarget(name: "GestureEngineTests", dependencies: ["GestureEngine"]),
        .testTarget(name: "IslandCoreTests", dependencies: ["IslandCore", "GestureEngine"]),
        .testTarget(name: "MediaServicesTests", dependencies: ["MediaServices", "IslandCore"]),
        .testTarget(name: "SettingsUITests", dependencies: ["SettingsUI", "AppCore", "CalendarServices", "Preferences"]),
        .testTarget(name: "LockScreenTests", dependencies: ["LockScreen"]),
        .testTarget(name: "CalendarServicesTests", dependencies: ["CalendarServices", "IslandCore"]),
        .testTarget(name: "SystemServicesTests", dependencies: ["SystemServices"]),
        .testTarget(name: "PrivateBridgeTests", dependencies: ["PrivateBridge"]),
        .testTarget(name: "AppCoreTests", dependencies: ["AppCore", "DisplayManager", "IslandUI", "IslandCore", "MediaServices", "SystemServices", "CalendarServices", "LockScreen", "Preferences", "NotchGeometry"]),
    ]
)
