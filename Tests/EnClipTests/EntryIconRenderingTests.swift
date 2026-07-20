import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import EnClip

final class EntryIconRenderingTests: XCTestCase {
    func testShortTextIconRendersVisiblePixels() throws {
        let pixelSize = 48
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSize,
            pixelsHigh: pixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize).fill()
        EntryIconImage.shortText.draw(
            in: NSRect(x: 12, y: 12, width: 24, height: 24),
            from: .zero,
            operation: .sourceOver,
            fraction: 1
        )
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        var glyphPixels = 0
        for y in 0..<pixelSize {
            for x in 0..<pixelSize {
                guard let color = bitmap.colorAt(x: x, y: y) else { continue }
                let brightness = (color.redComponent + color.greenComponent + color.blueComponent) / 3
                if color.alphaComponent > 0.9, brightness < 0.8 {
                    glyphPixels += 1
                }
            }
        }
        XCTAssertGreaterThan(glyphPixels, 30)

        if let snapshotPath = ProcessInfo.processInfo.environment["ENCLIP_ICON_SNAPSHOT_PATH"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: snapshotPath), options: .atomic)
        }
    }


    @MainActor
    func testActualShortTextRowRendersIcon() throws {
        let metadata = ClipboardMetadata(
            id: UUID(),
            capturedAt: Date(),
            sourceBundleID: "test.app",
            sourceAppName: "OpenCode",
            contentTypes: ["public.utf8-plain-text"],
            byteSize: 8,
            isPinned: false
        )
        let entry = DecryptedClipboardEntry(
            metadata: metadata,
            payload: ClipboardPayload(version: 1, items: [
                ClipboardItemPayload(representations: [
                    ClipboardRepresentation(
                        typeIdentifier: "public.utf8-plain-text",
                        data: Data("approved".utf8)
                    )
                ])
            ])
        )
        let view = DecryptedEntryRow(entry: entry)
            .frame(width: 400, height: 72)
            .background(Color(nsColor: .windowBackgroundColor))
        let hostingView = NSHostingView(rootView: view)
        hostingView.appearance = NSAppearance(named: .darkAqua)
        hostingView.frame = NSRect(x: 0, y: 0, width: 400, height: 72)
        hostingView.wantsLayer = true
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        let bitmap = try XCTUnwrap(hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds))
        hostingView.cacheDisplay(in: hostingView.bounds, to: bitmap)

        if let snapshotPath = ProcessInfo.processInfo.environment["ENCLIP_ROW_SNAPSHOT_PATH"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: snapshotPath), options: .atomic)
        }

        var differingPixels = 0
        let background = try XCTUnwrap(bitmap.colorAt(x: 2, y: 2))
        let backingScaleX = CGFloat(bitmap.pixelsWide) / hostingView.bounds.width
        let backingScaleY = CGFloat(bitmap.pixelsHigh) / hostingView.bounds.height
        let iconXRange = Int(8 * backingScaleX)..<Int(48 * backingScaleX)
        let iconYRange = Int(18 * backingScaleY)..<Int(54 * backingScaleY)
        for y in iconYRange {
            for x in iconXRange {
                guard let color = bitmap.colorAt(x: x, y: y) else { continue }
                let difference = abs(color.redComponent - background.redComponent)
                    + abs(color.greenComponent - background.greenComponent)
                    + abs(color.blueComponent - background.blueComponent)
                if difference > 0.2 { differingPixels += 1 }
            }
        }
        XCTAssertGreaterThan(differingPixels, 20, "The icon region must contain visible glyph pixels")
    }
}
