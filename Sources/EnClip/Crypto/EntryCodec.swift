import Foundation

enum EntryCodec {
    static func encode(_ payload: ClipboardPayload) throws -> Data {
        try ClipboardPayloadLimits.validate(payload)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let encoded = try encoder.encode(payload)
        guard encoded.count <= ClipboardPayloadLimits.maximumEncodedBytes else {
            throw ClipboardPayloadLimitError.encodedPayloadTooLarge(encoded.count)
        }
        return encoded
    }

    static func decode(_ data: Data) throws -> ClipboardPayload {
        guard data.count <= ClipboardPayloadLimits.maximumEncodedBytes else {
            throw ClipboardPayloadLimitError.encodedPayloadTooLarge(data.count)
        }
        let payload = try PropertyListDecoder().decode(ClipboardPayload.self, from: data)
        guard payload.version == 1 else {
            throw EntryCodecError.unsupportedVersion(payload.version)
        }
        try ClipboardPayloadLimits.validate(payload)
        return payload
    }
}

enum EntryCodecError: LocalizedError {
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "Unsupported clipboard payload version: \(version)."
        }
    }
}
