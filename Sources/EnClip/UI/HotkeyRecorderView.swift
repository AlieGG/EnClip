import AppKit
import SwiftUI

struct HotkeyRecorderView: NSViewRepresentable {
    let configuration: HotkeyConfiguration
    let onChange: (HotkeyConfiguration) -> Bool

    func makeNSView(context: Context) -> HotkeyRecorderButton {
        let button = HotkeyRecorderButton()
        button.onChange = onChange
        button.configuration = configuration
        return button
    }

    func updateNSView(_ button: HotkeyRecorderButton, context: Context) {
        button.onChange = onChange
        if !button.isRecording {
            button.configuration = configuration
        }
    }
}

final class HotkeyRecorderButton: NSButton {
    var onChange: ((HotkeyConfiguration) -> Bool)?
    var configuration: HotkeyConfiguration = .default {
        didSet { if !isRecording { title = configuration.displayName } }
    }
    private(set) var isRecording = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(beginRecording)
        toolTip = "Click, then type a shortcut containing at least one modifier key."
        setAccessibilityLabel("Global shortcut")
    }

    override var acceptsFirstResponder: Bool { true }

    @objc private func beginRecording() {
        isRecording = true
        title = "Type shortcut…"
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            finishRecording()
            return
        }
        guard let candidate = HotkeyConfiguration(event: event) else {
            NSSound.beep()
            return
        }
        let accepted = onChange?(candidate) ?? false
        finishRecording(displaying: accepted ? candidate : configuration)
    }

    override func resignFirstResponder() -> Bool {
        finishRecording()
        return super.resignFirstResponder()
    }

    private func finishRecording(displaying candidate: HotkeyConfiguration? = nil) {
        isRecording = false
        title = (candidate ?? configuration).displayName
    }
}
