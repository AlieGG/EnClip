import AppKit
import Carbon
import XCTest
@testable import EnClip

final class HotkeyConfigurationTests: XCTestCase {
    func testDefaultShortcutDisplayName() {
        XCTAssertEqual(HotkeyConfiguration.default.displayName, "⌘=")
        XCTAssertEqual(HotkeyConfiguration.default.keyCode, UInt32(kVK_ANSI_Equal))
        XCTAssertEqual(HotkeyConfiguration.default.carbonModifiers, UInt32(cmdKey))
    }

    func testShortcutRoundTripsThroughPreferencesEncoding() throws {
        let shortcut = HotkeyConfiguration(
            keyCode: UInt32(kVK_ANSI_K),
            carbonModifiers: UInt32(cmdKey | shiftKey),
            keyLabel: "K"
        )

        let data = try JSONEncoder().encode(shortcut)

        XCTAssertEqual(try JSONDecoder().decode(HotkeyConfiguration.self, from: data), shortcut)
        XCTAssertEqual(shortcut.displayName, "⇧⌘K")
    }
}
