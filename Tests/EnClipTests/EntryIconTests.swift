import Foundation
import XCTest
@testable import EnClip

final class EntryIconTests: XCTestCase {
    func testShortAndLongPlainTextUseDifferentIcons() {
        let metadata = makeMetadata(types: ["public.utf8-plain-text"])

        XCTAssertEqual(EntryIcon.symbolName(for: metadata, previewText: "Short note"), "textformat")
        XCTAssertEqual(
            EntryIcon.symbolName(
                for: metadata,
                previewText: String(repeating: "Long text ", count: 20)
            ),
            "text.alignleft"
        )
    }

    func testImageFileAndRichTextKeepTypeSpecificIcons() {
        XCTAssertEqual(EntryIcon.symbolName(for: makeMetadata(types: ["public.png"])), "photo")
        XCTAssertEqual(EntryIcon.symbolName(for: makeMetadata(types: ["public.file-url"])), "doc")
        XCTAssertEqual(EntryIcon.symbolName(for: makeMetadata(types: ["public.html"])), "doc.richtext")
        XCTAssertEqual(
            EntryIcon.symbolName(
                for: makeMetadata(types: ["public.html", "public.utf8-plain-text"]),
                previewText: "Plain fallback"
            ),
            "textformat"
        )
    }

    private func makeMetadata(types: [String]) -> ClipboardMetadata {
        ClipboardMetadata(
            id: UUID(),
            capturedAt: Date(),
            sourceBundleID: "test.app",
            sourceAppName: "Test",
            contentTypes: types,
            byteSize: 10,
            isPinned: false
        )
    }
}
