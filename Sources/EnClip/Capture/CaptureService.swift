import AppKit
import Foundation

@MainActor
final class CaptureService {
    private let monitor: PasteboardChangeMonitor
    private let reader: PasteboardReader
    private let encryptor: EntryEncrypting
    private let repository: EntryRepository
    private let maximumEntries: () -> Int
    private var digestTracker = ConsecutiveDigestTracker()

    var isPaused = false
    var onCapture: (() -> Void)?
    var onError: ((Error) -> Void)?

    init(
        monitor: PasteboardChangeMonitor? = nil,
        reader: PasteboardReader = PasteboardReader(),
        encryptor: EntryEncrypting,
        repository: EntryRepository,
        maximumEntries: @escaping () -> Int
    ) {
        let resolvedMonitor = monitor ?? PasteboardChangeMonitor()
        self.monitor = resolvedMonitor
        self.reader = reader
        self.encryptor = encryptor
        self.repository = repository
        self.maximumEntries = maximumEntries
        resolvedMonitor.onChange = { [weak self] pasteboard in
            self?.capture(pasteboard)
        }
    }

    func start() { monitor.start() }
    func stop() { monitor.stop() }
    func noteSelfAuthoredPasteboardWrite() { monitor.synchronizeChangeCount() }

    private func capture(_ pasteboard: NSPasteboard) {
        guard !isPaused else { return }
        do {
            guard let snapshot = try reader.read(pasteboard) else { return }
            let serialized = try EntryCodec.encode(snapshot.payload)
            guard digestTracker.shouldAccept(serialized) else { return }

            let application = NSWorkspace.shared.frontmostApplication
            let metadata = ClipboardMetadata(
                id: UUID(),
                capturedAt: Date(),
                sourceBundleID: application?.bundleIdentifier,
                sourceAppName: application?.localizedName ?? "Unknown application",
                contentTypes: snapshot.contentTypes,
                byteSize: snapshot.byteSize,
                isPinned: false
            )
            let envelope = try encryptor.encrypt(serialized)
            try repository.insert(
                StoredEncryptedEntry(metadata: metadata, envelope: envelope),
                maximumUnpinnedEntries: maximumEntries()
            )
            onCapture?()
        } catch {
            onError?(error)
        }
    }
}
