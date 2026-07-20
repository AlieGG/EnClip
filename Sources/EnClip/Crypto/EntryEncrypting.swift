import CryptoKit
import Foundation

protocol EntryEncrypting {
    func encrypt(_ plaintext: Data) throws -> EncryptedEnvelope
}

struct PublicKeyEntryEncryptor: EntryEncrypting {
    private let publicKey: P256.KeyAgreement.PublicKey
    private let sharedInfo: Data

    init(
        publicKey: P256.KeyAgreement.PublicKey,
        sharedInfo: Data = EntryCryptoContext.enClip
    ) {
        self.publicKey = publicKey
        self.sharedInfo = sharedInfo
    }

    func encrypt(_ plaintext: Data) throws -> EncryptedEnvelope {
        let ephemeralKey = P256.KeyAgreement.PrivateKey()
        let secret = try ephemeralKey.sharedSecretFromKeyAgreement(with: publicKey)
        let salt = Self.randomBytes(count: 32)
        let symmetricKey = secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: salt,
            sharedInfo: sharedInfo,
            outputByteCount: 32
        )
        let sealed = try AES.GCM.seal(plaintext, using: symmetricKey)
        return EncryptedEnvelope(
            version: 1,
            ephemeralPublicKey: ephemeralKey.publicKey.x963Representation,
            hkdfSalt: salt,
            nonce: sealed.nonce.withUnsafeBytes { Data($0) },
            ciphertext: sealed.ciphertext,
            tag: sealed.tag
        )
    }

    private static func randomBytes(count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }
}
