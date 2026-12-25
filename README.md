# Perch

A native macOS island around the notch, inspired by what Alcove does and written from scratch. "Perch" is a placeholder name.

**Status:** early. The notch window, design, gestures, Now Playing, volume, brightness, battery, devices, calendar, keep awake and settings work. Lock Screen widgets are written but switched off until they are tested. Weather does not exist yet. See the [parity matrix](docs/FEATURE_PARITY_MATRIX.md).

## Requirements

- macOS 26 or later
- Xcode 27, or the Command Line Tools for everything except profiling

## Build and run

Run every command here from the project folder.

```bash
Scripts/build-app.sh
```

```bash
open dist/Perch.app
```

Hover over the notch or click it to expand. Quit from the capsule icon in the menu bar.

It hides behind full-screen apps. To see it there too:

```bash
open dist/Perch.app --args --preview
```

The capsule icon in the menu bar has playback controls, keep awake and settings.

| Gesture | Result |
|---|---|
| Hover or click | Expand |
| Two-finger swipe down | Expand, then switch activity |
| Two-finger swipe up | Collapse, or dismiss when already small |
| Two-finger swipe left or right | Next or previous track |
| Middle click | Switch activity |

## Test

```bash
Scripts/test.sh
```

```bash
Scripts/check.sh
```

The first runs the unit tests. The second checks the real window on your screen. Adding `--full-screen --mission-control` to the second also tests those, and takes over the screen for about 25 seconds.

To test media controls, pause anything that is playing and run:

```bash
Scripts/check.sh --media
```

It uses a player that makes no sound, and does nothing if something else is playing. For volume and brightness, which it changes by about 1 % and puts back:

```bash
Scripts/check.sh --system
```

## Permissions

None are needed for the island, media, volume, brightness, battery or sound output changes. Four extras ask first, and are off until you turn them on in Settings, under **Permissions**:

- **Calendar**. Perch reads events and never changes them
- **Bluetooth**, for all devices, with battery levels
- **Focus**
- **Volume and brightness keys**, to replace the macOS display

Without a signing certificate, macOS forgets these after every rebuild.

## Settings

Choose **Settings…** in the menu bar item, or open Perch again while it is running. Changes take effect at once. You can export them to a file and import it on another Mac.

![Settings](docs/design/settings.png)

## Documents

- [Feature inventory](docs/FEATURE_INVENTORY.md)
- [Parity matrix](docs/FEATURE_PARITY_MATRIX.md)
- [Design](docs/DESIGN.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Implementation plan](docs/IMPLEMENTATION_PLAN.md)
- [Technical limitations](docs/TECHNICAL_LIMITATIONS.md)
- [Performance](docs/PERFORMANCE.md)
- [Lock Screen test](docs/LOCK_SCREEN_TEST.md)
