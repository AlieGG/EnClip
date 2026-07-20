# Security policy and model

EnClip processes clipboard contents, which frequently include passwords, tokens, private messages, files, and other sensitive material. Security reports are treated as a priority.

## Reporting a vulnerability

Use GitHub private vulnerability reporting for this repository when it is available. If that option is unavailable, open a minimal issue asking the maintainer for a private contact channel; do not include exploit details, clipboard contents, database files, Keychain exports, or other secrets in a public issue.

Include the affected commit or release, macOS version, hardware model, reproduction conditions, expected impact, and whether the issue requires local access or user interaction.

## Supported versions

Until the first stable release, only the latest commit on `main` receives security fixes. EnClip is beta software and has not received an independent security audit.

## Security architecture

EnClip’s background capture path receives an encrypt-only public-key capability. The production vault uses a Secure Enclave P256 key-agreement key protected by `privateKeyUsage` and `userPresence`. Each captured payload is encrypted with ephemeral P256 ECDH, HKDF-SHA256, and AES-GCM before it is handed to SQLite.

The store accepts ciphertext envelopes and intentionally plaintext operational metadata. Its schema has no plaintext payload or preview column. The consecutive-copy digest exists only in memory.

The read path authenticates with a fresh `LAContext` and constructs a separate `VaultSession` holding the authenticated private-key capability. Relock drops decrypted view models, overwrites directly owned `Data` storage where feasible, invalidates the context, and destroys the session. Capture never receives the authenticated session.

EnClip contains no networking implementation, analytics, update checks, or third-party runtime dependencies.

## Threat model

EnClip is designed to reduce exposure from casual access to a logged-in Mac, inspection of the SQLite database, and offline access to copied database files. It is not designed to protect against:

- Malware or an attacker executing code as the current user.
- A compromised EnClip process or malicious replacement binary trusted by the user.
- Clipboard observation before EnClip encrypts a copy.
- Screen capture, accessibility abuse, input monitoring, or another clipboard manager.
- Secrets remaining in the source application, destination application, or system pasteboard.
- Physical-memory or advanced forensic attacks against a running authenticated session.

## Important limitations

- The encrypt/read capability split is an architectural boundary inside one process, not protection from arbitrary code execution in that process.
- Swift copy-on-write storage, framework rendering, and system pasteboard APIs can create plaintext copies that EnClip cannot prove were overwritten. Buffer wiping is best effort.
- Capture time, source application, advertised content types, byte size, and pin state are stored in plaintext. The locked UI does not display this metadata.
- APFS and SSD behavior make guaranteed physical byte erasure impractical. Panic wipe uses cryptographic erasure by destroying the key representation and deleting ciphertext.
- A missing or unreadable key is never silently regenerated while ciphertext exists.
- Payload limits reduce memory-exhaustion risk but intentionally reject content above the documented limits.
- macOS pasteboard and Accessibility controls remain authoritative. EnClip does not bypass a denial.
- Direct paste restores content to the system clipboard before synthesizing `⌘V`; clipboard exposure therefore follows normal macOS behavior.
