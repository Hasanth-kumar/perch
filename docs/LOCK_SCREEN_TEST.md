# Testing the Lock Screen widgets

**Status:** built and rehearsed on the desktop. **Never yet shown on a real Lock Screen.** Perch does not offer the feature, and starting it normally cannot turn it on.

Alcove's developer was locked out of his Mac four times while building the same feature. This page is how to avoid that.

![The widgets in place, over a stand-in Lock Screen](design/lock.png)

## What protects you

| Safeguard | Checked by |
|---|---|
| Needs a special start *and* a setting. Without the first, the code that reaches the Lock Screen is not even created | Unit tests |
| Shown only while every one of eight conditions holds | All 256 combinations |
| Never in the top 28 % or bottom 36 % of the screen | Thousands of screen sizes; 1,890 points around the password field on this Mac |
| Cannot take the keyboard, and only the player takes clicks | Desktop rehearsal |
| Disappears after 15 seconds during tests | Desktop rehearsal |
| If Perch freezes, a separate thread ends it within about 3.5 seconds, and macOS removes its windows | A test copy frozen on purpose |
| If macOS never reports the unlock, they notice by themselves within about a second | Desktop rehearsal |
| If Perch ends while they are up, the feature is off at the next start | A test copy killed on purpose |

Repeat the rehearsal at any time. It never touches the Lock Screen:

```bash
Scripts/check.sh --lock-rehearsal
```

## Before the first real test

1. In System Settings, under General > Sharing, turn on **Remote Login**.
2. On a second device, connect to this Mac with an SSH app and keep the connection open. The address is shown beside Remote Login.
3. On that device, type this and leave it ready, without pressing Return:

```bash
pkill -x Perch
```

4. Save your work in all apps.

If everything else fails, holding the power button for ten seconds restarts the Mac. Perch does not start by itself, so the Mac comes back normal.

## The test

From the project folder:

```bash
pkill -x Perch; defaults write local.perch showLockScreen -bool true
```

```bash
open dist/Perch.app --args --arm-lock-screen
```

Play something, lock with Control-Command-Q, and check:

| # | Check | Result |
|---|---|---|
| 1 | The widgets appear between the clock and your picture, covering neither | |
| 2 | They disappear after 15 seconds | |
| 3 | Typing goes to the password field straight away, before and after clicking the player | |
| 4 | The password unlocks the Mac, and nothing stays on the desktop | |
| 5 | Touch ID unlocks the Mac | |
| 6 | Play and pause work from the Lock Screen | |
| 7 | They stay away during the screen saver, and after the display sleeps and wakes | |
| 8 | Pressing Return on the second device removes them at once | |
| 9 | After check 8, starting Perch again shows the feature turned off | |

Then turn it off again:

```bash
defaults write local.perch showLockScreen -bool false
```

The plan asks for 50 clean lock and unlock cycles before Perch offers this in its settings.

## What the rehearsal found

- The watchdog did nothing at first, because it was freed from memory. It now keeps itself alive while it is needed.
- SkyLight's functions return the same number whether they work or not, so Perch ignores it. That they work was confirmed by window order: a window at the lowest level moved in front of one at the screen saver level.
