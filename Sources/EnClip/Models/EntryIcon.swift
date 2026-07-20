import Foundation

enum EntryIcon {
    static let longTextThreshold = 120

    static func symbolName(
        for metadata: ClipboardMetadata,
        previewText: String? = nil
    ) -> String {
        if metadata.contentTypes.contains(where: isImageType) {
            return "photo"
        }
        if metadata.contentTypes.contains(where: isFileType) {
            return "doc"
        }
        if metadata.contentTypes.contains(where: isPlainTextType), let previewText {
            return previewText.count > longTextThreshold ? "text.alignleft" : "textformat"
        }
        if metadata.contentTypes.contains(where: isRichTextType) {
            return "doc.richtext"
        }
        if let previewText, previewText.count > longTextThreshold {
            return "text.alignleft"
        }
        return "textformat"
    }

    private static func isImageType(_ type: String) -> Bool {
        type.localizedCaseInsensitiveContains("image")
            || type.localizedCaseInsensitiveContains("png")
            || type.localizedCaseInsensitiveContains("tiff")
    }

    private static func isFileType(_ type: String) -> Bool {
        type.localizedCaseInsensitiveContains("file-url")
            || type.localizedCaseInsensitiveContains("fileurl")
    }

    private static func isRichTextType(_ type: String) -> Bool {
        type.localizedCaseInsensitiveContains("html")
            || type.localizedCaseInsensitiveContains("rtf")
    }

    private static func isPlainTextType(_ type: String) -> Bool {
        type.localizedCaseInsensitiveContains("plain-text")
            || type == "public.utf8-plain-text"
            || type == "public.utf16-external-plain-text"
    }
}
