import CryptoKit
import Foundation

struct ConsecutiveDigestTracker {
    private var previousDigest: Data?

    mutating func shouldAccept(_ serializedPayload: Data) -> Bool {
        let digest = Data(SHA256.hash(data: serializedPayload))
        guard digest != previousDigest else { return false }
        previousDigest = digest
        return true
    }
}
