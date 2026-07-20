import Foundation

struct ClipboardMetadata: Identifiable, Equatable, Sendable {
    let id: UUID
    let capturedAt: Date
    let sourceBundleID: String?
    let sourceAppName: String
    let contentTypes: [String]
    let byteSize: Int
    let isPinned: Bool
}

struct ClipboardRepresentation: Codable, Equatable, Sendable {
    let typeIdentifier: String
    var data: Data
}

struct ClipboardItemPayload: Codable, Equatable, Sendable {
    var representations: [ClipboardRepresentation]
}

struct ClipboardPayload: Codable, Equatable, Sendable {
    let version: Int
    var items: [ClipboardItemPayload]
}

struct EncryptedEnvelope: Equatable, Sendable {
    let version: Int
    let ephemeralPublicKey: Data
    let hkdfSalt: Data
    let nonce: Data
    let ciphertext: Data
    let tag: Data
}

struct StoredEncryptedEntry: Equatable, Sendable {
    let metadata: ClipboardMetadata
    let envelope: EncryptedEnvelope
}

struct DecryptedClipboardEntry: Identifiable, Equatable {
    var id: UUID { metadata.id }
    var metadata: ClipboardMetadata
    var payload: ClipboardPayload
}

enum VaultState: Equatable {
    case locked
    case unlocking
    case unlocked
}
