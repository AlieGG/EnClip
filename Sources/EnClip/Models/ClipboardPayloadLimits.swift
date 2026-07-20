import Foundation

enum ClipboardPayloadLimits {
    static let maximumItems = 128
    static let maximumRepresentationsPerItem = 32
    static let maximumRepresentationBytes = 50 * 1_024 * 1_024
    static let maximumTotalBytes = 100 * 1_024 * 1_024
    static let maximumEncodedBytes = 105 * 1_024 * 1_024
    static let maximumTypeIdentifierBytes = 1_024

    static func validate(_ payload: ClipboardPayload) throws {
        guard payload.items.count <= maximumItems else {
            throw ClipboardPayloadLimitError.tooManyItems(payload.items.count)
        }
        var totalBytes = 0
        for item in payload.items {
            guard item.representations.count <= maximumRepresentationsPerItem else {
                throw ClipboardPayloadLimitError.tooManyRepresentations(item.representations.count)
            }
            for representation in item.representations {
                let typeLength = representation.typeIdentifier.lengthOfBytes(using: .utf8)
                guard typeLength > 0, typeLength <= maximumTypeIdentifierBytes else {
                    throw ClipboardPayloadLimitError.invalidTypeIdentifier
                }
                guard representation.data.count <= maximumRepresentationBytes else {
                    throw ClipboardPayloadLimitError.representationTooLarge(representation.data.count)
                }
                let (newTotal, overflow) = totalBytes.addingReportingOverflow(representation.data.count)
                guard !overflow, newTotal <= maximumTotalBytes else {
                    throw ClipboardPayloadLimitError.payloadTooLarge
                }
                totalBytes = newTotal
            }
        }
    }
}

enum ClipboardPayloadLimitError: LocalizedError, Equatable {
    case encodedPayloadTooLarge(Int)
    case tooManyItems(Int)
    case tooManyRepresentations(Int)
    case invalidTypeIdentifier
    case representationTooLarge(Int)
    case payloadTooLarge

    var errorDescription: String? {
        switch self {
        case .encodedPayloadTooLarge:
            return "Clipboard item exceeds EnClip’s 105 MB encoded-size limit."
        case .tooManyItems(let count):
            return "Clipboard contains too many items (\(count); maximum 128)."
        case .tooManyRepresentations(let count):
            return "A clipboard item contains too many representations (\(count); maximum 32)."
        case .invalidTypeIdentifier:
            return "Clipboard contains an invalid type identifier."
        case .representationTooLarge:
            return "A clipboard representation exceeds EnClip’s 50 MB limit."
        case .payloadTooLarge:
            return "Clipboard content exceeds EnClip’s 100 MB total limit."
        }
    }
}
