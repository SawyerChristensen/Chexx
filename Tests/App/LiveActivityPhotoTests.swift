#if os(iOS)
import UIKit
import XCTest
@testable import HexChess

/// The opponent's photo must fit beside the rest of a Live Activity in ActivityKit's 4 KB.
@MainActor
final class LiveActivityPhotoTests: XCTestCase {
    /// Noise is the hardest picture to make small: a real photo only fits more easily.
    func noise(width: Int, height: Int) -> UIImage {
        var generator = SystemRandomNumberGenerator()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            for y in stride(from: 0, to: height, by: 4) {
                for x in stride(from: 0, to: width, by: 4) {
                    UIColor(
                        red: .random(in: 0...1, using: &generator), green: .random(in: 0...1, using: &generator),
                        blue: .random(in: 0...1, using: &generator), alpha: 1
                    ).setFill()
                    context.fill(CGRect(x: x, y: y, width: 4, height: 4))
                }
            }
        }
    }

    func testAPhotoShrinksToFitTheBudget() throws {
        let data = try XCTUnwrap(LiveActivityPhoto.thumbnail(of: noise(width: 512, height: 384)))
        XCTAssertLessThanOrEqual(data.count, LiveActivityPhoto.budget)
        let image = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(image.size.width, image.size.height, "a square, cut from the middle")
        XCTAssertLessThanOrEqual(image.size.width, 72)
    }

    func testAPlainPhotoKeepsItsFullSize() throws {
        let plain = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200)).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }
        let image = try XCTUnwrap(LiveActivityPhoto.thumbnail(of: plain).flatMap(UIImage.init(data:)))
        XCTAssertEqual(image.size.width, 72)
    }

    func testAPhotoThatIsNotAPictureIsLeftOut() async {
        let photo = await LiveActivityPhoto.thumbnail(of: .jpeg(Data([1, 2, 3])))
        XCTAssertNil(photo)
    }
}
#endif
