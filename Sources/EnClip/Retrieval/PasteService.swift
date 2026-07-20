import AppKit
import ApplicationServices

enum PasteService {
    static func sendCommandV() throws {
        guard AccessibilityPermission.isTrusted else {
            throw PasteServiceError.accessibilityPermissionRequired
        }
        guard
            let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false)
        else { throw PasteServiceError.eventCreationFailed }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

enum PasteServiceError: LocalizedError {
    case accessibilityPermissionRequired
    case eventCreationFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityPermissionRequired:
            return "Accessibility permission is required for direct paste. The item was copied instead."
        case .eventCreationFailed:
            return "Could not create the Command-V keyboard event. The item was copied instead."
        }
    }
}
