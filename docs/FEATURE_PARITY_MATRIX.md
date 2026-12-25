# Feature parity matrix

Status of every feature in [FEATURE_INVENTORY.md](FEATURE_INVENTORY.md). Last updated 25 December 2026, after step 9.

| Status | Features |
|---|---|
| Tested | 11 |
| Implemented | 16 |
| In progress | 60 |
| Not started | 19 |
| Blocked by macOS restrictions | 2 |

| Feasibility | Features |
|---|---|
| Yes, public API | 62 |
| Yes, private API, proven on this Mac | 2 |
| Likely, private API, reported working by others | 14 |
| Partial | 13 |
| Unknown, needs a spike | 8 |
| Blocked | 2 |
| Out of scope | 2 |
| Not on a free Apple ID | 1 |
| Yes, but not yet approved | 4 |
| **Total** | **108** |

## Rules

- **Status** is one of: Not started, In progress, Implemented, Tested, Blocked by macOS restrictions.
- A feature is *Implemented* only when it works end to end with real system data, not when its interface exists.
- A feature is *Tested* only with a named automated test or a dated manual check on real hardware.
- **Feasible?** records evidence, not optimism. "Proven on this Mac" means I ran a probe on macOS 27.2.1. "Reported working by others" means the functions exist here but I have not exercised them.
- **Step** is the step number in [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md).
- "Unknown, needs a spike" means a short experiment decides whether the feature is kept, reduced or dropped.

- "Yes, but not yet approved" marks extras that Alcove does not have. They will not be built unless you ask for them.

## Evidence for current statuses

| ID | What is proven | What is missing |
|---|---|---|
| C-01 | On-screen check, 25 December 2026: position, level, transparency, and clicks passing through around it | |
| C-02 | Unit tests; idle and expanded checked on screen | Compact has no real activity to show yet |
| C-03 | On-screen check, 25 December 2026: the island grows by exactly the chosen points and goes back; sliders in Settings |  |
| C-04, C-06, C-07 | Geometry and display choice; unit tests | An external display, and closing the lid |
| C-05 | On-screen check in the middle of this display: opens, closes, hides, and passes clicks through | A display without a notch |
| C-08 | On-screen check, 25 December 2026: hides when a window enters full screen, returns when it leaves, ignores a zoomed window | |
| C-09 | On-screen check, 25 December 2026: macOS reports the island off screen during Mission Control and back afterwards | It goes off screen with the option off too, so staying visible does not work yet. Not confirmed by eye |
| C-13, G-05, G-07 | Queueing, cycling, dismissing and restoring; unit tests | Real activities |
| C-14 | Both activities drawn clear of the camera; can be turned off | Real activities |
| C-16 | Automatic, always, tinted and never, drawn in light and dark; control in Settings | A look at it in real dark mode |
| C-17 | Decided against for this design, see [DESIGN.md](DESIGN.md) | |
| C-18 | Playback, keep awake, restore, Settings, Quit | Playback speed |
| G-01, G-02 | Unit tests; on-screen check with simulated input | A real mouse or trackpad |
| G-04 | Opens, closes, follows the fingers and returns; on-screen check with simulated input | A real trackpad |
| G-09 | One swipe per touch, wheel and momentum ignored; unit tests and on-screen check | A real trackpad |
| G-10 | Haptics are requested on expand, collapse, cycle and the notch size sliders, and can be turned off | Confirmation by feel |
| M-01, M-03, M-15 | On-screen check with a video in a real browser, 25 December 2026: title, artwork, colour and speed of the line | Apple Music |
| M-05, M-06, M-25 | Live check of the finished app with a silent player, 25 December 2026: pause, play, next, seeking, skipping, leaving after a pause. Since then the play button changes before the player answers, which only unit tests cover | The new play button with a player |
| M-07, M-09 | Commands and live streams checked live with the silent player | A real player with shuffle; a real stream |
| M-14, C-12 | Unit tests | A look at the peek on an unlocked screen with a real track change |
| M-02 | Can be limited to one app; unit tests | Following that app while another one plays |
| M-04 | Scrolls only when the title does not fit | A look at it on screen |
| M-08 | Layout and 15-second skips; unit tests | A real podcast; 15 seconds is fixed |
| M-11 | Follows a real player | |
| M-16 | macOS has a field for it, and the tag is drawn | A real explicit song |
| M-22 | Opens the app | The exact song or browser tab |
| M-24, M-26 | Unit tests; clean-up runs on real titles | Clips from a real chat app |
| G-03, G-06, G-08 | On-screen check with simulated input; swipes do nothing if the player cannot skip | A real trackpad |
| H-01, H-02 | On-screen check, 25 December 2026: shown within 60 ms, levels restored exactly, nothing shown while off | |
| H-03, H-11 | Each display reports its own changes | An external display; BetterDisplay |
| H-04 | Percentage, symbol and the line, which glides to a new level (on-screen check) | Glow and decibel colours |
| H-05, H-07, N-07 | Speed and duration controls with an example button; unit tests |  |
| H-06, H-08, H-10 | Unit tests for keys, steps and the safety stop; key actions checked on real hardware | A run with the permission granted |
| H-09 | Slow brightness drift ignored on real hardware; unit tests for headphones | Real AirPods |
| N-01, N-02, N-03 | Unit tests; battery is read correctly | Plugging in, unplugging, and a real low battery |
| N-04, N-05 | Unit tests; output changes need no permission. A real device connecting crashed Perch on 25 December 2026; fixed, with a test that reproduces it | A real device connecting to the fixed version |
| N-06 | Unit tests with made-up files | A real Focus. A scheduled Focus is not recorded where Perch reads |
| C-10 | Unit tests | A real game |
| M-20, M-21 | Setting the volume checked on real hardware; layouts drawn | Using it in the open player |
| K-01, K-03 | Unit tests with made-up events, including one followed from countdown to end by a single timer; on-screen check of the panel, choosing a day and its highlight | A real calendar, with permission |
| K-04, G-11 | Finds links from 16 call services and rejects look-alikes; unit tests | Joining a real call |
| K-05 | Fantastical's link is from its documentation. Calendar's is widely used but not documented. Notion Calendar has none, so it only opens | Those apps |
| K-06, K-07, K-09 | Unit tests; menu items | Real calendars |
| K-10 | macOS itself reports it on and off, 25 December 2026 | The Lock Screen control |
| C-15 | Month or clock when nothing is going on; unit tests and on-screen check; control in Settings | A real calendar |
| M-13 | Layout drawn | A real Focus |
| L-01, L-02, L-03, L-04, L-06, L-07 | Rules, layout and emergency exits: unit tests and a desktop rehearsal, 25 December 2026. SkyLight's layer works on 27.2.1 | **A real Lock Screen**, following [LOCK_SCREEN_TEST.md](LOCK_SCREEN_TEST.md). L-04 has no accessories yet |
| N-10 | A padlock opens on the island after unlocking, with an optional sound | Seeing it after a real unlock; the padlock while locked |
| A-01 | Uses `SMAppService`; the switch shows what macOS reports | Turning it on and logging in again |
| A-02 | Three steps, each can be skipped; appears at first start. Bluetooth was granted for real, without holding up the app | The other permissions granted, and each one refused, by a person |
| A-03 | Nine pages. A unit test fails if an option has no control or if nothing reads it, and was seen to fail | |
| A-04 | iCloud is not possible. Its replacement, a settings file, is unit tested, also with damaged files | The two file dialogs, by hand |
| C-11 | On-screen check, 25 December 2026: macOS marks the window as left out, also the second time | A screenshot and a recording. Newer tools may ignore it |
| G-12 | Unit test and on-screen check, 25 December 2026 | |
| N-09 | All 14 macOS sounds load; one sound per device | Hearing them at real events |
| X-04 | On-screen check, 25 December 2026: opening is at least a fifth faster; sound bars stay still | Low Power Mode itself |
| X-05 | Reduce Motion, from macOS or only for the island (on-screen check); Reduce Transparency, labels, adjustable scrubber; lowest text contrast 11.4:1; stronger outline with Increase Contrast | VoiceOver test, keyboard access |

## Matrix

### Core island

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| C-01 | Notch overlay | Borderless non-activating `NSPanel`; geometry from `NSScreen.safeAreaInsets` and `auxiliaryTopLeftArea`/`auxiliaryTopRightArea` | Public | None | Yes, public API | 3 | Tested |
| C-02 | Idle, compact and expanded states | Pure state machine drives one layout model | Public | None | Yes, public API | 4 | Implemented |
| C-03 | Fine-tune notch size | Offset stored per display | Public | None | Yes, public API | 3 | Tested |
| C-04 | Simulated notch | Same panel, synthetic geometry | Public | None | Yes, public API | 3 | In progress |
| C-05 | Pill shape | Second shape in the geometry provider | Public | None | Yes, public API | 5 | In progress |
| C-06 | Display selection | `NSApplication.didChangeScreenParametersNotification`; one panel per display, keyed by display UUID | Public | None | Yes, public API | 3 | In progress |
| C-07 | Clamshell support | Same screen-change event | Public | None | Yes, public API | 3 | In progress |
| C-08 | Hide in full screen | `NSWorkspace.activeSpaceDidChangeNotification`, then read the Space type from SkyLight | Private | None | Yes, private API, proven on this Mac | 3 | Tested |
| C-09 | Hide in Mission Control | `NSWindow.CollectionBehavior.transient`, documented to hide in Mission Control; must be checked on macOS 27 | Public | None | Unknown, needs a spike | 3 | In progress |
| C-10 | Hide while gaming | Full-screen front app whose `LSApplicationCategoryType` is a game | Public | None | Yes, public API | 7 | In progress |
| C-11 | Hide from screen capture | `NSWindow.sharingType = .none`; recent ScreenCaptureKit capture may ignore it | Public | None | Partial | 9 | In progress |
| C-12 | Hide while the source app is active | `NSWorkspace.didActivateApplicationNotification` | Public | None | Yes, public API | 6 | In progress |
| C-13 | Several live activities | Priority scheduler in the state machine | Public | None | Yes, public API | 4 | In progress |
| C-14 | Duo mode | Leading and trailing slots in the compact layout | Public | None | Yes, public API | 5 | In progress |
| C-15 | Idle activity choice | Lowest-priority activity | Public | None | Yes, public API | 8 | In progress |
| C-16 | Outline | Stroke tinted from artwork or theme. Sampling the screen behind the island would need Screen Recording, so it is not planned | Public | None | Partial | 5 | In progress |
| C-17 | Progressive blur and shadow | `NSVisualEffectView`/Liquid Glass with a gradient mask | Public | None | Yes, public API | 5 | Not started |
| C-18 | Menu bar item | `NSStatusItem` | Public | None | Yes, public API | 9 | In progress |

### Interaction and gestures

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| G-01 | Expand on hover | `NSTrackingArea` on our own panel | Public | None | Yes, public API | 4 | Implemented |
| G-02 | Expand on click | Mouse events on our own panel | Public | None | Yes, public API | 4 | Implemented |
| G-03 | Swipe to skip track | Two-finger `scrollWheel` events with phases; no global monitor | Public | None | Yes, public API | 6 | In progress |
| G-04 | Swipe down to expand, up to collapse | Gesture recogniser with progress and velocity | Public | None | Yes, public API | 4 | Implemented |
| G-05 | Swipe to dismiss an activity | Same recogniser | Public | None | Yes, public API | 4 | In progress |
| G-06 | Swipe to dismiss a peek | Same recogniser | Public | None | Yes, public API | 6 | In progress |
| G-07 | Cycle activities | Same recogniser; `otherMouseDown` | Public | None | Yes, public API | 4 | In progress |
| G-08 | Natural direction option | Preference | Public | None | Yes, public API | 9 | In progress |
| G-09 | One action per swipe | Ignore events without a gesture phase | Public | None | Yes, public API | 4 | Implemented |
| G-10 | Haptics | `NSHapticFeedbackManager` | Public | None | Yes, public API | 5 | In progress |
| G-11 | Option-click for the other action | Modifier flags | Public | None | Yes, public API | 8 | In progress |
| G-12 | Do not expand when inactive | Preference | Public | None | Yes, public API | 9 | Tested |

### Media

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| M-01 | System-wide Now Playing | MediaRemote read by a small helper loaded in `/usr/bin/perl`, streaming changes over a pipe | Private | None | Yes, private API, proven on this Mac | 6 | Tested |
| M-02 | Source choice | `MediaSource` protocol with a router | Mixed | Automation, for pinned apps | Yes, public API | 6 | In progress |
| M-03 | Artwork | MediaRemote data, AppleScript fallback; downsampled with ImageIO | Mixed | None | Likely, private API, reported working by others | 6 | Tested |
| M-04 | Title and artist with marquee | Core Animation, so it costs no app CPU | Public | None | Yes, public API | 6 | In progress |
| M-05 | Play, pause, next, previous | `MRMediaRemoteSendCommand` through the helper | Private | None | Likely, private API, reported working by others | 6 | Tested |
| M-06 | Progress and seeking | Position computed from timestamp and rate; no polling | Private | None | Likely, private API, reported working by others | 6 | Tested |
| M-07 | Shuffle and repeat | MediaRemote or AppleScript | Mixed | Automation | Likely, private API, reported working by others | 6 | Implemented |
| M-08 | Podcasts | Media type and supported commands from MediaRemote | Private | None | Likely, private API, reported working by others | 6 | In progress |
| M-09 | Live streams | Missing or infinite duration | Private | None | Likely, private API, reported working by others | 6 | Implemented |
| M-10 | Playback speed | MediaRemote rate command | Private | None | Likely, private API, reported working by others | 6 | Not started |
| M-11 | Waveform, simulated | `CAReplicatorLayer` in the render server | Public | None | Yes, public API | 6 | Implemented |
| M-12 | Waveform, live | Core Audio process tap plus vDSP; off by default | Public | System Audio Recording, and macOS shows its purple dot | Yes, public API | 6 | Not started |
| M-13 | Focus symbol in place of the waveform | Depends on N-06 | Mixed | See N-06 | Partial | 8 | In progress |
| M-14 | Peek on track change | State machine transient | Public | None | Yes, public API | 6 | In progress |
| M-15 | Artwork-derived colour | Core Image average plus contrast clamp, cached per track | Public | None | Yes, public API | 6 | Implemented |
| M-16 | Explicit tag | MediaRemote or Spotify script field | Mixed | Automation | Unknown, needs a spike | 6 | In progress |
| M-17 | Like or favourite | AppleScript | Public | Automation | Unknown, needs a spike | 6 | Not started |
| M-18 | Lossless and Dolby Atmos badge | No public source found | Unknown | Unknown | Unknown, needs a spike | 6 | Not started |
| M-19 | AutoMix awareness | No public source found | Unknown | Unknown | Unknown, needs a spike | 6 | Not started |
| M-20 | Output volume in the player | Core Audio default output device | Public | None | Yes, public API | 7 | In progress |
| M-21 | Output device and AirPlay | Core Audio transport type and data source | Public | None | Partial | 7 | In progress |
| M-22 | Press artwork to open the source | `NSWorkspace`, plus AppleScript for browser tabs | Public | Automation, per browser | Yes, public API | 6 | In progress |
| M-23 | Copy link and show in browser | AppleScript for the current URL | Public | Automation | Partial | 6 | Not started |
| M-24 | Ignore unsuitable sources | Filter by bundle, duration and metadata | Public | None | Yes, public API | 6 | In progress |
| M-25 | Hide after a pause | State machine timer | Public | None | Yes, public API | 6 | Tested |
| M-26 | Title clean-up | Pure string function | Public | None | Yes, public API | 6 | Implemented |

### Volume and brightness HUD

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| H-01 | Volume HUD | Core Audio property listener on the default output | Public | None | Yes, public API | 7 | Tested |
| H-02 | Brightness HUD | DisplayServices change notification | Private | None | Likely, private API, reported working by others | 7 | Tested |
| H-03 | External displays | DisplayServices for Apple displays; other brands only through BetterDisplay | Private | None | Partial | 7 | In progress |
| H-04 | Look | View options | Public | None | Yes, public API | 7 | In progress |
| H-05 | Animation speed | Animation engine | Public | None | Yes, public API | 7 | Implemented |
| H-06 | Overshoot at the limits | Needs key events, not just value changes | Public | Input Monitoring or override | Partial | 7 | In progress |
| H-07 | Duration | Preference | Public | None | Yes, public API | 7 | Implemented |
| H-08 | Replace the system HUD | Consume media keys with an event tap and apply the change ourselves | Public plus private brightness | System & App Protection Override | Partial | 7 | In progress |
| H-09 | Ignore automatic changes | Rate and pattern filter | Public | None | Partial | 7 | In progress |
| H-10 | Volume feedback sound | System sound, honouring the user's setting | Public | None | Yes, public API | 7 | In progress |
| H-11 | BetterDisplay integration | Its published notification interface | Public | None | Unknown, needs a spike | 7 | Not started |

### System notifications

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| N-01 | Charging and unplugged | `IOPSNotificationCreateRunLoopSource` | Public | None | Yes, public API | 7 | In progress |
| N-02 | Low battery | Same | Public | None | Yes, public API | 7 | In progress |
| N-03 | Low Power Mode | `NSProcessInfoPowerStateDidChange` | Public | None | Yes, public API | 7 | In progress |
| N-04 | Bluetooth connect and disconnect | `IOBluetoothDevice` connection notifications | Public | Bluetooth | Yes, public API | 7 | In progress |
| N-05 | Accessory battery | Undocumented `IOBluetoothDevice` properties | Private | Bluetooth | Likely, private API, reported working by others | 7 | In progress |
| N-06 | Focus changes | Read `~/Library/DoNotDisturb/DB` after the user picks that folder; fallback is a public Focus filter | Mixed | Folder access or Full Disk Access | Partial | 7 | In progress |
| N-07 | Notification duration | Preference | Public | None | Yes, public API | 7 | Implemented |
| N-08 | Silence macOS's own banners | No supported way found | None | n/a | Blocked | 7 | Blocked by macOS restrictions |
| N-09 | Sounds with previews | System sounds only | Public | None | Yes, public API | 9 | In progress |
| N-10 | Lock and unlock animation | `com.apple.screenIsLocked` and `screenIsUnlocked` notifications; drawing while locked depends on L-01 | Mixed | None | Likely, private API, reported working by others | 8 | In progress |

### Calendar and keep awake

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| K-01 | Event live activity | EventKit with one timer set for the next boundary | Public | Calendar | Yes, public API | 8 | In progress |
| K-02 | Time to leave | MapKit travel estimate from the event location | Public | Calendar, Location | Unknown, needs a spike | 8 | Not started |
| K-03 | Expanded month view with events | One SwiftUI drawing, with a button per day for VoiceOver | Public | Calendar | Yes, public API | 8 | In progress |
| K-04 | Join meeting | URL parsing, open in the native app | Public | Calendar | Yes, public API | 8 | In progress |
| K-05 | Open in another calendar app | URL schemes | Public | None | Yes, public API | 8 | In progress |
| K-06 | Filters | EventKit attributes | Public | Calendar | Yes, public API | 8 | In progress |
| K-07 | Dismiss and restore events | Local store | Public | None | Yes, public API | 8 | In progress |
| K-08 | Weather on empty days | See L-05 | Public | Location | Partial | 8 | Not started |
| K-09 | Lunar calendar | Foundation `Calendar` | Public | None | Yes, public API | 8 | In progress |
| K-10 | Keep awake | `IOPMAssertionCreateWithName` | Public | None | Yes, public API | 8 | Implemented |

### Lock Screen

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| L-01 | Draw on the Lock Screen | SkyLight space raised above the lock level | Private | None | Likely, private API, reported working by others | 8 | In progress |
| L-02 | Now Playing widget | L-01 plus M-01 | Private | None | Likely, private API, reported working by others | 8 | In progress |
| L-03 | Focus widget | L-01 plus N-06 | Private | See N-06 | Partial | 8 | In progress |
| L-04 | Battery and accessory widgets | L-01 plus N-01, N-05 | Private | Bluetooth | Likely, private API, reported working by others | 8 | In progress |
| L-05 | Weather widget | Keyless web service, off until enabled; WeatherKit needs a paid account | Public | Location, network | Partial | 8 | Not started |
| L-06 | Calendar widget | L-01 plus K-01; hide titles by default | Private | Calendar | Likely, private API, reported working by others | 8 | In progress |
| L-07 | Show over the screen saver | Screen saver notifications plus L-01 | Private | None | Unknown, needs a spike | 8 | In progress |

### App and settings

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| A-01 | Launch at login | `SMAppService.mainApp` | Public | None | Yes, public API | 9 | In progress |
| A-02 | Onboarding with permission steps | One step per permission, each skippable | Public | None | Yes, public API | 9 | In progress |
| A-03 | Settings window | SwiftUI pages in an AppKit window | Public | None | Yes, public API | 9 | Implemented |
| A-04 | Settings sync through iCloud | Needs a paid account; a settings export and import file replaces it | Public | Paid developer account | Not on a free Apple ID | 9 | Not started |
| A-05 | Localisation | String catalogs | Public | None | Yes, public API | 9 | Not started |
| A-06 | Updater | Not needed for a personal build | n/a | n/a | Out of scope | n/a | Not started |
| A-07 | Licensing and trial | Not needed; nothing here touches Alcove's | n/a | n/a | Out of scope | n/a | Not started |

### In your brief, but not in Alcove

| ID | Feature | Approach | API | Permission | Feasible? | Step | Status |
|---|---|---|---|---|---|---|---|
| X-01 | Timers | Local timer activity | Public | None | Yes, but not yet approved | undecided | Not started |
| X-02 | Downloads | Watch `~/Downloads` with FSEvents for partial files; exact progress varies by browser | Public | Downloads folder | Yes, but not yet approved | undecided | Not started |
| X-03 | Keyboard backlight HUD | `KeyboardBrightnessClient` | Private | None | Yes, but not yet approved | undecided | Not started |
| X-04 | Battery-friendly mode | Tie animation and waveform budgets to Low Power Mode | Public | None | Yes, public API | 9 | Implemented |
| X-05 | Accessibility options | Reduce Motion, Increase Contrast, VoiceOver, keyboard access | Public | None | Yes, public API | 9 | In progress |
| X-06 | Other apps' notifications | No supported way to read them | None | n/a | Blocked | n/a | Blocked by macOS restrictions |
| X-07 | File tray | Drag and drop shelf | Public | None | Yes, but not yet approved | undecided | Not started |
