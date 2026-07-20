import AppKit
import Foundation

enum PasteboardPrivacy {
    static var accessDescription: String {
        guard #available(macOS 15.4, *) else { return "Managed by macOS" }
        switch NSPasteboard.general.accessBehavior {
        case .default: return "Ask when needed"
        case .ask: return "Ask"
        case .alwaysAllow: return "Always allow"
        case .alwaysDeny: return "Denied"
        @unknown default: return "Unknown"
        }
    }

    static func requireProgrammaticReadAccess(to pasteboard: NSPasteboard) throws {
        guard #available(macOS 15.4, *) else { return }
        if pasteboard.accessBehavior == .alwaysDeny {
            throw PasteboardAccessError.denied
        }
    }
}

enum PasteboardAccessError: LocalizedError {
    case denied

    var errorDescription: String? {
        "Clipboard access is denied in System Settings → Privacy & Security → Pasteboard."
    }
}
