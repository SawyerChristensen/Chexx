import ImageIO
import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
public typealias PlatformImage = UIImage
#elseif os(macOS)
import AppKit
public typealias PlatformImage = NSImage
#endif

extension Image {
    /// Wraps a `PlatformImage` (`UIImage` on iOS/Catalyst, `NSImage` on native macOS)
    /// so call sites don't need their own `#if canImport(UIKit)` branch.
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #elseif os(macOS)
        self.init(nsImage: platformImage)
        #endif
    }
}

extension PlatformImage {
    /// JPEG-encodes the image, mirroring `UIImage.jpegData(compressionQuality:)`
    /// on platforms (`NSImage` has no equivalent method of its own).
    func platformJPEGData(compressionQuality: CGFloat) -> Data? {
        #if canImport(UIKit)
        return jpegData(compressionQuality: compressionQuality)
        #elseif os(macOS)
        guard let tiffData = tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality])
        #endif
    }

    /// The middle square of the image, `side` pixels across, as a JPEG (`CGImage.squareJPEG`).
    func squareJPEG(side: Int, quality: CGFloat) -> Data? {
        #if canImport(UIKit)
        cgImage?.squareJPEG(side: side, quality: quality)
        #elseif os(macOS)
        cgImage(forProposedRect: nil, context: nil, hints: nil)?.squareJPEG(side: side, quality: quality)
        #endif
    }
}

extension CGImage {
    /// The middle square of the image, `side` pixels across, as a JPEG. On white: a photo with
    /// clear corners would otherwise get black ones.
    func squareJPEG(side: Int, quality: CGFloat) -> Data? {
        let length = min(width, height)
        let middle = CGRect(x: (width - length) / 2, y: (height - length) / 2, width: length, height: length)
        guard let square = cropping(to: middle),
              let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        context.interpolationQuality = .high
        context.draw(square, in: bounds)
        let data = NSMutableData()
        guard let scaled = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(
            destination, scaled, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
