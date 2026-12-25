# Feature inventory

What Alcove does, according to public sources, as of 25 December 2026 (version 1.7.11, released 17 December 2026).
It lists 108 features: 102 verified, 4 assumption, 2 reported.
[FEATURE_PARITY_MATRIX.md](FEATURE_PARITY_MATRIX.md) uses the same IDs to track how each one will be built and its status.

## How to read the evidence column

- **Verified**: stated by Alcove's own site, FAQ or changelog. The numbers are the releases that added or clearly describe it.
- **Reported**: stated by a third party only.
- **Assumption**: my inference, or a statement that I could not find something.

"Verified" means Alcove says it does this. I have not run Alcove, so exact timings, layouts and default values are not verified for any feature.

## Method and limits

- Sources were the website, FAQ, privacy page, all 55 changelog entries, a developer interview, a video review transcript and competitor comparisons.
- I did not download, run, decompile or inspect Alcove. One public gist is described as code used in Alcove; I did not open it, because it may come from disassembly.
- Two sources could not be read: my tools could not open the Lifehacker review or the Reddit threads. Alcove's Discord was not consulted.
- Two comparison pages are written by competitors (Droppy and Seam). I used them only for what Alcove lacks.

## Features

### Core island

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| C-01 | Notch overlay | Black surface that matches the camera housing and grows out of it | Verified (1.0) |
| C-02 | Idle, compact and expanded states | Rests as the bare notch, widens for an activity, opens into a panel | Verified (1.0+) |
| C-03 | Fine-tune notch size | User nudges height and width, with haptic ticks | Verified (1.0.2, 1.1.0, 1.3.7) |
| C-04 | Simulated notch | Draws a notch on displays that have none; can be forced on or hidden when idle | Verified (1.1.0, 1.7.1) |
| C-05 | Pill shape | Floating pill alternative for displays without a notch | Verified (1.7.0) |
| C-06 | Display selection | Preferred display, all displays, or the display with the active full-screen app | Verified (1.1.0, 1.6.5, 1.7.3) |
| C-07 | Clamshell support | Moves correctly when the lid closes or opens | Verified (1.2.0, 1.3.7) |
| C-08 | Hide in full screen | Steps aside for full-screen apps; expanding stays possible | Verified (1.6.13, 1.3.7) |
| C-09 | Hide in Mission Control | Optional; Alcove shipped, pulled and rebuilt this several times | Verified (1.6.6, 1.3.9) |
| C-10 | Hide while gaming | Optional | Verified (1.7.3) |
| C-11 | Hide from screen capture | Optional | Verified (1.2.2) |
| C-12 | Hide while the source app is active | No media island while its player is in front | Verified (1.2.0, 1.2.2) |
| C-13 | Several live activities | Activities queue; the user cycles between them | Verified (1.5.0) |
| C-14 | Duo mode | Two activities visible at once | Verified (1.7.0) |
| C-15 | Idle activity choice | User picks what shows when nothing is happening | Verified (1.6.0) |
| C-16 | Outline | Contrast, coloured and compact outlines so the notch reads on dark content | Verified (1.7.5, 1.7.6) |
| C-17 | Progressive blur and shadow | Soft edge below the expanded island | Verified (1.6.14, 1.7.4) |
| C-18 | Menu bar item | Playback controls, source choice, speed, settings | Verified (1.2.2, 1.3.6) |

### Interaction and gestures

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| G-01 | Expand on hover | With adjustable delay | Verified (1.1.0) |
| G-02 | Expand on click | With a press animation | Verified (1.1.0, 1.7.3) |
| G-03 | Swipe to skip track | Works compact, expanded and during a peek | Verified (1.2.2, 1.2.6) |
| G-04 | Swipe down to expand, up to collapse | Follows the finger, reversible mid-swipe | Verified (1.2.3, 1.2.6) |
| G-05 | Swipe to dismiss an activity | Dismissed activities can be restored | Verified (1.2.1, 1.7.0) |
| G-06 | Swipe to dismiss a peek |  | Verified (1.6.0) |
| G-07 | Cycle activities | Swipe down when expanded, or middle-click | Verified (1.6.5, 1.6.15) |
| G-08 | Natural direction option | Applies to skip swipes only | Verified (1.1.0, 1.2.1) |
| G-09 | One action per swipe | Threshold plus momentum rejection; mouse wheels ignored | Verified (1.6.6, 1.7.3) |
| G-10 | Haptics | Trackpad ticks at thresholds | Verified (1.1.0, 1.2.0) |
| G-11 | Option-click for the other action | For example open instead of join | Verified (1.5.1, 1.6.2) |
| G-12 | Do not expand when inactive | Optional | Verified (1.2.6) |

### Media

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| M-01 | System-wide Now Playing | Any app or browser tab | Verified (1.1.0, 1.2.6) |
| M-02 | Source choice | Automatic, or pin Apple Music, Spotify or system | Verified (1.1.0, 1.3.6) |
| M-03 | Artwork | Cross-fade between tracks; fallback when missing or black | Verified (1.7.3, 1.6.15) |
| M-04 | Title and artist with marquee | Scrolls only when text does not fit | Verified (1.0.1, 1.1.0) |
| M-05 | Play, pause, next, previous |  | Verified (1.2.1, 1.2.2) |
| M-06 | Progress and seeking | Draggable; optional total or remaining time | Verified (1.2.0, 1.3.8) |
| M-07 | Shuffle and repeat | Including repeat one | Verified (1.2.0, 1.7.3, 1.7.7) |
| M-08 | Podcasts | Skip buttons instead of track buttons | Verified (1.2.0, 1.2.6) |
| M-09 | Live streams | Live label, no seeking | Verified (1.2.0, 1.4.0) |
| M-10 | Playback speed |  | Verified (1.3.6, 1.7.9) |
| M-11 | Waveform, simulated | Animated bars tinted from the artwork | Verified (1.0.1, 1.7.0) |
| M-12 | Waveform, live | Follows the actual sound | Verified (1.7.3) |
| M-13 | Focus symbol in place of the waveform |  | Verified (1.7.3, 1.7.4) |
| M-14 | Peek on track change | Brief title reveal | Verified (1.2.0) |
| M-15 | Artwork-derived colour | With a minimum contrast | Verified (1.2.1, 1.7.4) |
| M-16 | Explicit tag |  | Verified (1.6.15, 1.7.7) |
| M-17 | Like or favourite | Spotify and Apple Music | Verified (1.7.3, 1.7.7) |
| M-18 | Lossless and Dolby Atmos badge |  | Verified (1.7.0) |
| M-19 | AutoMix awareness |  | Verified (1.7.8) |
| M-20 | Output volume in the player | Slider and mute; affects output only | Verified (1.3.6, 1.3.7) |
| M-21 | Output device and AirPlay | Names and icons for many device types | Verified (1.7.9, 1.6.4) |
| M-22 | Press artwork to open the source | Goes to the song, playlist or browser tab | Verified (1.2.0, 1.7.9) |
| M-23 | Copy link and show in browser | Apple Music, Spotify, YouTube, YouTube Music | Verified (1.2.6, 1.2.7, 1.6.4) |
| M-24 | Ignore unsuitable sources | Unsuitable sources do not take over; Alcove does not publish its rules | Verified (1.3.6, 1.6.0) |
| M-25 | Hide after a pause | Idle timeout | Verified (1.6.0, 1.7.8) |
| M-26 | Title clean-up | Hides extras such as remaster notes | Verified (1.1.0) |

### Volume and brightness HUD

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| H-01 | Volume HUD |  | Verified (1.0.1) |
| H-02 | Brightness HUD |  | Verified (1.2.2) |
| H-03 | External displays | Shows on the affected display; Control plus brightness targets the other one | Verified (1.6.3, 1.6.13, 1.7.6) |
| H-04 | Look | Percentage, label, glow, decibel colouring, device symbol | Verified (1.0.1, 1.0.3, 1.2.2) |
| H-05 | Animation speed | Smooth, fast or instant | Verified (1.2.3) |
| H-06 | Overshoot at the limits | Small stretch when already at 0 or 100 | Verified (1.6.6) |
| H-07 | Duration |  | Verified (1.1.0) |
| H-08 | Replace the system HUD | Only one HUD on screen | Verified (1.3.2, 1.7.10) |
| H-09 | Ignore automatic changes | No HUD for adaptive brightness or AirPods volume adjustment | Verified (1.2.3, 1.3.7) |
| H-10 | Volume feedback sound |  | Verified (1.7.8) |
| H-11 | BetterDisplay integration |  | Verified (1.6.4 to 1.6.6) |

### System notifications

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| N-01 | Charging and unplugged |  | Verified (1.6.0) |
| N-02 | Low battery | Threshold and sound | Verified (1.2.2, 1.2.3) |
| N-03 | Low Power Mode |  | Verified (1.3.2) |
| N-04 | Bluetooth connect and disconnect | Device-specific symbol | Verified (1.0.2, 1.2.3) |
| N-05 | Accessory battery | Level on connection, and a low warning | Verified (1.1.0, 1.2.3) |
| N-06 | Focus changes | Name and symbol, including custom ones | Verified (1.1.0, 1.7.7) |
| N-07 | Notification duration |  | Verified (1.1.0) |
| N-08 | Silence macOS's own banners | Focus and connection banners; Alcove itself withdrew this in 1.7.9 | Verified (1.7.8, 1.7.9) |
| N-09 | Sounds with previews |  | Verified (1.2.2, 1.2.4) |
| N-10 | Lock and unlock animation | Padlock in the island, optional sounds | Verified (1.0.3, 1.2.1, 1.2.6) |

### Calendar and keep awake

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| K-01 | Event live activity | Countdown and in-progress | Verified (1.4.0) |
| K-02 | Time to leave |  | Verified (1.4.1) |
| K-03 | Expanded month view with events | Event dots, split multi-day events | Verified (1.6.0, 1.6.4, 1.7.3) |
| K-04 | Join meeting | Finds the call link in an event | Verified (1.6.0, 1.7.3) |
| K-05 | Open in another calendar app | Fantastical, Notion Calendar | Verified (1.6.4, 1.6.5) |
| K-06 | Filters | Per calendar, declined, subscribed | Verified (1.4.1, 1.5.0) |
| K-07 | Dismiss and restore events |  | Verified (1.6.4) |
| K-08 | Weather on empty days |  | Verified (1.6.9, 1.6.10) |
| K-09 | Lunar calendar |  | Verified (1.7.3) |
| K-10 | Keep awake | Timed, also from the Lock Screen | Verified (1.3.6, 1.4.0, 1.5.0) |

### Lock Screen

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| L-01 | Draw on the Lock Screen | Foundation for everything below | Verified (1.3.0) |
| L-02 | Now Playing widget | Controls, volume, styles, offset | Verified (1.3.0, 1.5.0) |
| L-03 | Focus widget |  | Verified (1.3.0) |
| L-04 | Battery and accessory widgets | Time to empty | Verified (1.3.6, 1.5.0) |
| L-05 | Weather widget | Conditions, precipitation, unit | Verified (1.3.2, 1.4.0) |
| L-06 | Calendar widget |  | Verified (1.3.8) |
| L-07 | Show over the screen saver | Optional | Verified (1.5.0) |

### App and settings

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| A-01 | Launch at login |  | Verified (1.0.1) |
| A-02 | Onboarding with permission steps |  | Verified (1.2.0, 1.7.0) |
| A-03 | Settings window | Grouped tabs, opens when the app is launched twice | Verified (1.2.0+) |
| A-04 | Settings sync through iCloud |  | Verified (1.2.6) |
| A-05 | Localisation |  | Verified (1.3.8) |
| A-06 | Updater |  | Verified (1.0.2+) |
| A-07 | Licensing and trial |  | Verified (1.0.3) |

### In your brief, but not in Alcove

| ID | Feature | Behaviour | Evidence |
|---|---|---|---|
| X-01 | Timers | Reviews say Alcove has none | Reported |
| X-02 | Downloads | Not found in any Alcove source | Reported |
| X-03 | Keyboard backlight HUD | Not found in any Alcove source | Assumption |
| X-04 | Battery-friendly mode | Not found as a setting | Assumption |
| X-05 | Accessibility options | No dedicated settings documented | Assumption |
| X-06 | Other apps' notifications | Alcove's notifications are system events, not mirrored app alerts | Assumption |
| X-07 | File tray | Announced by Alcove more than once, not in any release up to 1.7.11 | Verified (1.3.8, 1.7.3) |

## Removed or withdrawn by Alcove

These were in earlier versions. They are not parity targets.

| Feature | Fate |
|---|---|
| Artwork glare effect | Added 1.2.8, removed "temporarily" in 1.5.0 |
| Clear artwork | Added 1.5.0, removed 1.7.3 |
| Greyscale artwork, artwork opacity and accent colour options | Removed in 1.6.9 and 1.6.13 |
| Waveform style options | Removed in 1.7.0 |
| "Disable in full screen" | Replaced by hide in full screen in 1.6.13 |
| Hide menu bar icon | Removed in 1.6.2; macOS 26 has its own setting |
| System banner suppression | Removed in 1.7.9, described as needing a rework |

## Edge cases the changelog reveals

Alcove needed fixes for each of these, so each becomes a test case here.

- **Media**: missing or black artwork, empty titles, zero or missing duration, player quitting mid-track, Apple Music relaunching itself because a script addressed it, wrong app taking over, rapid skipping.
- **HUD**: volume at 0 not muting, changes made by AirPods or adaptive brightness, output device switching while adjusting, key-repeat floods.
- **State**: stuck expanded after hover, notification arriving while expanded, swipe reversed midway, activity restored after full screen, state after unlock.
- **Displays**: custom resolutions, menu bar hidden, clamshell, displays appearing on wake.
- **Lock Screen**: screen saver, several user accounts, guest account, waking without unlocking.
- **Performance**: colour extraction, Focus reading, progress timers, calendar filtering and trial countdowns each caused high CPU at some point.

## Sources

- [Alcove website](https://tryalcove.com/), [changelog](https://tryalcove.com/changelog), [FAQ](https://tryalcove.com/faqs), [privacy policy](https://tryalcove.com/privacy)
- [Interview with Alcove's developer](https://medium.com/@teslathewest/the-story-behind-alcove-macos-dynamic-island-app-dadb5d97e8b0), July 2025
- [Video review by Yabluko](https://www.youtube.com/watch?v=PP9pQRRCtYw), June 2026
- Competitor comparisons: [Seam](https://getseam.app/blog/alcove-alternatives), [Droppy](https://getdroppy.app/blog/alcove-vs-notchnook-vs-droppy)
