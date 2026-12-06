import AppKit
import CryptoKit
import ImageIO
import PluckCore

/// Reading images off the clipboard, putting them back, and drawing thumbnails.
enum ClipboardImage {
    /// Images bigger than this aren't saved (a 6K screenshot is about 30 MB as PNG).
    static let maxBytes = 40 * 1024 * 1024

    static let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]

    /// Raw image data on the clipboard, if the copy is an image rather than text.
    /// Apps that copy text often add a picture of it too, so text wins unless the
    /// app listed the image first (as Preview, Safari's Copy Image and screenshots do).
    static func rawData(on pb: NSPasteboard) -> Data? {
        guard let item = pb.pasteboardItems?.first else { return nil }
        let types = item.types
        guard let imageType = imageTypes.first(where: types.contains) else { return nil }
        if types.contains(.string), let first = types.first, !imageTypes.contains(first) { return nil }
        return item.data(forType: imageType)
    }

    /// PNG bytes plus a description for the history. Slow for big images: call off the main thread.
    static func normalize(_ raw: Data) -> (png: Data, image: ClipImage)? {
        guard let rep = NSBitmapImageRep(data: raw), rep.pixelsWide > 0, rep.pixelsHigh > 0 else { return nil }
        let isPNG = raw.starts(with: [0x89, 0x50, 0x4E, 0x47])
        guard let png = isPNG ? raw : rep.representation(using: .png, properties: [:]),
              png.count <= maxBytes else { return nil }
        let hash = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        return (png, ClipImage(hash: hash, width: rep.pixelsWide, height: rep.pixelsHigh, byteCount: png.count))
    }

    /// Hash of the image on the clipboard now, to mark its row. Nil if it's not an image.
    static func currentHash(on pb: NSPasteboard) -> String? {
        rawData(on: pb).flatMap(normalize)?.image.hash
    }

    /// Puts an image on the clipboard as PNG, plus TIFF for older apps.
    static func write(_ png: Data, to pb: NSPasteboard) {
        pb.clearContents()
        pb.declareTypes([.png, .tiff], owner: nil)
        pb.setData(png, forType: .png)
        if let tiff = NSBitmapImageRep(data: png)?.tiffRepresentation {
            pb.setData(tiff, forType: .tiff)
        }
    }

    /// A small version for the history row, decoded without loading the full image.
    static func thumbnail(_ data: Data, maxPixels: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
