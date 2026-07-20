import SwiftUI

struct MenuBarRootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showsPanicWipeConfirmation = false
    @FocusState private var historyHasFocus: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(
                    model.vaultState == .unlocked ? "EnClip is unlocked" : "EnClip is locked",
                    systemImage: model.vaultState == .unlocked ? "lock.open.fill" : "lock.fill"
                )
                    .font(.headline)
                Spacer()
                if model.vaultState == .locked {
                    Button("Unlock") { model.unlock() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                } else if model.vaultState == .unlocking {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Lock") { model.lock() }
                        .controlSize(.small)
                }
                Button {
                    model.isCapturePaused.toggle()
                } label: {
                    Image(systemName: model.isCapturePaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(.plain)
                .help(model.isCapturePaused ? "Resume capture" : "Pause capture")
            }
            .padding(14)

            Divider()

            if showsPanicWipeConfirmation {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Permanently wipe EnClip?", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(.red)
                    Text("This destroys every encrypted entry and the Secure Enclave key, then creates a fresh vault. This cannot be undone.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        Button("Cancel") { showsPanicWipeConfirmation = false }
                        Button("Wipe History and Key", role: .destructive) {
                            showsPanicWipeConfirmation = false
                            model.panicWipe()
                        }
                    }
                }
                .padding(14)
                Divider()
            }

            if let error = model.captureError {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                    Spacer()
                    Button("Dismiss") { model.clearCaptureError() }
                        .buttonStyle(.link)
                }
                .padding(12)
                Divider()
            }

            if model.vaultState != .unlocked {
                VStack(spacing: 12) {
                    Image(systemName: model.vaultState == .unlocking ? "lock.rotation" : "lock.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text(model.vaultState == .unlocking ? "Unlocking history…" : "History is locked")
                        .font(.headline)
                    Text("Authenticate to view or restore encrypted clipboard entries.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if model.vaultState == .unlocking {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Unlock History") { model.unlock() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.history.isEmpty {
                ContentUnavailableView(
                    "No encrypted history",
                    systemImage: "clipboard",
                    description: Text(model.isCapturePaused ? "Capture is paused." : "Copy something to capture it securely.")
                )
                .frame(maxHeight: .infinity)
            } else {
                TextField("Search decrypted history", text: $model.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.filteredDecryptedHistory) { entry in
                            HStack(spacing: 0) {
                                DecryptedEntryRow(entry: entry)
                                    .contentShape(Rectangle())
                                    .onTapGesture { model.selectAndCopy(entry) }
                                if model.directPasteEnabled {
                                    Button {
                                        model.directPaste(entry)
                                    } label: {
                                        Image(systemName: "arrow.up.forward.app")
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.trailing, 10)
                                    .help("Paste directly into the previous application")
                                }
                                Button {
                                    model.togglePin(entry)
                                } label: {
                                    Image(systemName: entry.metadata.isPinned ? "pin.fill" : "pin")
                                }
                                .buttonStyle(.plain)
                                .padding(.trailing, 14)
                                .help(entry.metadata.isPinned ? "Unpin" : "Pin")
                            }
                            .id(entry.id)
                            .background(
                                entry.id == model.selectedEntryID
                                    ? Color.accentColor.opacity(0.16)
                                    : Color.clear
                            )
                            Divider().padding(.leading, 48)
                        }
                    }
                    }
                    .focusable()
                    .focused($historyHasFocus)
                    .focusEffectDisabled()
                    .onKeyPress(.upArrow) {
                        model.moveSelection(by: -1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        model.moveSelection(by: 1)
                        return .handled
                    }
                    .onKeyPress(.return) {
                        model.copySelectedEntry()
                        return .handled
                    }
                    .onChange(of: model.selectedEntryID) { _, id in
                        guard let id else { return }
                        withAnimation(.easeOut(duration: 0.12)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Text(model.vaultState == .unlocked ? "\(model.history.count) encrypted" : (model.isCapturePaused ? "Capture paused" : "Capturing securely"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                SettingsLink { Image(systemName: "gear") }
                    .buttonStyle(.plain)
                Button {
                    showsPanicWipeConfirmation = true
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .help("Panic wipe")
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.plain)
                .help("Quit EnClip")
            }
            .padding(12)
        }
        .frame(width: 430, height: 520)
        .onChange(of: model.vaultState) { _, state in
            if state == .unlocked {
                DispatchQueue.main.async { historyHasFocus = true }
            }
        }
    }
}

struct DecryptedEntryRow: View {
    let entry: DecryptedClipboardEntry

    var body: some View {
        HStack(spacing: 12) {
            entryIcon
            VStack(alignment: .leading, spacing: 4) {
                Text(preview)
                    .font(.body)
                    .lineLimit(2)
                HStack {
                    Text(entry.metadata.sourceAppName)
                    Spacer()
                    Text(entry.metadata.capturedAt.formatted(date: .omitted, time: .shortened))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(preview), from \(entry.metadata.sourceAppName)")
        .accessibilityHint("Press Return to copy this entry")
        .accessibilityAddTraits(.isButton)
    }

    private var preview: String {
        ClipboardPreview.text(for: entry.payload)
            ?? "\(entry.metadata.contentTypes.count) representation(s) · \(ByteCountFormatter.string(fromByteCount: Int64(entry.metadata.byteSize), countStyle: .file))"
    }

    @ViewBuilder
    private var entryIcon: some View {
        let symbolName = EntryIcon.symbolName(
            for: entry.metadata,
            previewText: ClipboardPreview.text(for: entry.payload)
        )
        if symbolName == "textformat" {
            Image(nsImage: EntryIconImage.shortText)
                .frame(width: 24)
                .foregroundStyle(.secondary)
        } else {
            Image(systemName: symbolName)
                .frame(width: 24)
                .foregroundStyle(.secondary)
        }
    }
}
