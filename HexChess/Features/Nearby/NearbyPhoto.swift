import Foundation
import HexChessFormats
import ImageIO

/// A player's photo as it goes to the player nearby: small, since every byte goes phone to phone
/// over Bluetooth, as Pocket Poker's nearby tables send theirs.
///
/// It is the profile's picture: the Google account's where one is linked, made when the server
/// names a new one (`Account.keepGooglePicture`), else the Game Center photo, made each time GameKit
/// says who is signed in (`Account.keepNearbyPhoto`). Both are kept on the device, since games
/// nearby may be played with no internet, where neither could be loaded.
enum NearbyPhoto {
    /// Pixels square: it is shown 40 points across.
    static let side = 112
    /// The bytes it is made to fit in, at the best quality that does.
    static let budget = 3 * 1024
    /// The most pixels across that a photo from another device may be.
    static let widest = 512

    /// The middle square of `photo`, as it is sent. Nil if it cannot be made small enough to send.
    static func jpeg(from photo: PlatformImage) -> Data? {
        var smallest: Data?
        for quality in [0.7, 0.6, 0.5, 0.4] {
            guard let data = photo.squareJPEG(side: side, quality: quality) else { return nil }
            if data.count <= budget { return data }
            smallest = data
        }
        return smallest.flatMap { $0.count <= NearbyMessage.photoLimit ? $0 : nil }
    }

    /// Whether what another device sent is a picture no bigger than any phone sends. Asked before
    /// anything draws it, since a few bytes can claim to be a picture too big to open.
    static func accepts(_ data: Data) -> Bool {
        guard data.count <= NearbyMessage.photoLimit,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return false }
        return (1...widest).contains(width) && (1...widest).contains(height)
    }
}
