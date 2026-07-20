import AppKit
import Foundation

@MainActor
final class PasteboardChangeMonitor {
    private let pasteboard: NSPasteboard
    private let interval: TimeInterval
    private var lastChangeCount: Int
    private var timer: Timer?
    var onChange: ((NSPasteboard) -> Void)?

    init(pasteboard: NSPasteboard = .general, interval: TimeInterval = 0.75) {
        self.pasteboard = pasteboard
        self.interval = interval
        self.lastChangeCount = pasteboard.changeCount
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func synchronizeChangeCount() {
        lastChangeCount = pasteboard.changeCount
    }

    private func poll() {
        let current = pasteboard.changeCount
        guard current != lastChangeCount else { return }
        lastChangeCount = current
        onChange?(pasteboard)
    }
}
