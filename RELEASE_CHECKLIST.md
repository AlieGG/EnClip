# Release checklist

EnClip does not yet publish official binaries. Use this checklist before the first release and for every release afterward.

## Source

- [ ] Confirm the version in `Resources/Info.plist` and update `CHANGELOG.md`.
- [ ] Run `make clean`, `make doctor`, `make audit`, and `make test` from a fresh checkout.
- [ ] Review every dependency and generated artifact. EnClip currently has no third-party packages.
- [ ] Confirm `git status --ignored` contains no databases, clipboard exports, signing material, personal screenshots, or local configuration intended for publication.
- [ ] Review the complete commit range for secrets and personal paths, not just the final tree.

## Security and privacy

- [ ] Run format-restoration tests for text, RTF/HTML, images, and file URLs on supported macOS versions.
- [ ] Test Touch ID success, cancellation, failure, password fallback, sleep, screen lock, and idle relock.
- [ ] Test Accessibility denied, granted, and revoked states.
- [ ] Inspect SQLite, WAL, and SHM files for known plaintext test markers.
- [ ] Observe the process at runtime and confirm it opens no network sockets.
- [ ] Complete an independent code/security review before describing EnClip as security-audited.

## Binary distribution

- [ ] Build Release configuration from a clean, immutable commit.
- [ ] Sign with an Apple Developer ID Application certificate—not an ad-hoc or self-signed development identity.
- [ ] Harden runtime/signing settings as appropriate and verify entitlements are minimal.
- [ ] Notarize with Apple and staple the notarization ticket.
- [ ] Verify Gatekeeper assessment on a separate Mac or clean user account.
- [ ] Publish checksums and the exact source commit for every artifact.
- [ ] Confirm update/distribution instructions do not encourage bypassing Gatekeeper.
