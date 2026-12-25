# Implementation plan

Twelve steps, following the order in the brief. Each ends in something that runs. Feature IDs refer to [FEATURE_PARITY_MATRIX.md](FEATURE_PARITY_MATRIX.md).

## Every step ends the same way

1. The project builds with no errors or new warnings.
2. All tests pass.
3. Idle CPU, wakeups and memory are measured and written down.
4. The parity matrix is updated, following its rules for *Implemented* and *Tested*.
5. New limitations are documented.

## Steps

**Current position, 25 December 2026:** the parts of steps 2 to 4 that do not need Xcode are built. The open items are the Xcode project, real-input checks and an external display. Step 5 is built with the look you chose, described in [DESIGN.md](DESIGN.md). Its Instruments measurement waits for Xcode. The core of step 6 is built. Still to do there: live waveform, likes, copy link, playback speed, and the Lossless, Atmos and AutoMix badges. Step 7 is built, apart from BetterDisplay support and the glow and decibel styles. What it still needs is real hardware: a charger, headphones, a Focus, and the key permission. Step 8a is built except time to leave and weather, which both need your location and the internet, and will be built together. Step 8b is written and rehearsed, and waits for its real test.

Step 9 is built. Open there: a login with the login item on, each permission granted and refused by a person, translations (A-05), and playback speed in the menu.

| Step | Builds | Done when | Needs |
|---|---|---|---|
| **1. Research** | These five documents | You have reviewed them | Written; three of four decisions made |
| **2. Architecture** | Xcode project, empty modules, test targets, signing | An empty app launches and tests run | **Xcode installed by you**. Packages, app and tests already build without it |
| **3. Core window** | C-01, C-03, C-04, C-06 to C-09 | The island sits exactly on the notch, survives full screen, Spaces, sleep and display changes, and passes clicks through | |
| **4. State and gestures** | C-02, C-13, G-01, G-02, G-04, G-05, G-07, G-09 | Every transition is unit tested; 1,000 random event sequences never leave it stuck | |
| **5. Animation and look** | C-05, C-14, C-16, C-17, G-10 | Transitions hold 60 fps in Instruments; Reduce Motion works; you have approved the design | Your design approval |
| **6. Media** | All M features, C-12, G-03, G-06 | Apple Music and a browser both work; helper crash recovers; media off means no helper process | Spotify, if you want it tested |
| **7. System** | All H and N features, C-10 | HUD, power and Bluetooth work on real events; volume safety stop is tested | macOS 27.3 for permission tests; a Bluetooth device |
| **8a. Live activities** | All K features, C-15, G-11, M-13 | Calendar changes appear without polling; countdowns are right after sleep | Calendar access |
| **8b. Lock Screen** | L-01 to L-07, N-10 | Safeguards tested first; 50 lock and unlock cycles without a problem | Remote Login on; a second device |
| **9. Settings** | A-01 to A-05, C-11, C-18, G-08, G-12, N-09, X-04, X-05 | Every setting takes effect at once; onboarding works with every permission denied | |
| **10. Testing** | Full manual test script | Every scenario in the brief has a dated result | External display |
| **11. Performance** | Profiling and fixes | Results recorded against each target, met or not | Xcode Instruments |
| **12. Packaging** | Signed app, disk image, README | Clean install works on this Mac | |

## Experiments to run early

These are cheap to answer and could change the plan. Each is a throwaway test, not product code.

| Question | Before step | If the answer is no |
|---|---|---|
| Does the helper deliver artwork, commands and live updates on 27.2.1 and 27.3? | 6 | **Answered: yes on 27.2.1.** 27.3 is untested |
| Does the public "hide in Mission Control" window option work at our window level? | 3 | **Answered:** the island hides either way |
| Can a user-picked folder give access to Focus data on macOS 27? | 7 | Use Focus filters |
| Do brightness change notifications arrive without a permission? | 7 | **Answered: yes**, within 15 ms |
| Can Lossless, Atmos or AutoMix be detected? | 6 | **Partly answered:** MediaRemote has an audio format controller and a "track is in transition" field. Both need Apple Music playing to try |
| Does a Lock Screen window appear, and leave the password field usable? | 8b | **Half answered:** the layer works on the desktop. The rest needs the [real test](LOCK_SCREEN_TEST.md) |

## Main risks

| Risk | Likelihood | Impact | Response |
|---|---|---|---|
| Apple closes the Now Playing route | Medium | High | Fallback source built in step 6, not later |
| Lock Screen work locks you out | Low with safeguards | High | Safeguards first; last feature built |
| HUD replacement causes a volume jump | Low | High | Off by default; safety stop; never touch Control Center |
| macOS 27.3 permission rules keep changing | High | Medium | Default features need no permission |
| Idle targets missed | Medium | Medium | Measure at every step, not only in step 11 |

## Out of scope

- Alcove's code, artwork, sounds, 3D models, name and licensing system.
- App Store distribution, an updater and a licence system.
- iCloud settings sync, which a free Apple ID cannot use.
- Timers, keyboard backlight, downloads and a file tray, unless you ask for them.
- Silencing macOS's own banners, and showing other apps' notifications. Both are blocked.
