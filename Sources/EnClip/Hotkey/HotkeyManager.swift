import Carbon
import Foundation

@MainActor
final class HotkeyManager {
    private static let signature: OSType = 0x454E434C // "ENCL"
    private var hotkeyReference: EventHotKeyRef?
    private var handlerReference: EventHandlerRef?
    private var action: (() -> Void)?
    private var nextHotkeyID: UInt32 = 1

    func register(_ configuration: HotkeyConfiguration, action: @escaping () -> Void) throws {
        self.action = action
        try installHandlerIfNeeded()

        let hotkeyID = EventHotKeyID(signature: Self.signature, id: nextHotkeyID)
        nextHotkeyID &+= 1
        var candidateReference: EventHotKeyRef?
        let registerStatus = RegisterEventHotKey(
            configuration.keyCode,
            configuration.carbonModifiers,
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &candidateReference
        )
        guard registerStatus == noErr else {
            throw HotkeyError.registrationFailed(registerStatus)
        }
        if let hotkeyReference { UnregisterEventHotKey(hotkeyReference) }
        hotkeyReference = candidateReference
    }

    func unregister() {
        if let hotkeyReference { UnregisterEventHotKey(hotkeyReference) }
        if let handlerReference { RemoveEventHandler(handlerReference) }
        hotkeyReference = nil
        handlerReference = nil
        action = nil
    }

    private func performAction() {
        action?()
    }

    private func installHandlerIfNeeded() throws {
        guard handlerReference == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotkeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotkeyID
                )
                guard status == noErr, hotkeyID.signature == HotkeyManager.signature else { return status }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in manager.performAction() }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerReference
        )
        guard installStatus == noErr else { throw HotkeyError.registrationFailed(installStatus) }
    }

    deinit {
        if let hotkeyReference { UnregisterEventHotKey(hotkeyReference) }
        if let handlerReference { RemoveEventHandler(handlerReference) }
    }
}

private enum HotkeyError: LocalizedError {
    case registrationFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .registrationFailed(let status):
            return "Carbon registration failed with status \(status)."
        }
    }
}
