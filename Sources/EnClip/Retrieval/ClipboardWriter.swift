import AppKit
import Foundation

struct ClipboardWriter {
    func write(_ payload: ClipboardPayload, to pasteboard: NSPasteboard = .general) throws {
        pasteboard.clearContents()
        let items = payload.items.map { payloadItem -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for representation in payloadItem.representations {
                let type = NSPasteboard.PasteboardType(representation.typeIdentifier)
                if (type == .string || type == .fileURL),
                   let string = String(data: representation.data, encoding: .utf8) {
                    item.setString(string, forType: type)
                } else {
                    item.setData(representation.data, forType: type)
                }
            }
            return item
        }
        guard pasteboard.writeObjects(items) else { throw ClipboardWriterError.writeFailed }
    }
}

private enum ClipboardWriterError: LocalizedError {
    case writeFailed
    var errorDescription: String? { "Could not restore the selected clipboard entry." }
}
