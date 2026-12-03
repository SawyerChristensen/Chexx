import UIKit
import XCTest
@testable import HexChess

/// Profile pictures, kept between launches so a fresh launch needs no download to show one.
@MainActor
final class ImageCacheTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        super.setUp()
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImageCacheTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    private func picture(_ color: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    func testAPictureSurvivesALaunch() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/photo.jpg"))
        ImageCache(directory: folder).insert(picture(.red), for: url)

        let nextLaunch = ImageCache(directory: folder)
        let read = try XCTUnwrap(nextLaunch.image(for: url), "the picture was not kept on disk")
        XCTAssertEqual(read.size, CGSize(width: 4, height: 4))
    }

    func testEachAddressKeepsItsOwnPicture() throws {
        let first = try XCTUnwrap(URL(string: "https://example.com/a.jpg"))
        let second = try XCTUnwrap(URL(string: "https://example.com/b.jpg"))
        let cache = ImageCache(directory: folder)
        cache.insert(picture(.red), for: first)

        XCTAssertNotNil(cache.image(for: first))
        XCTAssertNil(cache.image(for: second))
        XCTAssertNil(ImageCache(directory: folder).image(for: second))
    }

    func testWithoutAFolderNothingOutlivesTheRun() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/photo.jpg"))
        let cache = ImageCache(directory: nil)
        cache.insert(picture(.blue), for: url)

        XCTAssertNotNil(cache.image(for: url))
        XCTAssertNil(ImageCache(directory: nil).image(for: url))
    }
}
