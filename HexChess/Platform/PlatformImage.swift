import SwiftUI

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
}
