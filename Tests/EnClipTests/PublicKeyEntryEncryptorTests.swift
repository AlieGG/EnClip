import CryptoKit
import Foundation
import XCTest
@testable import EnClip

final class PublicKeyEntryEncryptorTests: XCTestCase {
    func testProductionEnvelopeRoundTripWithSoftwareKey() throws {
        let privateKey = P256.KeyAgreement.PrivateKey()
        let encryptor = PublicKeyEntryEncryptor(publicKey: privateKey.publicKey)
        let plaintext = Data("production-path secret".utf8)

        let envelope = try encryptor.encrypt(plaintext)
        let ephemeralPublicKey = try P256.KeyAgreement.PublicKey(
            x963Representation: envelope.ephemeralPublicKey
        )
        let sharedSecret = try privateKey.sharedSecretFromKeyAgreement(with: ephemeralPublicKey)
        let symmetricKey = sharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: envelope.hkdfSalt,
            sharedInfo: Data("EnClip.EntryEnvelope.v1".utf8),
            outputByteCount: 32
        )
        let sealedBox = try AES.GCM.SealedBox(
            nonce: AES.GCM.Nonce(data: envelope.nonce),
            ciphertext: envelope.ciphertext,
            tag: envelope.tag
        )

        XCTAssertEqual(try AES.GCM.open(sealedBox, using: symmetricKey), plaintext)
        XCTAssertNotEqual(envelope.ciphertext, plaintext)
    }
}
