# EnClip implementation plan

> Historical design document. It records the original phased implementation and open questions; README.md, SECURITY.md, the test suite, and current issues are authoritative for the public project.

## 1. Delivery strategy

EnClip should be built in five independently runnable phases. Every phase ends with a locally bundled, signed `.app`, automated tests, and a short manual smoke test. The highest-risk assumption—whether the locally signed Swift Package bundle can create, persist, and reuse an access-controlled Secure Enclave key—is tested before the persistence or UI design becomes expensive to change.

The central security boundary is capability-based:

- `CaptureService` receives an `EntryEncrypting` capability that contains only the vault public key and encryption operations. It never receives a private-key handle, authenticated context, decryptor, or plaintext-store API.
- `CryptoVault` owns key creation and recovery. Its ordinary startup API publishes an encryptor; its read API creates a short-lived `VaultSession` only after explicit user authentication.
- `VaultSession` owns the authenticated `LAContext`, the Secure Enclave private-key handle, and all decrypted in-memory models. Closing or timing out the session wipes its buffers and destroys the context.
- `Store` accepts ciphertext envelopes and non-secret metadata only. Its schema has no preview or plaintext payload column.

This separation prevents the background capture path from decrypting entries accidentally. Because capture and viewing run in one process, it is not a process-level security boundary: other code in the application can construct a read session after authentication. That limitation should be documented accurately rather than described as absolute isolation.

## 2. Architecture and data flow

### Capture and encryption

1. A main-run-loop timer samples `NSPasteboard.general.changeCount` every 750 ms by default.
2. On a change, `CaptureService` snapshots the advertised pasteboard types, source application metadata, and supported representations. Concealed and transient markers are recorded but never used to exclude an item.
3. A deterministic content digest is calculated in memory over a canonical serialization and used only to suppress a consecutive duplicate. The digest is not persisted because it would provide an equality oracle for vault contents.
4. The entry is serialized with a versioned binary property-list codec.
5. `PublicKeyEntryEncryptor` creates an ephemeral P256 key, performs ECDH with the enclave key's public key, derives a 256-bit key with HKDF-SHA256 using a random salt and versioned `info`, and seals the serialized bytes with AES-GCM.
6. The ephemeral private key and symmetric key are scoped as narrowly as possible and their mutable buffers are cleared where APIs permit.
7. `Store` commits the envelope and plaintext metadata in one transaction, then evicts the oldest unpinned rows until the configured unpinned history limit is satisfied.

The encrypted envelope is versioned and stores: format version, ephemeral public key, HKDF salt, AES-GCM nonce, ciphertext, and authentication tag. The nonce is stored explicitly rather than relying on a framework-specific combined representation.

### Unlock and retrieval

1. Opening the menu displays only rows from the metadata projection.
2. The user invokes Unlock. `AuthenticationService` creates a fresh `LAContext`, disables Touch ID reuse where supported, and evaluates device-owner authentication with an explicit reason string.
3. After successful evaluation, `CryptoVault` reconstructs the access-controlled enclave key with that same context and creates a `VaultSession`.
4. The session fetches envelopes and decrypts them in memory. Authentication failure, cancellation, corrupt envelopes, or key mismatch are surfaced per entry without exposing data.
5. Search indexes only the in-memory decrypted models. Copy and direct-paste actions operate on those models.
6. Popover close, idle timeout, screen lock, system sleep, panic wipe, or application termination synchronously closes the session, clears searchable/decrypted state, invalidates the `LAContext`, and returns the UI to metadata-only mode.

### Clipboard restoration

Each entry retains an ordered set of supported representations. Restoration writes all representations that can be faithfully reconstructed in one pasteboard transaction. File URLs are restored as file URL objects; images prefer original PNG/TIFF bytes; rich text entries restore RTF/HTML plus plain text where captured. `PasteService` can then synthesize Command-V if Accessibility trust is present. Without trust it leaves the restored content on the clipboard and reports copy-only behavior.

EnClip must distinguish its own restoration write from a user copy. The capture service records the resulting `changeCount` and suppresses exactly that next self-authored observation; it must not suppress later copies of the same content.

## 3. Persistence and models

### SQLite schema

Schema migrations are applied transactionally through `PRAGMA user_version`.

`entries`

| Column | Type | Purpose |
| --- | --- | --- |
| `id` | TEXT PRIMARY KEY | UUID string |
| `captured_at` | REAL NOT NULL | Unix timestamp |
| `source_bundle_id` | TEXT | Frontmost bundle identifier |
| `source_app_name` | TEXT | Display name, or a safe fallback |
| `content_types` | TEXT NOT NULL | JSON array/encoded list for locked UI |
| `byte_size` | INTEGER NOT NULL | Sum of captured payload bytes |
| `is_pinned` | INTEGER NOT NULL DEFAULT 0 | Eviction exemption |
| `envelope_version` | INTEGER NOT NULL | Crypto migration discriminator |
| `ephemeral_public_key` | BLOB NOT NULL | P256 public representation |
| `hkdf_salt` | BLOB NOT NULL | Per-entry random salt |
| `nonce` | BLOB NOT NULL | AES-GCM nonce |
| `ciphertext` | BLOB NOT NULL | Encrypted serialized entry |
| `tag` | BLOB NOT NULL | AES-GCM authentication tag |

Indexes cover `captured_at DESC` and `(is_pinned, captured_at)`. SQLite uses WAL mode, foreign keys, a busy timeout, and parameterized statements. Database, WAL, and SHM files receive owner-only permissions where possible. Plaintext metadata is intentionally visible at rest; content and previews are not.

The configured maximum applies to unpinned entries. Pinned entries are additional and unbounded unless the product decision changes; the Settings UI must explain this.

### Serialized payload

`ClipboardPayloadV1` contains an ordered list of `(UTType identifier, bytes)` representations plus capture-time facts needed for restoration. Metadata duplicated inside the encrypted payload is treated as authoritative for unlocked display, while the plaintext columns are the locked projection. Decoding enforces a format version, size limits, valid lengths, and known representation handling before allocating large buffers.

### Key lifecycle

- On first launch, create a Secure Enclave P256 key-agreement private key protected with `.userPresence`, which supports Touch ID with login-password/passcode fallback.
- Store only its opaque `dataRepresentation` as a Keychain generic-password item scoped by a stable service/account pair and the application access group implied by local signing.
- Load the public key once and expose only a `PublicKeyEntryEncryptor` to capture.
- Never replace a missing or unreadable key silently while ciphertext exists. Show an unrecoverable-vault state offering panic wipe; otherwise silent regeneration would orphan data.
- Panic wipe closes the session, deletes database rows/files in a coordinated store operation, deletes the Keychain item, creates a fresh enclave key, and verifies a new encrypt/decrypt probe before resuming capture.

## 4. Complete planned repository tree

```text
EnClip/
├── Package.swift
├── Makefile
├── README.md
├── IMPLEMENTATION_PLAN.md
├── SECURITY.md
├── LICENSE                         # optional personal-use notice/selected license
├── Resources/
│   ├── Info.plist
│   ├── EnClip.entitlements
│   └── Assets.xcassets/
│       ├── Contents.json
│       └── AppIcon.appiconset/
│           └── Contents.json
├── scripts/
│   ├── bundle.sh
│   ├── run.sh
│   └── verify-bundle.sh
├── Sources/
│   └── EnClip/
│       ├── EnClipApp.swift
│       ├── AppDelegate.swift
│       ├── AppEnvironment.swift
│       ├── Models/
│       │   ├── ClipboardEntry.swift
│       │   ├── ClipboardMetadata.swift
│       │   ├── ClipboardRepresentation.swift
│       │   ├── EncryptedEnvelope.swift
│       │   └── VaultState.swift
│       ├── Capture/
│       │   ├── CaptureService.swift
│       │   ├── PasteboardReader.swift
│       │   ├── PasteboardChangeMonitor.swift
│       │   └── SourceApplicationProvider.swift
│       ├── Crypto/
│       │   ├── CryptoVault.swift
│       │   ├── EntryEncrypting.swift
│       │   ├── PublicKeyEntryEncryptor.swift
│       │   ├── VaultSession.swift
│       │   ├── SecureEnclaveKeyStore.swift
│       │   ├── AuthenticationService.swift
│       │   ├── EntryCodec.swift
│       │   └── SecureBytes.swift
│       ├── Storage/
│       │   ├── Store.swift
│       │   ├── SQLiteConnection.swift
│       │   ├── SQLiteStatement.swift
│       │   ├── SchemaMigrator.swift
│       │   └── EntryRepository.swift
│       ├── Retrieval/
│       │   ├── ClipboardWriter.swift
│       │   ├── PasteService.swift
│       │   └── AccessibilityPermission.swift
│       ├── Session/
│       │   ├── VaultSessionController.swift
│       │   ├── IdleLockController.swift
│       │   └── SystemLockObserver.swift
│       ├── Settings/
│       │   ├── AppSettings.swift
│       │   ├── SettingsStore.swift
│       │   └── LaunchAtLoginController.swift
│       ├── Hotkey/
│       │   ├── HotkeyManager.swift
│       │   └── HotkeyRecorder.swift
│       ├── Search/
│       │   └── FuzzyMatcher.swift
│       ├── UI/
│       │   ├── MenuBarRootView.swift
│       │   ├── LockedHistoryView.swift
│       │   ├── UnlockedHistoryView.swift
│       │   ├── EntryMetadataRow.swift
│       │   ├── EntryPreviewRow.swift
│       │   ├── EntryDetailView.swift
│       │   ├── SettingsView.swift
│       │   ├── PermissionStatusView.swift
│       │   └── Components/
│       │       ├── SearchField.swift
│       │       ├── EmptyStateView.swift
│       │       └── ErrorBanner.swift
│       └── Utilities/
│           ├── Logger.swift
│           ├── ByteCountFormatter+EnClip.swift
│           └── NotificationNames.swift
└── Tests/
    └── EnClipTests/
        ├── EntryCodecTests.swift
        ├── PublicKeyEntryEncryptorTests.swift
        ├── VaultSessionTests.swift
        ├── EntryRepositoryTests.swift
        ├── RingBufferTests.swift
        ├── DedupeTests.swift
        ├── ClipboardRestorationTests.swift
        ├── FuzzyMatcherTests.swift
        ├── SettingsStoreTests.swift
        ├── TestDatabase.swift
        ├── SoftwareKeyAgreementKey.swift
        └── Fixtures.swift
```

Generated `.build/` and `build/EnClip.app/` are ignored and are not source-tree entries.

## 5. Per-file responsibilities

### Root, resources, and scripts

- `Package.swift`: macOS 14 executable and test targets; links AppKit, SwiftUI, CryptoKit, LocalAuthentication, Security, Carbon, ServiceManagement, and SQLite3 without external packages. Add a system-library target/module map only if the host toolchain does not expose `SQLite3` directly.
- `Makefile`: stable non-interactive entry points for build, bundle, run, test, and clean. `run` depends on `bundle` and launches the exact built application.
- `README.md`: prerequisites, security model, local signing setup, commands, permissions, troubleshooting, and the manual test checklist.
- `SECURITY.md`: threat model, plaintext metadata disclosure, single-process capability boundary, Secure Enclave assumptions, backup/recovery behavior, and honest limits of zeroing Swift values.
- `Info.plist`: bundle identity, executable, versions, minimum OS, `LSUIElement=true`, copyright, and only genuinely required privacy usage strings.
- `EnClip.entitlements`: minimal entitlements established by the Phase 0 spike; no network or sandbox entitlement unless proven necessary. Accessibility event synthesis itself does not require Apple Events.
- asset catalog: valid placeholder/app icons without runtime dependencies.
- `bundle.sh`: builds release/debug as requested, creates bundle directories, copies executable/resources, stamps the plist, and signs the completed bundle using a configurable identity (default ad hoc only if the spike passes).
- `run.sh`: terminates an already running EnClip instance, then opens the newly bundled app; fails clearly if bundling failed.
- `verify-bundle.sh`: validates plist keys, bundle layout, linked libraries, codesign integrity/designated requirement, and absence of unexpected network-linked third-party frameworks.

### Application composition

- `EnClipApp.swift`: declares `MenuBarExtra` and `Settings`, injects the environment, and keeps lifecycle code minimal.
- `AppDelegate.swift`: handles activation/popover coordination needed by Carbon hotkeys and termination-time locking.
- `AppEnvironment.swift`: composition root; constructs settings, repository, public-key encryptor, capture service, session controller, hotkey, and permission services. This is the only layer allowed to see both capture and read-side objects.

### Models

- `ClipboardEntry.swift`: decrypted, in-memory entry and restoration helpers; never `Codable` to UserDefaults or logs.
- `ClipboardMetadata.swift`: non-secret row projection used while locked.
- `ClipboardRepresentation.swift`: supported pasteboard type identifier and mutable byte payload.
- `EncryptedEnvelope.swift`: validated versioned crypto fields, with no plaintext.
- `VaultState.swift`: locked, unlocking, unlocked, unrecoverable-key, and error states for UI/state-machine enforcement.

### Capture

- `CaptureService.swift`: coordinates change observation, pause state, canonical dedupe, encryption, persistence, and exact suppression of self-generated clipboard writes.
- `PasteboardReader.swift`: reads all supported forms, including concealed/transient items, with deterministic precedence and size accounting. Uses newer detect/access-behavior APIs only behind runtime availability checks.
- `PasteboardChangeMonitor.swift`: owns timer lifetime and `changeCount` transitions; testable clock/pasteboard abstractions avoid flaky timing tests.
- `SourceApplicationProvider.swift`: snapshots `NSWorkspace.shared.frontmostApplication` bundle ID/name at detection time.

### Cryptography

- `CryptoVault.swift`: key lifecycle facade and creation of encrypt-only capabilities/authenticated sessions; coordinates recovery and panic-wipe key replacement.
- `EntryEncrypting.swift`: narrow protocol accepting serialized bytes and returning an envelope; has no decrypt method.
- `PublicKeyEntryEncryptor.swift`: ephemeral ECDH, HKDF, AES-GCM implementation using only a public key.
- `VaultSession.swift`: decrypts envelopes with the authenticated key and owns mutable decrypted buffers until relock.
- `SecureEnclaveKeyStore.swift`: creates/reconstitutes access-controlled Secure Enclave keys, stores opaque representation in Keychain, returns the public key without prompting, and reports key-loss states.
- `AuthenticationService.swift`: `LAContext` creation/evaluation, policy availability, localized reasons, cancellation, lockout, and password-fallback error mapping.
- `EntryCodec.swift`: deterministic, versioned binary property-list serialization with defensive decode limits.
- `SecureBytes.swift`: best-effort mutable-memory wrapper using scoped `Data`/raw-buffer overwrites, marked to discourage accidental copies; documents that Swift/Foundation/SwiftUI can create copies that cannot be guaranteed erased.

### Storage

- `Store.swift`: actor or serial executor defining transaction boundaries and filesystem lifecycle.
- `SQLiteConnection.swift`: opens/configures/closes SQLite and translates error codes without interpolated SQL.
- `SQLiteStatement.swift`: prepared statement binding and typed column access with strict blob-length checks.
- `SchemaMigrator.swift`: creates/upgrades schema using `user_version` and transactions.
- `EntryRepository.swift`: CRUD, metadata projection, envelope fetch, pin changes, clear-all, consecutive-entry lookup, and deterministic eviction of oldest unpinned entries.

### Retrieval, session, settings, hotkey, and search

- `ClipboardWriter.swift`: faithfully restores supported representations and publishes the self-write `changeCount` token.
- `PasteService.swift`: optionally emits key-down/up Command-V events and reports degradation to copy-only.
- `AccessibilityPermission.swift`: checks trust, opens the system prompt/settings only in response to a user action, and publishes permission state.
- `VaultSessionController.swift`: single UI-facing state machine; unlocks, loads/decrypts, exposes search-safe rows, routes actions, and relocks atomically.
- `IdleLockController.swift`: monotonic timer reset by relevant user interaction, never by passive capture.
- `SystemLockObserver.swift`: subscribes to workspace sleep/wake and distributed screen lock/unlock notifications; relocks on sleep/lock and never auto-unlocks.
- `AppSettings.swift`: validated settings model and defaults: 50 unpinned entries, 60-second idle lock, capture enabled, direct paste disabled, launch at login disabled, and a documented default hotkey.
- `SettingsStore.swift`: typed UserDefaults persistence and change observation; clamps unsafe/invalid input.
- `LaunchAtLoginController.swift`: wraps `SMAppService.mainApp`, status/error handling, and user-driven registration changes.
- `HotkeyManager.swift`: registers/unregisters Carbon hotkeys, handles conflicts, and asks the app coordinator to reveal the picker.
- `HotkeyRecorder.swift`: captures and validates modifier/key combinations without third-party code.
- `FuzzyMatcher.swift`: deterministic, case/diacritic-insensitive scoring over decrypted text and metadata; holds no persistent index.

### UI

- `MenuBarRootView.swift`: switches exclusively on `VaultState`; its locked branch is passed metadata-only view models.
- `LockedHistoryView.swift`: metadata list, unlock, pause state, settings, and panic wipe; no preview-shaped field exists in its view model.
- `UnlockedHistoryView.swift`: search, keyboard selection, Return-to-copy, pin controls, direct-paste action, and relock.
- `EntryMetadataRow.swift`: timestamp/source/type/size only.
- `EntryPreviewRow.swift`: unlocked-only compact preview with representation-specific rendering.
- `EntryDetailView.swift`: unlocked-only full detail and copy/paste actions.
- `SettingsView.swift`: validated controls plus launch-at-login and Accessibility status.
- `PermissionStatusView.swift`: permission explanation and user-initiated route to system settings.
- components: reusable search, empty, and error presentation without retaining decrypted models after teardown.
- `Logger.swift`: OSLog categories and privacy annotations; content, filenames, ciphertext, key material, queries, and previews are never logged.

### Tests

- codec tests cover round trips, versions, malformed lengths, unknown types, and large payload boundaries.
- encryptor/session tests inject a software P256 private key while exercising the production envelope algorithm, authentication failures, tampering, and wrong-key behavior.
- repository/ring tests use isolated temporary SQLite databases and cover pinned/unpinned limits, ordering, transactions, restart persistence, and wipe.
- dedupe tests cover consecutive equality, non-consecutive repeats, multiple representations, and self-write suppression.
- restoration tests validate registered types and bytes without synthesizing real keystrokes.
- search/settings tests validate deterministic ranking and defaults/clamping.

## 6. Phased milestones and acceptance criteria

### Phase 0 — Scaffold and security feasibility spike

Deliverables:

- Create the Swift package, minimal menu bar app, Settings scene, plist, entitlements, scripts, Makefile, logging policy, and test target.
- Implement a temporary diagnostic exercised manually from the bundled app: create an access-controlled enclave key, persist/reload its representation, derive its public key without prompting, encrypt with an ephemeral software key, authenticate, and decrypt via ECDH.
- Test ad-hoc signing across app restart. If identity stability or Keychain ACL behavior fails, create/use a documented local self-signed code-signing certificate and make the signing identity configurable.
- Confirm that app restart preserves access to the same Keychain item and that changing the signing identity produces a controlled error instead of data loss.

Acceptance criteria:

- `make build`, `make test`, `make bundle`, and `make run` work non-interactively from the repository root.
- `build/EnClip.app` has no Dock icon and displays a menu bar item and Settings window.
- `codesign --verify --deep --strict` succeeds and `verify-bundle.sh` passes.
- On actual supported hardware, the bundled app completes the Secure Enclave round trip after Touch ID or password fallback, including after relaunch.
- The chosen local-signing procedure is written in `README.md`; this phase does not pass on simulator/software-key evidence alone.

### Phase 1 — Unconditional capture, encrypted storage, locked UI

Deliverables:

- Add models, pasteboard monitoring/reading, source attribution, codec, public-key encryptor, SQLite schema/repository, dedupe, settings defaults, and metadata-only locked list.
- Capture text, RTF, HTML, PNG/TIFF images, and file URLs. Preserve all applicable representations from each pasteboard item.
- Implement pause/resume and configurable max history with pinned-aware eviction internally, even though pin controls arrive later.
- Add unit tests using the software P256 stand-in and temporary databases.

Acceptance criteria:

- Supported copies appear within 1.5 seconds with correct timestamp, best-effort source app, types, and byte size.
- Items marked concealed/transient are captured in a dedicated manual test.
- Database inspection finds metadata and crypto fields but no payload plaintext or preview fragments; plaintext searches over the database, WAL, and SHM do not find known test secrets after checkpoint/close.
- The capture path completes without `LAContext` or user prompts, including while the UI remains locked.
- Consecutive identical copies produce one entry; a later non-consecutive identical copy produces a new entry.
- Exceeding N deletes the oldest unpinned ciphertext transactionally.
- Locked views and logs reveal no content.
- `make build && make test && make bundle` passes and the app remains runnable.

### Phase 2 — Authenticated read session, restoration, and relock

Deliverables:

- Add explicit unlock, authenticated enclave key agreement, in-memory decoding, unlocked list/detail, copy-back, session state machine, best-effort buffer wipe, and relock observers.
- Add idle timeout and popover-close relock. Treat screen lock, sleep, panic events, and termination as immediate relock triggers.
- Handle corrupt/wrong-key rows individually and preserve capture availability during read errors.

Acceptance criteria:

- Opening history while locked never displays content; Unlock prompts for Touch ID with password fallback.
- Successful authentication reveals accurate content and representations; cancellation leaves the vault locked.
- Return/click restores text, RTF/HTML, images, and file URLs in manual format-specific tests.
- Capture continues while locked, during an unlock prompt, and after relock.
- Closing the popover, reaching configured idle time, locking the screen, or sleeping clears decrypted view models/search state and requires fresh authentication.
- A memory-lifecycle test confirms wipe hooks execute, while `SECURITY.md` explicitly states that complete erasure cannot be guaranteed under Swift copy-on-write/framework rendering.
- `make build && make test && make bundle` passes and the app remains runnable.

### Phase 3 — Search, pins, wipe, settings, login, and hotkey

Deliverables:

- Add in-memory fuzzy search, pin/unpin, panic wipe with confirmation, full Settings UI, `SMAppService` launch at login, and Carbon global hotkey.
- Make live setting changes safe: lowering N evicts only unpinned entries; reducing timeout can immediately relock if already overdue; pausing capture is persisted.
- Add keyboard navigation and error/empty states.

Acceptance criteria:

- Search returns useful deterministic results across decrypted text and source/type metadata and leaves no persistent index/query.
- Pinned entries survive unpinned-limit eviction; unpinning re-applies the limit deterministically.
- Panic wipe closes the session, removes all rows/ciphertext and the old Keychain item, creates a distinct working key, and cannot decrypt a retained old-envelope test fixture.
- Settings persist across restart and invalid values are rejected/clamped.
- Launch-at-login status matches `SMAppService` state after enable/disable and relaunch.
- The chosen global hotkey opens/focuses the picker; conflicts are reported without losing the last valid binding.
- `make build && make test && make bundle` passes and the app remains runnable.

### Phase 4 — Direct paste, newer pasteboard APIs, and hardening

Deliverables:

- Add Accessibility permission UI and CGEvent Command-V behavior with copy-only fallback.
- Conditionally adopt macOS 15.4+/26 pasteboard access/detection APIs after verifying exact SDK availability and semantics; preserve the polling fallback on macOS 14.
- Complete accessibility, performance, corruption, privacy, permission, and lifecycle polish.
- Audit logging, strings, database artifacts, crash paths, memory retention, and bundle contents.

Acceptance criteria:

- With Accessibility granted, direct paste restores the selected entry then sends one Command-V to the previously active application.
- Without permission, it restores the clipboard, sends no event, explains copy-only behavior, and does not repeatedly prompt.
- The app builds with the minimum supported toolchain; newer API references are availability-guarded and macOS 14 behavior remains functional.
- Capturing a large image does not block menu interaction noticeably; size/representation limits and errors are graceful and documented.
- No outbound sockets, analytics, update checks, remote assets, or third-party runtime frameworks exist; a runtime network observation smoke test remains silent.
- VoiceOver labels, keyboard navigation, contrast, and reduced-motion behavior are manually checked.
- The complete manual security checklist passes, and `make clean && make build && make test && make bundle` succeeds from a fresh checkout.

## 7. Build, run, and test loop

Prerequisites are a Swift 5.10+ toolchain/Xcode Command Line Tools, macOS 14+, and Secure Enclave hardware for manual security tests.

The normal agent loop is:

```sh
make build
make test
make bundle
make run
```

- `make build`: `swift build`, with warnings treated as review items and no network dependency resolution.
- `make test`: `swift test` against software P256 and temporary storage; it must not invoke biometric or Accessibility prompts.
- `make bundle`: release/debug build as configured, deterministic bundle assembly, resource copy, signing, then bundle verification.
- `make run`: bundles, replaces only the running EnClip process, and opens the local app.
- `make clean`: removes only repository-local `.build` and `build` outputs after resolving and validating both paths.

Before completing any phase, run the clean sequence specified in its acceptance criteria and perform the phase's manual checklist. CI, if later added, can cover software-key tests and bundle shape but cannot certify Secure Enclave, Touch ID, screen-lock, login-item, or Accessibility behavior.

## 8. Cross-phase manual test checklist

- First launch, repeat launch, changed signing identity, missing Keychain item, unavailable Secure Enclave, Touch ID success/cancel/failure/lockout/password fallback.
- Capture each supported type from Apple and third-party apps, multi-item pasteboards, concealed/transient types, rapid repeated copies, large images, deleted/moved file URLs, and unknown types.
- Inspect SQLite main/WAL/SHM files and application logs for known secret markers before and after relock, eviction, and wipe.
- Unlock while copies arrive; relock on popover close, idle, screen lock, sleep, app termination, and panic wipe.
- Restore each representation; ensure self-restoration is not recaptured once and ordinary future identical copies are captured.
- Pin above the history limit, lower the limit, unpin, restart, and verify ordering/eviction.
- Hotkey conflict/change/restart; launch-at-login enable/disable; Accessibility denied/granted/revoked; direct paste target-app focus.
- Corrupt one envelope field and confirm only that entry fails while capture and other entries remain usable.

## 9. Security and implementation review gates

At the end of every phase, review these invariants:

- No API reachable through `EntryEncrypting` can decrypt.
- No stored field, log, UserDefaults value, accessibility label, notification payload, or restoration cache contains content plaintext.
- Every envelope authenticates its format and encryption parameters; malformed input fails closed.
- All SQLite mutation and eviction operations are transactional.
- Relock first removes UI/search references, then wipes owned buffers and invalidates authentication state.
- Capture is independent of UI and authentication state except for an explicit pause or unrecoverable encryption-key failure.
- Errors do not silently delete ciphertext or replace the key.

## 10. Open questions and spec ambiguities

1. **Pinned capacity:** Does max entries N count only unpinned entries (recommended and assumed), or all entries while merely exempting pins and allowing the total to exceed N? A separate maximum for pins may be desirable to prevent unbounded disk use.
2. **Authentication semantics:** “Auth every time” appears to mean every locked-to-unlocked transition, not a prompt for every row decrypted. The plan assumes one fresh authenticated `LAContext` per visible session and no reuse across relocks.
3. **Access-control policy:** `.userPresence` is assumed because the requirement explicitly asks for password fallback. `.biometryCurrentSet` generally expresses a different policy and can invalidate access when enrolled biometrics change; should a stricter biometric-only mode be optional?
4. **Popover lifecycle:** SwiftUI `MenuBarExtra` does not expose every popover-close lifecycle detail uniformly. Is a small AppKit status-item/popover coordinator acceptable if reliable immediate close-to-lock behavior cannot be achieved with pure `MenuBarExtra`?
5. **Default hotkey:** The spec does not name one. The implementation needs a collision-resistant default (for example Control-Option-Command-V) or should begin unassigned.
6. **Multiple pasteboard items:** Should one change create one history entry containing all items (recommended for faithful restoration), or one entry per pasteboard item?
7. **Unknown/custom types:** “Capture everything” names required formats but could imply arbitrary pasteboard types. Should EnClip encrypt every data-backed type subject to a safety cap, or only the named families while recording other advertised identifiers?
8. **Payload limits:** No per-entry or total-byte ceiling is specified. A malicious/huge pasteboard can exhaust memory or disk even with an entry-count limit. Define a maximum representation/entry size and user-visible failure behavior.
9. **Dedupe identity:** The plan compares canonical content only and ignores timestamp/source app. Confirm whether copying identical content from a different app consecutively should be deduplicated.
10. **File URLs:** Should EnClip store only URL values (recommended) or capture file contents? The latter conflicts with predictable limits and is not implied by normal pasteboard restoration.
11. **Direct paste focus:** When invoked from the menu UI, should the app automatically reactivate the previously frontmost app before Command-V? The plan assumes yes and needs a short, tested focus handoff delay.
12. **Panic-wipe durability:** SQLite deletion plus key destruction makes remaining pages cryptographically useless, but guaranteed physical erasure on APFS/SSD is not possible. Is cryptographic erasure the accepted definition?
13. **New pasteboard APIs:** The exact API names/availability in the installed SDK must be confirmed during implementation; “macOS 15.4+/26” spans evolving SDK naming and may require conditional compilation as well as runtime checks.
14. **Signing identity:** If ad-hoc signing does not provide stable Keychain/Secure Enclave behavior across rebuilds, may setup create and document a local self-signed code-signing identity? The spec flags this but final user preference is needed before automating certificate creation.
15. **App Sandbox:** The plan assumes an unsandboxed personal app, consistent with CGEvent, Carbon, direct SQLite access, and local-only distribution. Confirm that sandboxing is not desired.
