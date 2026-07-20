import Foundation
import XCTest
@testable import EnClip

final class DedupeTests: XCTestCase {
    func testOnlyConsecutiveIdenticalPayloadIsRejected() {
        var tracker = ConsecutiveDigestTracker()
        let first = Data("first".utf8)
        let second = Data("second".utf8)

        XCTAssertTrue(tracker.shouldAccept(first))
        XCTAssertFalse(tracker.shouldAccept(first))
        XCTAssertTrue(tracker.shouldAccept(second))
        XCTAssertTrue(tracker.shouldAccept(first))
    }
}
