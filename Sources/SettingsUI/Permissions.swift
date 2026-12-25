import SwiftUI

/// A switch for something macOS must allow first. It never looks on while it cannot work.
struct PermissionToggle: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    let access: Access
    let turnOn: () -> Void
    let model: SettingsModel

    var body: some View {
        Toggle(isOn: Binding { isOn && access != .denied } set: { $0 ? turnOn() : (isOn = false) }) { Explained(title, detail) }
        // A refusal must explain itself, or the switch would just seem broken.
        if access == .denied || (isOn && access != .allowed) {
            LabeledContent {
                Button("Open System Settings") { model.openPrivacySettings() }
            } label: {
                Label(access == .denied ? "Turned off in System Settings" : "Waiting for macOS to allow this", systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.callout)
            }
        }
    }
}

struct PermissionsPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            PermissionRows(model: model)
        } footer: {
            Text("The island, media, volume, brightness, battery and keep awake need no permission. After Perch is rebuilt, macOS may ask for these again.")
        }
        Section {
            LabeledContent("Change your mind") { Button("Open System Settings") { model.openPrivacySettings() } }
        }
    }
}

/// The four optional permissions, on the settings page and the welcome screen.
struct PermissionRows: View {
    @Bindable var model: SettingsModel

    var body: some View {
        PermissionToggle(
            title: "Calendar", detail: "Your next event, and this month.",
            isOn: $model.preferences.showCalendar, access: model.calendarAccess, turnOn: { Task { await model.turnOnCalendar() } }, model: model
        )
        PermissionToggle(
            title: "Bluetooth", detail: "Devices as they connect, with battery levels.",
            isOn: $model.preferences.showBluetooth, access: model.bluetoothAccess, turnOn: model.turnOnBluetooth, model: model
        )
        PermissionToggle(
            title: "Focus", detail: "You choose one folder, and Perch reads only that.",
            isOn: $model.preferences.showFocus, access: model.focusAccess, turnOn: model.chooseFocusFolder, model: model
        )
        PermissionToggle(
            title: "Volume and brightness keys", detail: "Hides the macOS display, so only the island appears.",
            isOn: $model.preferences.replaceSystemDisplays, access: model.keysAccess, turnOn: model.turnOnKeys, model: model
        )
    }
}

/// Shown once, at the first start. Everything in it can be skipped.
public struct WelcomeView: View {
    @Bindable var model: SettingsModel
    @ViewState private var step: Int

    public init(model: SettingsModel, step: Int = 0) {
        self.model = model
        _step = ViewState(initialValue: step)
    }

    public var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: introduction
                case 1: permissions
                default: finish
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                if step > 0 { Button("Back") { step -= 1 } }
                Spacer()
                if step < 2 { Button("Skip") { model.preferences.didOnboard = true }.buttonStyle(.link).padding(.trailing, 8) }
                Button(step < 2 ? "Continue" : "Done") { step < 2 ? (step += 1) : (model.preferences.didOnboard = true) }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 520, height: 470)
    }

    private func heading(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 24, weight: .bold))
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding([.horizontal, .top], 28)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 20) {
            heading("Your notch does something now", "Perch lives around the camera. It stays out of the way until something happens.")
            VStack(alignment: .leading, spacing: 14) {
                point("cursorarrow.rays", "Hover over the notch or click it", "It opens to show your music, or the time.")
                point("hand.draw", "Swipe with two fingers", "Down opens it, up closes it, and left or right changes the track.")
                point("slider.horizontal.below.rectangle", "Follow the line", "It shows how far a song has played, the volume or the battery. You can drag it, too.")
                point("capsule.fill", "Find Perch in the menu bar", "For settings, keep awake, and to quit.")
            }
            .padding(.horizontal, 28)
        }
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 18)).frame(width: 26).foregroundStyle(.tint).accessibilityHidden(true)
            Explained(title, text)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Want more?", "These need your permission. All are optional, and you can change your mind in Settings.")
            Form { PermissionRows(model: model) }.formStyle(.grouped).scrollContentBackground(.hidden)
        }
    }

    private var finish: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Ready", "Play something, or change the volume, and look at the notch.")
            Form {
                Toggle("Open Perch when I log in", isOn: Binding { model.isLoginItem } set: { model.setLoginItem($0) })
                if let problem = model.loginItemProblem { Text(problem).font(.callout).foregroundStyle(.secondary) }
                LabeledContent("See an example") { Button("Show on the Island") { model.showNoticeExample() } }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }
}
