import AppKit

@MainActor
enum CaptureClipboard {
    static func copyImage(at url: URL, to clipboard: NSPasteboard = .general) throws {
        let png = try Data(contentsOf: url)
        guard let image = NSImage(data: png), image.isValid else { throw CocoaError(.fileReadCorruptFile) }
        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        if let tiff = image.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
        try write(item, to: clipboard)
    }

    static func copyText(_ text: String, to clipboard: NSPasteboard = .general) throws {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        try write(item, to: clipboard)
    }

    private static func write(_ item: NSPasteboardItem, to clipboard: NSPasteboard) throws {
        clipboard.clearContents()
        guard clipboard.writeObjects([item]) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
