import AppKit
import Foundation

struct PasteboardSnapshot {
    let payload: ClipboardPayload
    let contentTypes: [String]
    let byteSize: Int
}

struct PasteboardReader {
    private static let capturedTypes: Set<NSPasteboard.PasteboardType> = [
        .string, .rtf, .html, .png, .tiff, .fileURL
    ]

    func read(_ pasteboard: NSPasteboard) throws -> PasteboardSnapshot? {
        try PasteboardPrivacy.requireProgrammaticReadAccess(to: pasteboard)
        guard let pasteboardItems = pasteboard.pasteboardItems, !pasteboardItems.isEmpty else {
            return nil
        }

        var payloadItems: [ClipboardItemPayload] = []
        var advertisedTypes = Set<String>()
        var totalBytes = 0

        for item in pasteboardItems {
            item.types.forEach { advertisedTypes.insert($0.rawValue) }
            var representations: [ClipboardRepresentation] = []
            for type in item.types where Self.capturedTypes.contains(type) {
                let data = item.data(forType: type)
                    ?? item.string(forType: type).map { Data($0.utf8) }
                guard let data else { continue }
                guard data.count <= ClipboardPayloadLimits.maximumRepresentationBytes else {
                    throw ClipboardPayloadLimitError.representationTooLarge(data.count)
                }
                representations.append(ClipboardRepresentation(
                    typeIdentifier: type.rawValue,
                    data: data
                ))
                totalBytes += data.count
                guard totalBytes <= ClipboardPayloadLimits.maximumTotalBytes else {
                    throw ClipboardPayloadLimitError.payloadTooLarge
                }
            }
            if !representations.isEmpty {
                payloadItems.append(ClipboardItemPayload(representations: representations))
            }
        }

        guard !payloadItems.isEmpty else { return nil }
        let payload = ClipboardPayload(version: 1, items: payloadItems)
        try ClipboardPayloadLimits.validate(payload)
        return PasteboardSnapshot(
            payload: payload,
            contentTypes: advertisedTypes.sorted(),
            byteSize: totalBytes
        )
    }
}
