import AppKit
import Foundation
import XCTest
@testable import EnClip

final class ClipboardPreviewTests: XCTestCase {
    func testPlainTextTakesPriorityOverHTML() {
        let payload = ClipboardPayload(version: 1, items: [
            ClipboardItemPayload(representations: [
                ClipboardRepresentation(
                    typeIdentifier: NSPasteboard.PasteboardType.html.rawValue,
                    data: Data("<meta charset='utf-8'><span style='color:red'>Visible value</span>".utf8)
                ),
                ClipboardRepresentation(
                    typeIdentifier: NSPasteboard.PasteboardType.string.rawValue,
                    data: Data("Visible value".utf8)
                )
            ])
        ])

        XCTAssertEqual(ClipboardPreview.text(for: payload), "Visible value")
    }

    func testHTMLOnlyPreviewStripsMarkup() {
        let payload = ClipboardPayload(version: 1, items: [
            ClipboardItemPayload(representations: [
                ClipboardRepresentation(
                    typeIdentifier: NSPasteboard.PasteboardType.html.rawValue,
                    data: Data("<p>Hello <strong>there</strong></p>".utf8)
                )
            ])
        ])

        XCTAssertEqual(ClipboardPreview.text(for: payload), "Hello there")
    }
}
