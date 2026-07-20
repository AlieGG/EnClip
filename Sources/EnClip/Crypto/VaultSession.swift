import CryptoKit
import Foundation
import LocalAuthentication

final class VaultSession {
    private let privateKey: SecureEnclave.P256.KeyAgreement.PrivateKey
    private let context: LAContext
    private let sharedInfo: Data

    init(
        privateKey: SecureEnclave.P256.KeyAgreement.PrivateKey,
        context: LAContext,
        sharedInfo: Data = EntryCryptoContext.enClip
    ) {
        self.privateKey = privateKey
        self.context = context
        self.sharedInfo = sharedInfo
    }

    func decrypt(_ stored: StoredEncryptedEntry) throws -> DecryptedClipboardEntry {
        let envelope = stored.envelope
        guard envelope.version == 1 else { throw VaultSessionError.unsupportedEnvelope }
        let ephemeralKey = try P256.KeyAgreement.PublicKey(
            x963Representation: envelope.ephemeralPublicKey
        )
        let secret = try privateKey.sharedSecretFromKeyAgreement(with: ephemeralKey)
        let key = secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: envelope.hkdfSalt,
            sharedInfo: sharedInfo,
            outputByteCount: 32
        )
        let sealed = try AES.GCM.SealedBox(
            nonce: AES.GCM.Nonce(data: envelope.nonce),
            ciphertext: envelope.ciphertext,
            tag: envelope.tag
        )
        let plaintext = try AES.GCM.open(sealed, using: key)
        return DecryptedClipboardEntry(
            metadata: stored.metadata,
            payload: try EntryCodec.decode(plaintext)
        )
    }

    func invalidate() {
        context.invalidate()
    }
}

enum VaultSessionError: LocalizedError {
    case unsupportedEnvelope
    var errorDescription: String? { "Unsupported encrypted-envelope version." }
}
