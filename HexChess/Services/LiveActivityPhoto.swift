// ActivityKit exists only on iOS, and only it needs a photo this small.
#if os(iOS)
import UIKit

/// The opponent's Game Center photo, made small enough to go with a Live Activity: a widget cannot
/// download anything, and ActivityKit takes at most 4 KB. Downloaded as `CachedAsyncImage`
/// downloads it, since the server's photos are public files.
enum LiveActivityPhoto {
    /// The most a photo may take: room for the game's id beside it, even if ActivityKit sends the
    /// bytes as text, a third larger.
    static let budget = 2_400

    static func thumbnail(of photo: PlayerPhoto) async -> Data? {
        switch photo {
        case .jpeg(let data):
            return UIImage(data: data).flatMap(thumbnail(of:))
        case .url(let url):
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = UIImage(data: data) else { return nil }
            return thumbnail(of: image)
        }
    }

    /// A square from the middle of `image`, as large and as clear as fits in `budget`: 72 pixels,
    /// enough for the Lock Screen's 30 points at three pixels to a point, at best. Nil if even the
    /// smallest does not fit.
    static func thumbnail(of image: UIImage) -> Data? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        for (side, quality) in [(72.0, 0.7), (72.0, 0.45), (56.0, 0.4), (40.0, 0.3)] {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
                let scale = max(side / image.size.width, side / image.size.height)
                let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                image.draw(in: CGRect(
                    x: (side - drawn.width) / 2, y: (side - drawn.height) / 2,
                    width: drawn.width, height: drawn.height))
            }
            if let data = square.jpegData(compressionQuality: quality), data.count <= budget {
                return data
            }
        }
        return nil
    }
}
#endif
