import CryptoKit
import Foundation
import LocalAuthentication
import Security

final class SecureEnclaveKeyStore {
    private let service = "local.enclip.EnClip"
    private let account = "vault-key-v1"
    private let accessMigrationKey = "enclipKeyAccessMigrationVersion"

    func loadOrCreatePublicKey() throws -> P256.KeyAgreement.PublicKey {
        guard SecureEnclave.isAvailable else {
            throw VaultKeyError.secureEnclaveUnavailable
        }

        if let representation = try loadRepresentation() {
            return try SecureEnclave.P256.KeyAgreement.PrivateKey(
                dataRepresentation: representation
            ).publicKey
        }

        let accessControl = try makeAccessControl()
        let privateKey = try SecureEnclave.P256.KeyAgreement.PrivateKey(
            accessControl: accessControl
        )
        try saveRepresentation(privateKey.dataRepresentation)
        return privateKey.publicKey
    }

    func loadAuthenticatedPrivateKey(
        context: LAContext
    ) throws -> SecureEnclave.P256.KeyAgreement.PrivateKey {
        guard let representation = try loadRepresentation() else {
            throw VaultKeyError.missingKey
        }
        return try SecureEnclave.P256.KeyAgreement.PrivateKey(
            dataRepresentation: representation,
            authenticationContext: context
        )
    }

    func deleteKey() throws {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw VaultKeyError.keychain(status)
        }
    }

    private func makeAccessControl() throws -> SecAccessControl {
        var unmanagedError: Unmanaged<CFError>?
        guard let accessControl = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.privateKeyUsage, .userPresence],
            &unmanagedError
        ) else {
            throw unmanagedError?.takeRetainedValue() ?? VaultKeyError.accessControlCreationFailed
        }
        return accessControl
    }

    private func loadRepresentation() throws -> Data? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw VaultKeyError.keychain(status) }
        guard let data = result as? Data else { throw VaultKeyError.invalidRepresentation }
        try migrateAccessIfNeeded()
        return data
    }

    private func saveRepresentation(_ data: Data) throws {
        let access = try makeTrustedApplicationAccess()
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecAttrAccess: access,
            kSecValueData: data
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw VaultKeyError.keychain(status) }
        UserDefaults.standard.set(1, forKey: accessMigrationKey)
    }

    private func migrateAccessIfNeeded() throws {
        guard UserDefaults.standard.integer(forKey: accessMigrationKey) < 1 else { return }
        let access = try makeTrustedApplicationAccess()
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let attributes: [CFString: Any] = [kSecAttrAccess: access]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard status == errSecSuccess else { throw VaultKeyError.keychain(status) }
        UserDefaults.standard.set(1, forKey: accessMigrationKey)
    }

    private func makeTrustedApplicationAccess() throws -> SecAccess {
        guard let executablePath = Bundle.main.executablePath else {
            throw VaultKeyError.missingExecutablePath
        }
        var trustedApplication: SecTrustedApplication?
        let trustedStatus = SecTrustedApplicationCreateFromPath(
            executablePath,
            &trustedApplication
        )
        guard trustedStatus == errSecSuccess, let trustedApplication else {
            throw VaultKeyError.accessCreationFailed(trustedStatus)
        }

        var access: SecAccess?
        let accessStatus = SecAccessCreate(
            "EnClip Secure Enclave key representation" as CFString,
            [trustedApplication] as CFArray,
            &access
        )
        guard accessStatus == errSecSuccess, let access else {
            throw VaultKeyError.accessCreationFailed(accessStatus)
        }
        return access
    }
}

enum VaultKeyError: LocalizedError {
    case secureEnclaveUnavailable
    case accessControlCreationFailed
    case invalidRepresentation
    case missingKey
    case missingExecutablePath
    case accessCreationFailed(OSStatus)
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .secureEnclaveUnavailable:
            return "The Secure Enclave is unavailable. Capture cannot start safely."
        case .accessControlCreationFailed:
            return "Could not create the vault key access-control policy."
        case .invalidRepresentation:
            return "The saved vault key representation is invalid."
        case .missingKey:
            return "The vault key is missing. Encrypted history cannot be opened."
        case .missingExecutablePath:
            return "EnClip could not resolve its signed executable path."
        case .accessCreationFailed(let status):
            return "Could not create the Keychain application access list (\(status))."
        case .keychain(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
            return "Keychain error \(status): \(message)"
        }
    }
}
