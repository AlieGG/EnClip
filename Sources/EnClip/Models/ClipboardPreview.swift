import AppKit
import Foundation

enum ClipboardPreview {
    static func text(for payload: ClipboardPayload) -> String? {
        let representations = payload.items.flatMap(\.representations)

        for representation in representations where isPlainText(representation.typeIdentifier) {
            if let value = decodeText(representation.data) { return normalize(value) }
        }
        for representation in representations where representation.typeIdentifier == NSPasteboard.PasteboardType.rtf.rawValue {
            if let value = attributedString(representation.data, documentType: .rtf) { return normalize(value) }
        }
        for representation in representations where representation.typeIdentifier == NSPasteboard.PasteboardType.html.rawValue {
            if let value = attributedString(representation.data, documentType: .html) { return normalize(value) }
            if let rawHTML = decodeText(representation.data) { return normalize(stripHTML(rawHTML)) }
        }
        return nil
    }

    private static func isPlainText(_ type: String) -> Bool {
        type == NSPasteboard.PasteboardType.string.rawValue
            || type == "public.utf16-external-plain-text"
            || type == "public.plain-text"
    }

    private static func decodeText(_ data: Data) -> String? {
        String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .unicode)
    }

    private static func attributedString(
        _ data: Data,
        documentType: NSAttributedString.DocumentType
    ) -> String? {
        try? NSAttributedString(
            data: data,
            options: [
                .documentType: documentType,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
        ).string
    }

    private static func normalize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripHTML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
    }
}
