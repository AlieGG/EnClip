import AppKit
import Foundation

@MainActor
final class SystemLockObserver {
    private var tokens: [NSObjectProtocol] = []

    init(onLock: @escaping () -> Void) {
        tokens.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { _ in onLock() })
        tokens.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { _ in onLock() })
    }

    deinit {
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
    }
}
