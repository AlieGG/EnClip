import Foundation
import XCTest

final class BundleMetadataTests: XCTestCase {
    func testInfoPlistDeclaresAgentApplication() throws {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let infoURL = projectRoot.appendingPathComponent("Resources/Info.plist")
        let data = try Data(contentsOf: infoURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["CFBundleIdentifier"] as? String, "local.enclip.EnClip")
        XCTAssertEqual(plist["CFBundleDisplayName"] as? String, "EnClip")
        XCTAssertEqual(plist["CFBundleExecutable"] as? String, "EnClip")
        XCTAssertEqual(plist["LSUIElement"] as? Bool, true)
        XCTAssertEqual(plist["LSMinimumSystemVersion"] as? String, "14.0")
    }
}
