import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section("History") {
                Stepper(value: $model.maximumEntries, in: 1...10_000) {
                    LabeledContent("Maximum unpinned entries") {
                        Text("\(model.maximumEntries)")
                    }
                }
                Toggle("Pause clipboard capture", isOn: $model.isCapturePaused)
                Toggle(
                    "Launch EnClip at login",
                    isOn: Binding(
                        get: { model.launchAtLoginEnabled },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )
                Toggle("Show direct-paste actions", isOn: $model.directPasteEnabled)
                LabeledContent("Accessibility permission") {
                    Text(model.accessibilityTrusted ? "Granted" : "Not granted")
                        .foregroundStyle(model.accessibilityTrusted ? .green : .secondary)
                }
                LabeledContent("Clipboard permission") {
                    Text(model.pasteboardAccessDescription)
                        .foregroundStyle(model.pasteboardAccessDescription == "Denied" ? .red : .secondary)
                }
                Stepper(value: $model.idleTimeout, in: 5...3_600, step: 5) {
                    LabeledContent("Auto-lock timeout") {
                        Text("\(model.idleTimeout) seconds")
                    }
                }
                LabeledContent("Global shortcut") {
                    HotkeyRecorderView(configuration: model.globalHotkey) {
                        model.setGlobalHotkey($0)
                    }
                    .frame(width: 130, height: 24)
                }
                Text("Click the shortcut, then type a new combination. Escape cancels. Conflicting shortcuts keep the previous binding.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 540, height: 470)
    }

}
