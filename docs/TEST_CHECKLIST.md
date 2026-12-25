# Perch test checklist

About 15 minutes. Items 1 to 6 matter most, and 7 to 12 are optional. Note each result here, or just write it in the chat.

**Before you start:** look for the capsule icon in the menu bar. **Settings…** is in its menu. If the icon is missing, open Perch with this command, run from the project folder:

```bash
open dist/Perch.app
```

**If the icon disappears during a test,** Perch has crashed. Note what you had just done, open it again and go on.

## 1. Bluetooth device (macOS asks for permission)

- **Do:** Start with your headphones or other device disconnected. In Settings, under **Permissions**, turn on **Bluetooth** and allow it. Connect the device, wait 10 seconds, then disconnect it.
- **Should happen:** The island shows the device's name with "Connected" or its battery level, and later "Disconnected". The capsule icon stays. An earlier build crashed here.
- **Result:** ☐ works ☐ went wrong:

## 2. Trackpad

- **Do:** Rest the pointer on the notch until it opens. Leave it there and swipe up with two fingers, swipe down, swipe up, then click. Move the pointer away.
- **Should happen:** It opens, closes, opens, closes, opens, and closes when you leave. You feel a light tap each time you open or close it with your fingers on the trackpad.
- **Result:** ☐ works ☐ went wrong:

## 3. A real song

- **Do:** Play an album in Apple Music, or Spotify if you have it. Open the island. Use its pause, play and next buttons, and drag the line along its bottom edge. Then swipe left and right on it with two fingers.
- **Should happen:** Artwork, title and artist are right. The buttons work, and the song continues from where you drag the line. Swiping left plays the next song. Swiping right goes back, or restarts the song. macOS should not ask for anything; note it if it does.
- **Result:** ☐ works ☐ went wrong:

## 4. Charger

- **Do:** Plug in the charger, wait 5 seconds, then unplug it.
- **Should happen:** A bolt with the battery percentage, then a battery symbol with the percentage. A plug instead of a bolt is fine: it means connected but not charging.
- **Result:** ☐ works ☐ went wrong:

## 5. Calendar (macOS asks for permission)

- **Do:** Under **Permissions**, turn on **Calendar** and allow full access. In the Calendar app, add an event that starts in 15 minutes. Stop any music, wait 30 seconds, look at the notch, then open the island.
- **Should happen:** Beside the notch, a calendar symbol and a countdown such as "15m". Opened, this month and today's events, the same as in Calendar. Delete the test event afterwards.
- **Result:** ☐ works ☐ went wrong:

## 6. Opening at login

- **Do:** Note your results and save your work first, because logging out closes every app, including Claude. Under **General**, turn on **Open Perch when I log in**. If a line below it asks you to allow Perch in System Settings, do that. Log out and in again.
- **Should happen:** The capsule icon comes back by itself.
- **Result:** ☐ works ☐ went wrong:

## Optional

| | Do | Should happen | Result |
|---|---|---|---|
| 7. Focus (asks for a folder) | Under **Permissions**, turn on **Focus**. In the window that opens, click **Allow** without choosing anything else. Turn Do Not Disturb on, then off. | The switch stays on. The island shows the Focus with "On", then "Off". | |
| 8. Volume and brightness keys (macOS asks for a broad permission) | Take off your headphones and set the volume low. Under **Volume & Brightness**, turn on **Replace the macOS display** and allow it. Press the volume and brightness keys. Turn it off again if you don't want to keep it. | Only the island shows the level, not macOS. Each press moves it one step. | |
| 9. Sound | Under **Notices & Sounds**, in **Sounds**, choose one for **Charging**. Plug in the charger. | You hear it when you choose it, and again when you plug in. | |
| 10. Screenshot | Play a song. Under **General**, turn on **Hide from screenshots and recordings**. Press Shift-Command-3, then turn it off again. | The island is on the screen but not in the picture. | |
| 11. Settings file | Under **General**, click **Export…** and save. Switch **Hide while a game is in front**, then click **Import…** and choose the file. | The switch goes back to how it was. | |
| 12. External display | Under **General**, set **Display** to **All displays**. Connect the display, then unplug it. Set it back to **Automatic**. | The island also appears at the top of that display, and stays on the MacBook after you unplug. | |
