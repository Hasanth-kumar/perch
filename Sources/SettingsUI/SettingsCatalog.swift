/// Preferences without a control, and why. A test checks that every other one has a control.
public nonisolated enum SettingsCatalog {
    public static let notOffered: [String: String] = [
        "hideInMissionControl": "macOS hides the island there whatever this says",
        "showLockScreen": "Not tested on a real Lock Screen yet",
        "lockShowsMedia": "Part of the Lock Screen",
        "lockShowsBattery": "Part of the Lock Screen",
        "lockShowsCalendar": "Part of the Lock Screen",
        "lockShowsEventTitles": "Part of the Lock Screen",
        "lockShowsFocus": "Part of the Lock Screen",
        "lockShowsOverScreenSaver": "Part of the Lock Screen",
    ]
}
