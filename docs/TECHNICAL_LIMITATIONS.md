# Technical limitations

What macOS allows, what it does not, and what that means for this app. Written 25 December 2026.

## Main conclusions

1. **Comprehensive parity needs private APIs.** Alcove's own FAQ says it relies on them. System-wide Now Playing, built-in brightness and all Lock Screen drawing have no public equivalent.
2. **The app cannot go on the Mac App Store** with those features. It can be built and installed for personal use.
3. **macOS 27.3 changes the cost of replacing the system HUD.** It needs a much heavier permission and can show a permanent indicator in the menu bar.
4. **The Lock Screen is the riskiest feature.** Alcove's developer says he was locked out of his Mac four times while building it.
5. **Two features are blocked**: silencing macOS's own banners, and showing other apps' notifications.

## What I tested on this Mac

MacBook Air M2 (Mac14,2), 8 GB, macOS 27.2.1. All probes were read-only.

| Question | Result |
|---|---|
| Notch size | 179 × 32 pt on a 1470 × 956 pt screen at 2×; menu bar is 33 pt |
| Display refresh rate | 60 Hz, so animation targets are 60 fps here, not 120 |
| Can an ordinary app read Now Playing? | **No.** The call returns an empty result |
| Can the same code read it inside `/usr/bin/perl`? | **Yes.** It returned the test track's title |
| Do playback commands, artwork and live updates work? | **Yes.** Commands arrive in 5 to 15 ms, changes return in about 0.1 s, and nothing is sent while nothing changes |
| Do volume, brightness and battery changes need a permission? | **No.** Volume arrives within 6 ms, brightness within 15 ms |
| Can built-in brightness be read? | Yes, through DisplayServices |
| Can full screen be detected? | Yes, through SkyLight. Window frames cannot tell: a zoomed and a full-screen window both measured 1470 × 923 pt |
| Does the island hide in Mission Control? | macOS reports it off screen, whichever window option is set |
| Do the Lock Screen functions work? | On the desktop, yes: a low window moves in front of one at the screen saver level. **Not tried on the Lock Screen** |
| Can Focus be read through the private service? | **No.** The connection is refused |
| Can the Focus database be read without permission? | **No.** "Operation not permitted" |
| Can the project build and test without Xcode? | Partly. Swift 6.4 packages build and Swift Testing runs; XCTest and Instruments are missing |

Not tested: keyboard backlight, Bluetooth batteries, audio taps, and drawing on the Lock Screen.

## Environment blockers

| Blocker | Effect | Resolution |
|---|---|---|
| Xcode is not installed yet | No Xcode project builds, XCTest or Instruments, all of which the brief requires | Install Xcode 27.3, which supports macOS 26.6 or later |
| Incremental test builds fail with only the Command Line Tools | The test macro plugin is lost after the first build | `Scripts/test.sh` passes its location; not needed with Xcode |
| SwiftUI's `@State` and `@Entry` need Xcode's macro plugin with the macOS 27 SDK | They do not compile with only the Command Line Tools | The code uses the underlying types, which also work in Xcode |
| No signing identity | Permissions are tied to each individual build, so macOS asks again after every rebuild | A free Apple ID in Xcode provides a development certificate |
| Spotify is not installed | Spotify features can be written but not tested here | Install it, or accept them as untested |
| macOS 27.3.1 is available, this Mac runs 27.2.1 | The permission changes below cannot be tested yet | Update before the HUD step |

## Private APIs

Each one sits behind a single bridge module, is looked up at run time, and turns its feature off if it is missing.

| API | Used for | If Apple removes it |
|---|---|---|
| MediaRemote, through `/usr/bin/perl` | Now Playing from any app, playback commands | Falls back to Apple Music and Spotify only, through their notifications and AppleScript |
| DisplayServices | Built-in and Apple display brightness | No brightness HUD |
| CoreBrightness | Keyboard backlight | No backlight HUD |
| SkyLight | Drawing over the Lock Screen | No Lock Screen features |
| Undocumented `IOBluetoothDevice` properties | AirPods battery levels | Connection notices without levels |

The MediaRemote route works because macOS trusts Apple's own `perl` binary. The approach is public knowledge from [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). I will write my own helper. It is the feature most likely to break in a macOS update, because closing this route would end it at once.

## The volume and brightness HUD

There are two ways to do it, and the app should offer both.

| | Observe (proposed default) | Replace (opt-in) |
|---|---|---|
| How | React when the value changes | Intercept the keys and apply the change |
| Permission | None | System & App Protection Override; called Device Control and Data Access before 27.3 |
| macOS's own HUD | Also appears | Hidden |
| Overshoot effect at 0 and 100 | No | Yes |
| On macOS 27.3 | No side effects | Can show a Live Activity in the menu bar; there is a per-app switch, but then a plain menu item stays |

Alcove appears to have faced the same choice: version 1.7.10 removed its permission requirement for the HUD, days after macOS 27.3 shipped. The link between the two is my inference.

### Volume safety

A [public bug report](https://github.com/jizhi0v0/macos27-beta-issues/blob/main/feedback/controlcenter-volume.md) describes macOS Control Center driving volume to 100 % in about half a second while Alcove 1.7.9 was running, with the user wearing AirPods. The author places the fault in Control Center and does not know how Alcove triggers it. The report covers a beta of macOS 27.0.

Rules for this app:

- Never interfere with Control Center or its volume banner. If the system HUD must not appear, consume the key press so it is never triggered.
- Write volume from one place only, never in response to a volume change notification.
- Stop writing and switch to observe mode if more than 20 volume changes per second continue for one second. Start again only after five calm seconds.
- One key press never moves the volume by more than one step.

All four rules are built. A unit test replays the reported rate of 30 changes a second and confirms that Perch lets go within two and a half seconds.

## Permissions

Everything is optional. The island, Now Playing, power notices and the observing HUD need no permission.

| Permission | Unlocks | Without it |
|---|---|---|
| Bluetooth | Device connections and battery | No device notices |
| Calendar | Calendar features | Hidden |
| Location | Weather, time to leave | Hidden |
| Automation, per app | Likes, copy link, opening the right browser tab | Basic controls still work |
| System Audio Recording | Live waveform; macOS shows its purple dot while it runs | Simulated waveform |
| System & App Protection Override | Replacing the system HUD | Observing HUD |
| Focus folder, chosen by the user | Focus names and symbols | See below |

**Focus.** Apple's public API only says whether some Focus is on, and Apple documents it alongside the Communication Notifications capability, which free accounts do not get. Reading the name means reading a protected folder. Full Disk Access works but is far too broad, so the plan is to ask the user to pick just that folder. One other project reports that this works; I have not tested it. The public alternative is a Focus filter, which the user must add to each Focus by hand.

## Lock Screen

**How it works.** A window is placed in a SkyLight space above the lock level. Other projects report this working on macOS 27, with one changed return value.

**What could go wrong.** A window that covers or takes focus from the password field could stop you unlocking the Mac.

Safeguards, all required before the first test on real hardware:

1. The window can never become key, never accepts keyboard input, and passes clicks through except on its own controls.
2. Layout refuses to draw anywhere near the login controls.
3. During development the window removes itself after 15 seconds.
4. If the app crashes or is force-quit while locked, the feature stays off at next launch.
5. Remote Login is turned on beforehand, so the app can be stopped from another device. **You would do this step.**
6. The feature is off by default until it passes the lock and unlock tests.

All six are built, plus an independent check that the Mac is still locked. How each was tested, and the procedure for the first real test, are in [LOCK_SCREEN_TEST.md](LOCK_SCREEN_TEST.md).

Anyone who can see the screen can read the widgets, so calendar titles are hidden by default.

## Bluetooth

- macOS reports devices on a thread of its own, not the main one.
- Registering for devices blocks the calling thread until the user has answered the permission question. Perch asks through Core Bluetooth first, which does not wait, and registers after the answer.

## Hiding from screenshots

macOS 27.2.1 can hide a window from capture, but not hide it again after it has been made visible. The window's own property then reports the wrong value. Perch therefore makes a new island window whenever this option changes. Newer capture tools may still show the island. That has not been tested.

## Overlap with macOS itself

- Apple's own Dynamic Island exists only on the new MacBook Pro with the PROLED display. This MacBook Air does not get it.
- From 27.3, every Mac shows Live Activities in the menu bar, including Apple Music's. You may see the same song twice. They can be turned off per app in System Settings, under Menu Bar.
- ActivityKit is public on macOS from 27.3, but only for an app's *own* activities. I found no way to show other apps' activities in this island.

## What a paid developer account changes

| Feature | Free Apple ID | Paid membership |
|---|---|---|
| Build and run on this Mac | Yes | Yes |
| WeatherKit | No | Yes; Apple lists it for development and App Store signing, not Developer ID |
| Settings sync through iCloud | No | Yes |
| Notarised app for other Macs | No | Yes |

**You chose the free Apple ID**, so weather will come from a keyless web service. That sends an approximate location to a third party, so it stays off until enabled.

## Blocked or unresolved

| Item | Status |
|---|---|
| Silencing macOS's Focus and Bluetooth banners (N-08) | Blocked. Alcove shipped it in 1.7.8 and withdrew it in 1.7.9 |
| Other apps' notifications (X-06) | Blocked. No supported API |
| Lossless, Dolby Atmos and AutoMix badges (M-18, M-19) | MediaRemote has fields that look right; they need Apple Music playing to test |
| Showing one app while another plays (M-02) | macOS reports only the current player, so choosing one app hides the others instead of following it |
| Brightness on non-Apple external displays (H-03) | Only through BetterDisplay |
| Hiding from screen capture (C-11) | May not work with modern capture tools |
| Staying visible in Mission Control (C-09) | Hiding works. The window option meant to keep it visible made no difference on macOS 27.2.1 |

## Sources

- Apple: [ActivityKit](https://developer.apple.com/documentation/activitykit), [Live Activities on Mac](https://support.apple.com/en-us/120684), [Core Audio taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps), [macOS capabilities by membership](https://developer.apple.com/help/account/reference/supported-capabilities-macos/), [Xcode requirements](https://developer.apple.com/xcode/system-requirements/), [event taps on 27.3](https://developer.apple.com/forums/thread/857997), [override permission](https://support.apple.com/en-us/149699)
- Daring Fireball: [the 27.3 menu bar indicator](https://daringfireball.net/2026/12/macos_27-3_live_activity_protection_override)
- Lock Screen on macOS 27: [NUEM issue 6](https://github.com/tgtools123/NUEM/issues/6), [Alcove developer interview](https://medium.com/@teslathewest/the-story-behind-alcove-macos-dynamic-island-app-dadb5d97e8b0)
