# Architecture

Design for the app. Modules marked *built* exist today. Your decisions are recorded at the end.
"Perch" is a placeholder name.

## Overview

Services watch the system and publish events. A pure state machine decides what the island shows. The window layer draws it. Nothing flows backwards except user intents.

```mermaid
flowchart LR
    subgraph Services
        Media[Media]
        System[Power, audio, Bluetooth, Focus]
        Activities[Calendar, weather, keep awake]
    end
    Bridge[Private API bridge]
    Machine[Island state machine]
    Layout[Geometry and layout]
    Window[Window and views]
    Prefs[Preferences]

    Bridge --> Media
    Bridge --> System
    Media -->|events| Machine
    System -->|events| Machine
    Activities -->|events| Machine
    Prefs --> Machine
    Machine -->|state| Layout
    Layout --> Window
    Window -->|gestures and clicks| Machine
    Machine -->|commands| Media
```

## Modules

Each is a Swift package target. The Xcode project will wrap the same package once Xcode is installed. "Pure" means no AppKit and no system calls, so tests run instantly without a screen.

| Module | Responsibility | Pure? |
|---|---|---|
| `IslandCore` (built) | State machine, activity priorities, transition rules | Yes |
| `NotchGeometry` (built) | Notch, simulated notch and pill shapes; layout for each state | Yes |
| `GestureEngine` (built) | Turns scroll events into swipes with progress and velocity | Yes |
| `AnimationEngine` (built) | Springs, transitions, Reduce Motion variants, frame budgets | No |
| `IslandWindow` (built) | Panels, hit testing, tracking areas, one panel per display | No |
| `DisplayManager` (built) | Screens, clamshell, full screen, Spaces | No |
| `ArtworkColor` (built) | Picks a readable colour from album artwork | Yes |
| `IslandUI` (built) | SwiftUI and Core Animation views | No |
| `MediaServices` (built) | Helper process, fallback source, and a pure policy that decides what to show | Partly |
| `SystemServices` (built) | Power, volume, Bluetooth, Focus and media keys, with pure filters that tell user changes from automatic ones | Partly |
| `CalendarServices` (built) | Reads events, finds call links, and pure rules for what to show and when to look again | Partly |
| `LockScreen` (built, switched off) | Safety rules, layout, watchdog and windows for the Lock Screen | Partly |
| `ActivityServices` | Weather and time to leave | No |
| `PrivateBridge` (started) | The only code that touches private APIs | No |
| `Preferences` (built) | Typed settings with defaults, and the settings file | Yes |
| `PerformanceMonitor` | Signposts, wakeup counters, debug overlay | No |
| `AppCore` (built) | Connects displays, preferences and activities to the islands | No |
| `SettingsUI` (built) | Settings window, welcome screen and permission steps | No |
| `Perch` (built) | App entry point and menu bar item | No |
| `IslandChecks` (built) | Developer tool that checks the real window on the real screen | No |
| `SilentPlayer` (built) | Developer tool: a player that makes no sound, for testing | No |
| `NowPlayingHelper` (built) | Small Objective-C library loaded by `/usr/bin/perl` | No |

## State machine

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Compact: activity starts
    Compact --> Idle: last activity ends
    Compact --> Peek: track change
    Peek --> Compact: timeout or swipe
    Idle --> Transient: system event
    Compact --> Transient: system event
    Transient --> Compact: timeout, activity remains
    Transient --> Idle: timeout, nothing remains
    Idle --> Expanded: hover, click or swipe down
    Compact --> Expanded: hover, click or swipe down
    Expanded --> Compact: leave, swipe up, activity remains
    Expanded --> Idle: leave, swipe up, nothing remains
```

*Hidden* and *Locked* are kept as separate flags rather than states. That way full screen or locking never loses what the island was doing, which is a bug class Alcove's changelog shows repeatedly.

A transient event that arrives while expanded appears inside the expanded view instead of replacing it.

Priority, highest first: HUD, system notification, peek, user-pinned activity, media, calendar, idle activity. Each activity supplies its own priority, so adding one does not change the scheduler.

## Service contract

```swift
public protocol IslandService: Sendable {
    associatedtype Event: Sendable
    var events: AsyncStream<Event> { get }
    func start() async throws
    func stop() async
}
```

- `stop()` must release every listener, timer, tap and child process. A shared test checks this for each service, because disabled features must cost nothing.
- Services depend on small protocols such as `AudioOutputReading`, so tests can supply fakes.
- Each service is an actor. State and interface live on the main actor.

## Decisions

### 1. One panel per display that resizes once per transition

Before an animation, the window grows once to cover the old and new shapes. Afterwards it shrinks once to fit. The island animates inside it.

- **Why**: resizing on every frame makes WindowServer do the work and tends to stutter.
- **Changed while building**: the first design used one window as large as the biggest layout. macOS decides which app receives a click per window, so a large window risks blocking clicks around a resting island. Now the resting window is only as big as the notch, which also uses less memory.
- **Cost**: the shrink is scheduled, so a new transition must cancel it. Checks cover rapid changes.

### 2. AppKit window, SwiftUI content, Core Animation for motion that repeats

- **Why**: only `NSPanel` gives control over level, Spaces and focus. SwiftUI is faster to build and test. Marquees and waveforms run in the render server, so they use no app CPU per frame.
- **Cost**: two animation systems. `AnimationEngine` owns all spring values so they stay consistent.

### 3. Now Playing through a helper process

- **Why**: it is the only route that worked in my test. The helper pushes changes over a pipe, so there is no polling.
- **Cost**: one extra process while media is on. It exits when the app does, restarts with increasing delays, and stops when media is off.
- **Alternative**: Apple Music and Spotify through AppleScript only. This loses browsers and every other player, and stays as the fallback.

### 4. All private APIs behind one bridge

- **Why**: a macOS update should cost one feature, not the app. Functions are looked up at run time and reported in a diagnostics screen.
- **Cost**: some boilerplate.

### 5. Observing HUD by default, replacing HUD as an option

Reasons and safety rules are in [TECHNICAL_LIMITATIONS.md](TECHNICAL_LIMITATIONS.md#the-volume-and-brightness-hud).

### 6. Events, never polling

| Need | Event source |
|---|---|
| Track changes | MediaRemote notifications through the helper |
| Playback position | Calculated from the last timestamp. The view redraws only when the line has moved about one point, or each second while open |
| Volume and output device | Core Audio property listeners |
| Power | IOKit power source notifications |
| Calendar | EventKit change notification, plus one timer for the next event |
| Displays and Spaces | AppKit and workspace notifications |
| Sleep, wake, lock | Workspace and distributed notifications |

### 7. No third-party dependencies

Everything needed is in the system frameworks. Unit tests use Apple's Swift Testing instead of XCTest, because XCTest only comes with Xcode. Both run side by side in Xcode, so interface and performance tests can use XCTest later.

### 8. Minimum macOS 26

Alcove supports 15. This app targets your own Mac, and starting at 26 allows Liquid Glass without a second design. It is easy to change now and harder later.

## Performance budget

Targets from the brief. Measurements are in [PERFORMANCE.md](PERFORMANCE.md).

| State | CPU target | How |
|---|---|---|
| Idle, no activity | About 0 % | No timers and no display link |
| Compact with music | Below 1 % of one core | Waveform in the render server |
| Live waveform on | To be measured | At most 30 updates per second; stops when hidden or paused |
| Expanded | Below 5 % while open | Position updates once per second |
| Asleep, locked or display off | 0 % | Services pause, except Lock Screen widgets |

Memory target is below 100 MB including the helper. Artwork is downsampled to its display size, and only the current and previous covers are kept.

Low Power Mode turns off the live waveform, shortens transitions and lengthens refresh intervals.

## Testing

| Level | Covers |
|---|---|
| Unit | State machine, geometry, gestures, priorities, title clean-up, calendar logic |
| Contract | Every service starts, emits and fully stops, using fakes |
| Integration | Real audio, power and helper behaviour on this Mac |
| Manual script | Full screen, Spaces, sleep, lock, displays, Bluetooth, denied permissions |
| Performance | Idle, music and one-hour soak, recorded with Instruments |

## Decisions you made

Recorded 25 December 2026.

| Decision | Answer | Consequence |
|---|---|---|
| Private APIs and the Lock Screen | Use both, Lock Screen last | L features come last, off by default, with safeguards tested first |
| Toolchain | You install full Xcode | Xcode project, XCTest and Instruments, as the brief asks |
| Apple Developer membership | Free Apple ID | Weather uses a keyless web service, off until enabled; no iCloud sync; no notarised app for other Macs |
| Look | Edge | The outline is the only meter. See [DESIGN.md](DESIGN.md) |

## Still open

| Decision | Current state |
|---|---|
| Extras that Alcove lacks: timers, keyboard backlight, downloads, file tray | Not answered, so not planned. The design leaves room to add them |
| Name | "Perch" is still a placeholder |
