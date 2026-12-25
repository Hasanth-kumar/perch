# Performance

Measured on a MacBook Air M2 with 8 GB, macOS 27.2.1, release build. Reproduce with `swift Scripts/measure.swift <pid> <seconds>`.

| Date | Build | State | Duration | CPU, one core | Wakeups per second | Memory |
|---|---|---|---|---|---|---|
| 25 Dec 2026 | 0.1.0, steps 2 to 4 | Idle | 180 s | 0.010 % | 0.18 | 13.4 MB |
| 25 Dec 2026 | 0.1.0, steps 2 to 4 | Two sample activities, compact | 90 s | 0.004 % | 0.10 | 13.6 MB |
| 25 Dec 2026 | Step 5 preview | Idle | 60 s | 0.003 % | 0.08 | 13.8 MB |
| 25 Dec 2026 | Step 5 preview | Edge, sample song | 5 × 15 s | 0.31 % | 1.2 | 18.5 MB |
| 25 Dec 2026 | Step 5 preview | Drawer, sample song | 5 × 15 s | 0.41 % | 1.2 | 20.0 MB |
| 25 Dec 2026 | Step 5 preview | Cover, sample song | 45 s | 0.22 % | 1.0 | 18.6 MB |
| 25 Dec 2026 | Step 5 done | Idle | 60 s | 0.003 % | 0.12 | 14.1 MB |
| 25 Dec 2026 | Step 5 done | Sample song | 4 × 15 s | 0.26 % | 1.2 | 18.7 MB |
| 25 Dec 2026 | Step 6 core | App, real video playing | 60 s | 0.030 % | 0.23 | 15.8 MB |
| 25 Dec 2026 | Step 6 core | Media helper, same video | 30 s | 0.021 % | 0.13 | 5.1 MB |
| 25 Dec 2026 | Step 7 | App, all default services, nothing playing | 60 s | 0.034 % | 0.33 | 15.8 MB |
| 25 Dec 2026 | Step 7 | Media helper, nothing playing | 20 s | 0.000 % | 0.00 | 5.2 MB |
| 25 Dec 2026 | Step 8a | App, all default services, brightness steady | 45 s | 0.035 % | 0.20 | 16.0 MB |
| 25 Dec 2026 | Step 8a | App, while automatic brightness drifts | 15 s | 0.413 % | 0.00 | 15.9 MB |
| 25 Dec 2026 | Step 9 | Settings window open, not touched | 8 s | 0.023 % | 0.37 | 43.5 MB |
| 25 Dec 2026 | Step 9 | App idle with Bluetooth on, welcome screen on another desktop | 5 × 8 s | below 0.003 % | below 0.13 | 28.6 MB |
| | **Target** | Idle | | below 1 % | as few as possible | below 100 MB |

Notes:

- The meter was checked against a busy loop, which read 99.98 %.
- A full-screen app was in front during both runs, so the island was hidden. Repeat with the desktop in front.
- These are the figures for an app with no media, system or calendar services. Expect them to rise as those arrive.
- An earlier 45 s run of Drawer read 2.56 % with a memory peak of 57.9 MB. It did not repeat, and the island probably opened under the pointer during it.
- The media rows were measured with a 38-minute video playing in a browser. A long track redraws less often: once every 9 seconds here, against about once a second for a song.
- Automatic brightness can send about 50 tiny changes a second. Until step 8a each one woke the main thread, which cost 1.72 % and broke the 1 % target. The step 7 row missed it, because the screen was locked at the time. Changes are now judged where they arrive.
- Frame timing while opening and closing the player ten times, three runs: 3 of 2,048 frames late, slowest 122.6 ms. This is the app's side only, at 60 Hz. Reproduce with `Scripts/check.sh --frames`.
- The calendar stuttered on almost every opening until the polish round of 25 December 2026. Its month was 42 buttons, built and then laid out again for every frame. It is now one drawing at its final size. Optimised builds, ten openings and closings, two runs each, app's side only:

  | | Late frames | Slowest |
  |---|---|---|
  | Calendar before | 17 of 654, 16 of 662 | 60.6 ms, 55.5 ms |
  | Calendar after | 7 of 671, 3 of 676 | 30.5 ms, 36.2 ms |
  | Player before | 0 of 679, 0 of 682 | 22.0 ms, 24.7 ms |
  | Player after | 1 of 678, 0 of 679 | 25.1 ms, 24.1 ms |

  Reproduce with `Scripts/check.sh --frames-only`.
- Saving a setting used to write all 55 values, and macOS reported each one, so Perch read everything back 55 times per slider step. It now writes only what changed and ignores its own reports.
- The line in the open player now redraws several times a second instead of once. Its cost has not been measured. It stops when the island closes.
- Not measured yet: true frame rate, expanded state, WindowServer cost, energy, and long runs. Frame rate and energy need Xcode Instruments.
