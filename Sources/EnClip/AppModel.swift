import AppKit
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var history: [ClipboardMetadata] = []
    @Published private(set) var captureError: String?
    @Published private(set) var vaultState: VaultState = .locked
    @Published private(set) var decryptedHistory: [DecryptedClipboardEntry] = []
    @Published private(set) var selectedEntryID: UUID?
    @Published var searchQuery = "" {
        didSet { selectFirstFilteredEntry() }
    }
    @Published private(set) var globalHotkey: HotkeyConfiguration
    @Published private(set) var launchAtLoginEnabled: Bool
    @Published private(set) var accessibilityTrusted = AccessibilityPermission.isTrusted
    @Published private(set) var pasteboardAccessDescription = PasteboardPrivacy.accessDescription
    @Published var directPasteEnabled: Bool {
        didSet { UserDefaults.standard.set(directPasteEnabled, forKey: "directPasteEnabled") }
    }
    @Published var isCapturePaused: Bool {
        didSet {
            UserDefaults.standard.set(isCapturePaused, forKey: "capturePaused")
            captureService?.isPaused = isCapturePaused
        }
    }
    @Published var maximumEntries: Int {
        didSet {
            UserDefaults.standard.set(maximumEntries, forKey: "maximumEntries")
            do {
                try repository?.enforceMaximumUnpinnedEntries(maximumEntries)
                reloadHistory()
            } catch {
                captureError = error.localizedDescription
            }
        }
    }
    @Published var idleTimeout: Int {
        didSet {
            UserDefaults.standard.set(idleTimeout, forKey: "idleTimeout")
            applyIdleTimeoutChange()
        }
    }

    private let keyStore = SecureEnclaveKeyStore()
    private let launchAtLoginController = LaunchAtLoginController()
    private var repository: EntryRepository?
    private var captureService: CaptureService?
    private var vaultSession: VaultSession?
    private var idleTimer: Timer?
    private var lastActivityAt: Date?
    private var systemLockObserver: SystemLockObserver?
    private var pasteTargetApplication: NSRunningApplication?
    var onRequestPopoverClose: (() -> Void)?
    var onRequestHotkeyChange: ((HotkeyConfiguration) throws -> Void)?

    init() {
        let defaults = UserDefaults.standard
        let savedMaximum = defaults.integer(forKey: "maximumEntries")
        if let data = defaults.data(forKey: "globalHotkey"),
           let savedHotkey = try? JSONDecoder().decode(HotkeyConfiguration.self, from: data) {
            globalHotkey = savedHotkey
        } else {
            globalHotkey = .default
        }
        launchAtLoginEnabled = launchAtLoginController.isEnabled
        directPasteEnabled = defaults.bool(forKey: "directPasteEnabled")
        maximumEntries = savedMaximum == 0 ? 50 : min(max(savedMaximum, 1), 10_000)
        isCapturePaused = defaults.bool(forKey: "capturePaused")
        let savedTimeout = defaults.integer(forKey: "idleTimeout")
        idleTimeout = savedTimeout == 0 ? 60 : min(max(savedTimeout, 5), 3_600)
        configureCapture()
        systemLockObserver = SystemLockObserver { [weak self] in self?.lock() }
    }

    func clearCaptureError() {
        captureError = nil
    }

    func reportError(_ message: String) {
        captureError = message
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLoginController.setEnabled(enabled)
            launchAtLoginEnabled = launchAtLoginController.isEnabled
            if enabled, !launchAtLoginEnabled {
                captureError = "Launch at login requires approval in System Settings → General → Login Items."
            }
        } catch {
            launchAtLoginEnabled = launchAtLoginController.isEnabled
            captureError = error.localizedDescription
        }
    }

    func unlock() {
        guard vaultState == .locked else { return }
        vaultState = .unlocking
        Task {
            do {
                let context = try await AuthenticationService().authenticate()
                let key = try keyStore.loadAuthenticatedPrivateKey(context: context)
                let session = VaultSession(
                    privateKey: key,
                    context: context
                )
                let encrypted = try repository?.fetchEncryptedEntries() ?? []
                var failures = 0
                let decrypted = encrypted.compactMap { entry -> DecryptedClipboardEntry? in
                    do {
                        return try session.decrypt(entry)
                    } catch {
                        failures += 1
                        return nil
                    }
                }
                vaultSession = session
                decryptedHistory = decrypted
                selectFirstFilteredEntry()
                vaultState = .unlocked
                if failures > 0 {
                    captureError = "Skipped \(failures) damaged or unreadable clipboard entr\(failures == 1 ? "y" : "ies")."
                }
                resetIdleTimer()
            } catch {
                vaultState = .locked
                captureError = error.localizedDescription
            }
        }
    }

    func lock() {
        idleTimer?.invalidate()
        idleTimer = nil
        wipeDecryptedHistory()
        vaultSession?.invalidate()
        vaultSession = nil
        lastActivityAt = nil
        vaultState = .locked
    }

    func menuClosed() {
        if vaultState == .unlocked { lock() }
    }

    func menuOpened() {
        accessibilityTrusted = AccessibilityPermission.isTrusted
        pasteboardAccessDescription = PasteboardPrivacy.accessDescription
        if vaultState == .locked, !history.isEmpty { unlock() }
    }

    func prepareForPopover(targetApplication: NSRunningApplication?) {
        if targetApplication?.bundleIdentifier != Bundle.main.bundleIdentifier {
            pasteTargetApplication = targetApplication
        }
    }

    var filteredDecryptedHistory: [DecryptedClipboardEntry] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return decryptedHistory }
        return decryptedHistory.filter { entry in
            let content = ClipboardPreview.text(for: entry.payload) ?? ""
            return Self.fuzzyMatch(query, in: content)
                || Self.fuzzyMatch(query, in: entry.metadata.sourceAppName)
        }
    }

    func copy(_ entry: DecryptedClipboardEntry) {
        do {
            try ClipboardWriter().write(entry.payload)
            captureService?.noteSelfAuthoredPasteboardWrite()
            resetIdleTimer()
        } catch {
            captureError = error.localizedDescription
        }
    }

    func selectAndCopy(_ entry: DecryptedClipboardEntry) {
        selectedEntryID = entry.id
        copy(entry)
    }

    func moveSelection(by offset: Int) {
        let entries = filteredDecryptedHistory
        guard !entries.isEmpty else {
            selectedEntryID = nil
            return
        }
        let currentIndex = selectedEntryID.flatMap { id in entries.firstIndex { $0.id == id } }
        let nextIndex: Int
        if let currentIndex {
            nextIndex = min(max(currentIndex + offset, 0), entries.count - 1)
        } else {
            nextIndex = offset < 0 ? entries.count - 1 : 0
        }
        selectedEntryID = entries[nextIndex].id
        resetIdleTimer()
    }

    func copySelectedEntry() {
        guard let selectedEntryID,
              let entry = filteredDecryptedHistory.first(where: { $0.id == selectedEntryID })
        else { return }
        copy(entry)
    }

    @discardableResult
    func setGlobalHotkey(_ configuration: HotkeyConfiguration) -> Bool {
        guard configuration != globalHotkey else { return true }
        do {
            try onRequestHotkeyChange?(configuration)
            globalHotkey = configuration
            let data = try JSONEncoder().encode(configuration)
            UserDefaults.standard.set(data, forKey: "globalHotkey")
            return true
        } catch {
            captureError = "Shortcut unavailable. \(error.localizedDescription)"
            return false
        }
    }

    func directPaste(_ entry: DecryptedClipboardEntry) {
        do {
            try ClipboardWriter().write(entry.payload)
            captureService?.noteSelfAuthoredPasteboardWrite()
            guard AccessibilityPermission.isTrusted else {
                accessibilityTrusted = AccessibilityPermission.requestIfNeeded()
                throw PasteServiceError.accessibilityPermissionRequired
            }
            guard let target = pasteTargetApplication else {
                throw DirectPasteError.missingTarget
            }
            onRequestPopoverClose?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                target.activate()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    do {
                        try PasteService.sendCommandV()
                    } catch {
                        self?.captureError = error.localizedDescription
                    }
                }
            }
        } catch {
            captureError = error.localizedDescription
        }
    }

    func togglePin(_ entry: DecryptedClipboardEntry) {
        do {
            let newValue = !entry.metadata.isPinned
            try repository?.setPinned(newValue, id: entry.id)
            if let index = decryptedHistory.firstIndex(where: { $0.id == entry.id }) {
                let old = decryptedHistory[index].metadata
                decryptedHistory[index].metadata = ClipboardMetadata(
                    id: old.id,
                    capturedAt: old.capturedAt,
                    sourceBundleID: old.sourceBundleID,
                    sourceAppName: old.sourceAppName,
                    contentTypes: old.contentTypes,
                    byteSize: old.byteSize,
                    isPinned: newValue
                )
            }
            reloadHistory()
            resetIdleTimer()
        } catch {
            captureError = error.localizedDescription
        }
    }

    func panicWipe() {
        lock()
        captureService?.stop()
        captureService = nil
        do {
            try repository?.clearAll()
            try keyStore.deleteKey()
            repository = nil
            history = []
            configureCapture()
        } catch {
            captureError = "Panic wipe could not complete: \(error.localizedDescription)"
        }
    }

    private func configureCapture() {
        do {
            let support = try Self.applicationSupportDirectory()
            let repository = try EntryRepository(databaseURL: support.appendingPathComponent("history.sqlite3"))
            let publicKey = try keyStore.loadOrCreatePublicKey()
            let service = CaptureService(
                encryptor: PublicKeyEntryEncryptor(publicKey: publicKey),
                repository: repository,
                maximumEntries: { [weak self] in self?.maximumEntries ?? 50 }
            )
            service.isPaused = isCapturePaused
            service.onCapture = { [weak self] in self?.reloadHistory() }
            service.onError = { [weak self] error in self?.captureError = error.localizedDescription }
            self.repository = repository
            self.captureService = service
            reloadHistory()
            service.start()
        } catch {
            captureError = error.localizedDescription
        }
    }

    private static func applicationSupportDirectory() throws -> URL {
        let fileManager = FileManager.default
        let root = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let current = root.appendingPathComponent("EnClip", isDirectory: true)
        try fileManager.createDirectory(at: current, withIntermediateDirectories: true)
        return current
    }

    private func reloadHistory() {
        do {
            history = try repository?.fetchMetadata() ?? []
        } catch {
            captureError = error.localizedDescription
        }
    }

    private func resetIdleTimer() {
        idleTimer?.invalidate()
        lastActivityAt = Date()
        idleTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(idleTimeout), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.lock() }
        }
    }

    private func applyIdleTimeoutChange() {
        guard vaultState == .unlocked, let lastActivityAt else { return }
        let elapsed = Date().timeIntervalSince(lastActivityAt)
        let remaining = TimeInterval(idleTimeout) - elapsed
        guard remaining > 0 else {
            lock()
            return
        }
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: remaining, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.lock() }
        }
    }

    private func wipeDecryptedHistory() {
        for entryIndex in decryptedHistory.indices {
            for itemIndex in decryptedHistory[entryIndex].payload.items.indices {
                for representationIndex in decryptedHistory[entryIndex].payload.items[itemIndex].representations.indices {
                    decryptedHistory[entryIndex].payload.items[itemIndex].representations[representationIndex]
                        .data.resetBytes(in: 0..<decryptedHistory[entryIndex].payload.items[itemIndex].representations[representationIndex].data.count)
                }
            }
        }
        decryptedHistory.removeAll(keepingCapacity: false)
        selectedEntryID = nil
        searchQuery = ""
    }

    private func selectFirstFilteredEntry() {
        let entries = filteredDecryptedHistory
        if let selectedEntryID, entries.contains(where: { $0.id == selectedEntryID }) {
            return
        }
        selectedEntryID = entries.first?.id
    }

    private static func fuzzyMatch(_ query: String, in candidate: String) -> Bool {
        let needle = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let haystack = candidate.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        if haystack.contains(needle) { return true }
        var position = needle.startIndex
        for character in haystack where position < needle.endIndex {
            if character == needle[position] { position = needle.index(after: position) }
        }
        return position == needle.endIndex
    }
}

private enum DirectPasteError: LocalizedError {
    case missingTarget
    var errorDescription: String? {
        "No previous application is available for direct paste. The item was copied instead."
    }
}
