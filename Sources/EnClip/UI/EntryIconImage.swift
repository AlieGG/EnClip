import AppKit

enum EntryIconImage {
    static let shortText: NSImage = {
        let size = NSSize(width: 24, height: 24)
        let image = NSImage(size: size, flipped: false) { rect in
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor.black,
                .paragraphStyle: paragraph
            ]
            NSAttributedString(string: "Aa", attributes: attributes).draw(
                in: NSRect(x: 0, y: 4, width: rect.width, height: 17)
            )
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Short text"
        return image
    }()
}
