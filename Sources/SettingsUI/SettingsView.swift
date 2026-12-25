import AppCore
import IslandCore
import NotchGeometry
import Preferences
import SwiftUI

public struct SettingsView: View {
    @Bindable var model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: Binding { model.page } set: { if let page = $0 { model.page = page } }) { page in
                Label(page.title, systemImage: page.symbol).tag(page)
            }
            .toolbar(removing: .sidebarToggle)
            // The width alone is ignored in a hosted window, which cut off the longer names.
            .frame(minWidth: 210)
            .navigationSplitViewColumnWidth(min: 210, ideal: 210, max: 260)
        } detail: {
            Form { PageContent(model: model) }
                .formStyle(.grouped)
                .navigationTitle(model.page.title)
        }
        .frame(minWidth: 680, idealWidth: 720, minHeight: 460, idealHeight: 560)
    }
}

struct PageContent: View {
    @Bindable var model: SettingsModel

    var body: some View {
        switch model.page {
        case .general: GeneralPage(model: model)
        case .island: IslandPage(model: model)
        case .gestures: GesturesPage(model: model)
        case .media: MediaPage(model: model)
        case .levels: LevelsPage(model: model)
        case .notices: NoticesPage(model: model)
        case .calendar: CalendarPage(model: model)
        case .permissions: PermissionsPage(model: model)
        case .about: AboutPage(model: model)
        }
    }
}

/// A label with one quiet line below it.
struct Explained: View {
    let title: String
    let detail: String

    init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A slider that always says what it is set to.
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let text: (Double) -> String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                // Rounded here instead of with `step`, which draws a tick for every value.
                Slider(value: Binding { value } set: { value = min(max(($0 / step).rounded() * step, range.lowerBound), range.upperBound) }, in: range) { Text(title) }
                    .labelsHidden()
                    .frame(width: 180)
                    .accessibilityValue(text(value))
                Text(text(value)).monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
            }
        }
    }
}

private func seconds(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) + " s" }

// MARK: - Pages

private struct GeneralPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            Toggle("Open Perch when I log in", isOn: Binding { model.isLoginItem } set: { model.setLoginItem($0) })
            if let problem = model.loginItemProblem { Text(problem).font(.callout).foregroundStyle(.secondary) }
        }
        Section("Where the island appears") {
            Picker("Display", selection: $model.preferences.displayChoice) {
                Text("Automatic").tag(DisplayChoice.automatic)
                Text("All displays").tag(DisplayChoice.all)
                ForEach(model.displays, id: \.id) { Text($0.name).tag(DisplayChoice.specific($0.id)) }
            }
            Toggle("Hide behind full-screen apps", isOn: $model.preferences.hideInFullScreen)
            Toggle("Hide while a game is in front", isOn: $model.preferences.hideWhileGaming)
            Toggle(isOn: $model.preferences.hidesFromCapture) {
                Explained("Hide from screenshots and recordings", "Some newer recording tools may still show it.")
            }
        }
        Section("Battery") {
            Picker(selection: $model.preferences.energySaving) {
                Text("In Low Power Mode").tag(EnergySaving.automatic)
                Text("Always").tag(EnergySaving.always)
                Text("Never").tag(EnergySaving.never)
            } label: {
                Explained("Save energy", "Keeps the sound bars still and shortens animations.")
            }
        }
        Section("Your settings") {
            LabeledContent("Back up or move to another Mac") {
                Button("Export…") { model.exportSettings() }
                Button("Import…") { model.importSettings() }
            }
            LabeledContent("Start over") { Button("Reset All…") { model.resetSettings() } }
        }
    }
}

private struct IslandPage: View {
    @Bindable var model: SettingsModel
    @ViewState private var display: String?

    private var displayID: String? { display ?? model.displays.first?.id }

    private func adjustment(_ part: WritableKeyPath<(width: Double, height: Double), Double>) -> Binding<Double> {
        Binding {
            let current = displayID.flatMap { model.preferences.adjustments[$0] } ?? .none
            return (Double(current.width), Double(current.height))[keyPath: part]
        } set: { value in
            guard let displayID else { return }
            let current = model.preferences.adjustments[displayID] ?? .none
            var size = (width: Double(current.width), height: Double(current.height))
            size[keyPath: part] = value
            let new = NotchAdjustment(width: size.width, height: size.height)
            guard new != current else { return }
            model.preferences.adjustments[displayID] = new == .none ? nil : new
            // One tap per point, so the trackpad can be used to count.
            if model.preferences.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        }
    }

    private func points(_ value: Double) -> String { value == 0 ? "0" : String(format: "%+.0f pt", value) }

    var body: some View {
        Section("Look") {
            Picker("Outline", selection: $model.preferences.outline) {
                Text("In dark mode").tag(OutlineStyle.automatic)
                Text("Always").tag(OutlineStyle.always)
                Text("In the song's color").tag(OutlineStyle.tinted)
                Text("Never").tag(OutlineStyle.never)
            }
            Toggle(isOn: $model.preferences.showTwoActivities) {
                Explained("Show two things side by side", "Such as music on the left and your next event on the right.")
            }
            Toggle(isOn: $model.preferences.reducesMotion) {
                Explained("Reduce motion on the island", "Perch also follows this setting in macOS.")
            }
        }
        Section {
            if model.displays.count > 1 {
                Picker("Display", selection: Binding { displayID } set: { display = $0 }) {
                    ForEach(model.displays, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            ValueSlider(title: "Width", value: adjustment(\.width), range: -20...20, step: 1, text: points)
            ValueSlider(title: "Height", value: adjustment(\.height), range: -20...20, step: 1, text: points)
        } header: {
            Text("Notch size")
        } footer: {
            Text("Perch measures the notch itself. Change this only if you can see an edge around it.")
        }
        Section("Displays without a notch") {
            Picker("Shape", selection: $model.preferences.notchlessStyle) {
                Text("Notch").tag(NotchlessStyle.notch)
                Text("Pill").tag(NotchlessStyle.pill)
            }
            Toggle("Hide it while nothing is going on", isOn: $model.preferences.hideIdleWithoutNotch)
        }
    }
}

private struct GesturesPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section("Opening") {
            Toggle("Open when I hover", isOn: $model.preferences.expandOnHover)
            if model.preferences.expandOnHover {
                ValueSlider(title: "Wait before opening", value: $model.preferences.hoverDelay, range: 0...1, step: 0.05, text: seconds)
            }
            Toggle(isOn: $model.preferences.opensOnlyWhenActive) {
                Explained("Open only when something is going on", "Otherwise the island also opens to show the time or your calendar.")
            }
        }
        Section("Swiping") {
            Toggle("Swipe left or right to change tracks", isOn: $model.preferences.swipeToSkip)
            if model.preferences.swipeToSkip {
                Picker("Next track", selection: $model.preferences.naturalSkip) {
                    Text("Swipe left").tag(true)
                    Text("Swipe right").tag(false)
                }
            }
            Toggle("Haptic feedback", isOn: $model.preferences.haptics)
        }
        Section("On the island") {
            LabeledContent("Swipe down with two fingers", value: "Open, then show the next item")
            LabeledContent("Swipe up", value: "Close, or dismiss when small")
            LabeledContent("Middle click", value: "Show the next item")
        }
    }
}

private struct MediaPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            Toggle("Show what's playing", isOn: $model.preferences.showMedia)
        }
        Group {
            Section {
                Picker("Player", selection: $model.preferences.mediaApp) {
                    Text("Any app").tag(String?.none)
                    Text("Apple Music").tag(Optional("com.apple.Music"))
                    Text("Spotify").tag(Optional("com.spotify.client"))
                    // A player chosen elsewhere must not leave the menu blank.
                    if let app = model.preferences.mediaApp, !["com.apple.Music", "com.spotify.client"].contains(app) { Text(app).tag(Optional(app)) }
                }
                Picker("Leave after a pause", selection: $model.preferences.pausedTimeout) {
                    ForEach([10.0, 30, 60, 300], id: \.self) { Text(Duration.seconds($0).formatted(.units(width: .wide))).tag($0) }
                    if ![0, 10, 30, 60, 300].contains(model.preferences.pausedTimeout) {
                        Text(Duration.seconds(model.preferences.pausedTimeout).formatted(.units(width: .wide))).tag(model.preferences.pausedTimeout)
                    }
                    Text("Never").tag(0.0)
                }
                Toggle("Hide while the player is the front app", isOn: $model.preferences.hideWhenPlayerIsFront)
            }
            Section {
                Toggle("Show the title when the track changes", isOn: $model.preferences.peekOnTrackChange)
                Toggle(isOn: $model.preferences.tidyTitles) { Explained("Shorten titles", "Leaves out notes such as “2011 Remaster”.") }
                Toggle(isOn: $model.preferences.focusReplacesWaveform) {
                    Explained("Show my Focus instead of the sound bars", "Needs Focus changes, under Permissions.")
                }
            }
        }
        .disabled(!model.preferences.showMedia)
    }
}

private struct LevelsPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section("Show on the island") {
            Toggle("Volume", isOn: $model.preferences.showVolume)
            Toggle("Brightness", isOn: $model.preferences.showBrightness)
        }
        Section {
            Toggle("Show the percentage", isOn: $model.preferences.showPercentages)
            Picker("Animation", selection: $model.preferences.hudSpeed) {
                Text("Smooth").tag(HUDSpeed.smooth)
                Text("Fast").tag(HUDSpeed.fast)
                Text("Instant").tag(HUDSpeed.instant)
            }
            ValueSlider(title: "Stay for", value: $model.preferences.hudDuration, range: 0.5...5, step: 0.1, text: seconds)
            LabeledContent("Try it") { Button("Show Example") { model.showLevelExample() } }
        }
        Section {
            PermissionToggle(
                title: "Replace the macOS display", detail: "Perch handles the volume and brightness keys, so only the island appears.",
                isOn: $model.preferences.replaceSystemDisplays, access: model.keysAccess, turnOn: model.turnOnKeys, model: model
            )
        } footer: {
            Text("This permission is broad: it lets an app watch and control input. Perch uses it only for these keys. On macOS 27.3 and later, a small indicator can appear in the menu bar.")
        }
    }
}

private struct NoticesPage: View {
    @Bindable var model: SettingsModel

    private func warns(at level: Int) -> Binding<Bool> {
        Binding { model.preferences.lowBatteryLevels.contains(level) } set: { on in
            var levels = Set(model.preferences.lowBatteryLevels)
            if on { levels.insert(level) } else { levels.remove(level) }
            model.preferences.lowBatteryLevels = levels.sorted(by: >)
        }
    }

    private func sound(_ moment: SoundMoment) -> Binding<String> {
        Binding { model.preferences.sounds[moment] ?? "" } set: { name in
            model.preferences.sounds[moment] = name.isEmpty ? nil : name
            Sounds.play(name)
        }
    }

    var body: some View {
        Section("Show on the island") {
            Toggle("Battery and charging", isOn: $model.preferences.showPower)
            if model.preferences.showPower {
                LabeledContent("Warn when the battery reaches") {
                    ForEach([20, 10, 5], id: \.self) { Toggle("\($0)%", isOn: warns(at: $0)).toggleStyle(.checkbox) }
                }
            }
            Toggle("Changes of sound output", isOn: $model.preferences.showOutputChanges)
            PermissionToggle(
                title: "All Bluetooth devices", detail: "With battery levels, where the device shares them.",
                isOn: $model.preferences.showBluetooth, access: model.bluetoothAccess, turnOn: model.turnOnBluetooth, model: model
            )
            PermissionToggle(
                title: "Focus changes", detail: "A Focus that starts by a schedule may not be noticed.",
                isOn: $model.preferences.showFocus, access: model.focusAccess, turnOn: model.chooseFocusFolder, model: model
            )
            Toggle("A padlock after unlocking", isOn: $model.preferences.showUnlock)
        }
        Section {
            ValueSlider(title: "Stay for", value: $model.preferences.noticeDuration, range: 1...10, step: 0.5, text: seconds)
            LabeledContent("Try it") { Button("Show Example") { model.showNoticeExample() } }
        }
        Section("Sounds") {
            ForEach([
                ("Charging", SoundMoment.charging), ("Low battery", .lowBattery), ("Device connected", .deviceConnected), ("Unlocked", .unlocked),
            ], id: \.1) { title, moment in
                Picker(title, selection: sound(moment)) {
                    Text("None").tag("")
                    Divider()
                    ForEach(Sounds.names, id: \.self) { Text($0).tag($0) }
                }
            }
        }
    }
}

private struct CalendarPage: View {
    @Bindable var model: SettingsModel

    private func isShown(_ id: String) -> Binding<Bool> {
        Binding { !model.preferences.hiddenCalendars.contains(id) } set: { on in
            if on { model.preferences.hiddenCalendars.removeAll { $0 == id } } else { model.preferences.hiddenCalendars.append(id) }
        }
    }

    private var isOn: Bool { model.preferences.showCalendar && model.calendarAccess == .allowed }

    var body: some View {
        Section {
            PermissionToggle(
                title: "Show my calendar", detail: "Perch reads events and never changes them.",
                isOn: $model.preferences.showCalendar, access: model.calendarAccess, turnOn: { Task { await model.turnOnCalendar() } }, model: model
            )
        }
        if isOn {
            Section {
                Picker("Show an event", selection: $model.preferences.eventLeadMinutes) {
                    ForEach([5.0, 10, 15, 30, 60], id: \.self) { Text("\(Int($0)) minutes before").tag($0) }
                    if ![5, 10, 15, 30, 60].contains(model.preferences.eventLeadMinutes) {
                        Text("\(Int(model.preferences.eventLeadMinutes)) minutes before").tag(model.preferences.eventLeadMinutes)
                    }
                }
                Toggle(isOn: $model.preferences.openShowsCalendar) {
                    Explained("Open to the month", "When nothing else is going on. Otherwise the island shows the time.")
                }
                Picker("Open events in", selection: $model.preferences.calendarApp) {
                    Text("Calendar").tag("apple")
                    Text("Fantastical").tag("fantastical")
                    Text("Notion Calendar").tag("notion")
                }
            }
            Section("Calendars") {
                ForEach(model.calendars) { Toggle($0.title, isOn: isShown($0.id)) }
            }
            Section {
                Toggle("Subscribed calendars and birthdays", isOn: $model.preferences.showSubscribedCalendars)
                Toggle("Events I declined", isOn: $model.preferences.showDeclinedEvents)
                Toggle("Lunar dates", isOn: $model.preferences.showLunarDates)
            }
        }
    }
}

private struct AboutPage: View {
    let model: SettingsModel

    var body: some View {
        Section {
            LabeledContent("Perch", value: "Version " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"))
            LabeledContent("Welcome screen") { Button("Show Again") { model.preferences.didOnboard = false } }
        } footer: {
            Text("Perch collects nothing and does not use the internet.")
        }
    }
}
