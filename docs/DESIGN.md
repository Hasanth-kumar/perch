# Design

The island's look, chosen on 25 December 2026 from three candidates ([comparison](design/looks.png)).

![Every state](design/states.png)

## The idea

The notch is hardware with no pixels in the middle of the island, so anything drawn behind it is lost. Edge puts the information on the outline instead. The lower contour is the only meter: it shows song position, volume and charge, it runs under the camera where it can be seen, and dragging along it moves through the song.

## Rules

- **Nothing behind the camera.** An automatic check draws every state and fails if a pixel is lit there.
- **One meter.** No other progress bars or sliders. In the player, pressing the sound output turns the same line into the volume.
- **Black throughout**, to join the notch. In dark mode a thin outline keeps the edge visible.
- **Colour means something.** It comes from the artwork, or marks charging and low battery.
- **The space beside the camera is used.** The month's name sits there. The day's heading does not fit, so it stays above its events.
- **SF Pro**, with fixed-width digits so numbers do not jump. Secondary text is stronger than the system default.
- **No shadows, cards or other decoration.**

## Measurements

| State | Added each side | Added below | Corner |
|---|---|---|---|
| Music | 36 pt | 7 pt | 15 pt |
| Two activities | 62 pt | 7 pt | 15 pt |
| Activity without music | 50 pt | 0, or 7 pt with progress | 12 or 15 pt |
| New song, or an event starting | 116 or 134 pt | 7 pt | 15 pt |
| Volume, charge and other events | 54 pt | 9 pt | 16 pt |
| Events with a name, such as headphones | 134 pt | 9 pt | 16 pt |
| Opened with music | 100 pt | 112 pt | 28 pt |
| Opened without music | 100 pt | 56 pt, or 80 pt with an activity below the time | 26 pt |
| Opened with the calendar | 134 pt | 156 pt | 28 pt |

Lowest text contrast in the open player is 11.4:1. The usual minimum is 4.5:1.

## Motion

- The artwork is one view that grows and moves, so it glides from the small state to the open one.
- During a swipe the island bends up to 42 % of the way to where the swipe leads, and returns if the fingers go back. It asks the state machine what the swipe would do, so it never hints at something that will not happen.
- Words appear just after the shape starts to open, and leave before it closes. They are complete after 0.17 s.
- The island closes 0.15 s after the pointer leaves. A click opens it on the press, not on the release.
- What changes in place moves there: a level glides, a title fades, the play button turns. It never jumps.
- The play button changes on the press. If the player has not agreed within 1.5 s, the island goes back to what the player says.
- Controls and calendar days gain 15 % white under the pointer. No other hover effects.
- In the open player the line advances by a quarter of a point at a time, which looks continuous.
- Reduce Motion removes springs, following and the moving waveform.

## Options

All of these are on the Island page of Settings.

| Key | Values | Default |
|---|---|---|
| `outline` | `automatic` (dark mode or Increase Contrast), `always`, `tinted`, `never` | `automatic` |
| `showTwoActivities` | true, false | true |
| `notchlessStyle` | `notch`, `pill` | `notch` |
| `hideIdleWithoutNotch` | true, false | false |

## Settings and welcome screen

![Settings pages and the welcome screen](design/settings.png)

- Standard macOS controls only, because settings should feel like part of the Mac. The island itself is the preview: every change shows there at once, and **Show Example** plays a level or a notice.
- A switch that needs a permission never looks on after macOS has refused. It says what is missing and offers the way there.
- The welcome screen has three steps, and each can be skipped.
- An option without an effect is not offered. `SettingsCatalog` lists those left out, with the reason.

## Decided against

**Alcove's progressive blur (C-17).** Edge already separates itself with solid black and an outline. A blur would add work for WindowServer all the time the island is open, and it would block clicks around it.
