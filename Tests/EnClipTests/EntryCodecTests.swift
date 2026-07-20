import Foundation
import XCTest
@testable import EnClip

final class EntryCodecTests: XCTestCase {
    func testBinaryPropertyListRoundTrip() throws {
        let payload = ClipboardPayload(
            version: 1,
            items: [
                ClipboardItemPayload(representations: [
                    ClipboardRepresentation(
                        typeIdentifier: "public.utf8-plain-text",
                        data: Data("sensitive value".utf8)
                    ),
                    ClipboardRepresentation(
                        typeIdentifier: "public.html",
                        data: Data("<b>sensitive value</b>".utf8)
                    )
                ])
            ]
        )

        let encoded = try EntryCodec.encode(payload)

        XCTAssertEqual(try EntryCodec.decode(encoded), payload)
        XCTAssertTrue(encoded.starts(with: Data("bplist".utf8)))
    }

    func testUnknownVersionIsRejected() throws {
        let payload = ClipboardPayload(version: 99, items: [])
        XCTAssertThrowsError(try EntryCodec.decode(EntryCodec.encode(payload)))
    }

    func testTooManyItemsAreRejectedBeforeEncoding() {
        let payload = ClipboardPayload(
            version: 1,
            items: Array(
                repeating: ClipboardItemPayload(representations: []),
                count: ClipboardPayloadLimits.maximumItems + 1
            )
        )

        XCTAssertThrowsError(try EntryCodec.encode(payload)) { error in
            XCTAssertEqual(error as? ClipboardPayloadLimitError, .tooManyItems(129))
        }
    }

    func testInvalidTypeIdentifierIsRejected() {
        let payload = ClipboardPayload(version: 1, items: [
            ClipboardItemPayload(representations: [
                ClipboardRepresentation(typeIdentifier: "", data: Data())
            ])
        ])

        XCTAssertThrowsError(try EntryCodec.encode(payload)) { error in
            XCTAssertEqual(error as? ClipboardPayloadLimitError, .invalidTypeIdentifier)
        }
    }

    func testTooManyRepresentationsAreRejectedAfterDecoding() throws {
        let payload = ClipboardPayload(version: 1, items: [
            ClipboardItemPayload(representations: Array(
                repeating: ClipboardRepresentation(typeIdentifier: "public.data", data: Data()),
                count: ClipboardPayloadLimits.maximumRepresentationsPerItem + 1
            ))
        ])
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let unvalidatedData = try encoder.encode(payload)

        XCTAssertThrowsError(try EntryCodec.decode(unvalidatedData)) { error in
            XCTAssertEqual(error as? ClipboardPayloadLimitError, .tooManyRepresentations(33))
        }
    }
}
