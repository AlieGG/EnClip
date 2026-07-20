# Contributing to EnClip

Thank you for helping improve EnClip. Clipboard managers process unusually sensitive data, so changes are reviewed with a conservative security standard.

## Before opening an issue

- Search existing issues first.
- Include your macOS version, Mac model/architecture, and the EnClip commit or release.
- Never attach clipboard history databases, Keychain exports, crash dumps containing clipboard contents, or screenshots with secrets.
- Use the security-reporting process in [SECURITY.md](SECURITY.md) for vulnerabilities.

## Development workflow

```sh
make doctor
make test
make bundle
make verify
```

Pull requests should:

- Explain the user-facing behavior and security impact.
- Include focused tests for changed logic.
- Avoid logging clipboard contents, filenames, search queries, ciphertext, key material, or decrypted previews.
- Preserve the encrypt-only capture boundary.
- Avoid adding dependencies unless the benefit and supply-chain impact are documented.
- Pass `make test` and `make verify`.

## Contributor licensing

Small fixes and review feedback are welcome. Before accepting substantial external code contributions, the project will establish a contributor agreement that preserves the maintainer’s ability to offer EnClip under additional licenses in the future. Please open an issue before investing in a large pull request.

Unless a separate written agreement applies, accepted contributions are provided under the repository’s GNU AGPL v3 license.
