import CoreGraphics
import XCTest
@testable import HexChess

/// How the Learn tab lays out the rules: one page, two facing pages where there is room, and on an
/// iPhone Duo open like a book a page each side of the fold (`BookArrangement`, `BookGeometry`).
@MainActor
final class BookArrangementTests: XCTestCase {
    // The Duo's inner display less its bars, held like a book and like a laptop.
    private let book = CGSize(width: 866, height: 610)
    private let laptop = CGSize(width: 669, height: 756)
    private let readable: CGFloat = 540

    func testAnUprightSpaceShowsOnePage() {
        XCTAssertEqual(BookArrangement(size: CGSize(width: 402, height: 700), fold: nil), .page)
        XCTAssertEqual(BookArrangement(size: CGSize(width: 834, height: 1100), fold: nil), .page)
        // The narrowest Mac window, which has no size class.
        XCTAssertEqual(BookArrangement(size: CGSize(width: 420, height: 700), fold: nil), .page)
        // Wide, but not wide enough for two pages of any width.
        XCTAssertEqual(BookArrangement(size: CGSize(width: 740, height: 700), fold: nil), .page)
    }

    func testAWideSpaceShowsTwoFacingPages() {
        XCTAssertEqual(BookArrangement(size: CGSize(width: 1194, height: 740), fold: nil), .spread)
        XCTAssertEqual(BookArrangement(size: book, fold: nil), .spread)
        // An iPhone on its side, as Books shows a book there.
        XCTAssertEqual(BookArrangement(size: CGSize(width: 874, height: 330), fold: nil), .spread)
    }

    func testFacingPagesMirrorEachOtherNoWiderThanALine() {
        let size = CGSize(width: 1366, height: 940)
        let geometry = BookGeometry(arrangement: .spread, size: size, readableWidth: readable)
        let slots = geometry.slots
        XCTAssertEqual(geometry.bookFrame, CGRect(origin: .zero, size: size))
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots[0].width, readable)
        XCTAssertEqual(slots[1].width, readable)
        XCTAssertGreaterThanOrEqual(slots[1].minX - slots[0].maxX, BookGeometry.gutter)
        // Each page's text in the middle of its half, the two alike about the spine.
        XCTAssertEqual(slots[0].midX, size.width / 4)
        XCTAssertEqual(slots[1].midX, size.width * 3 / 4)
    }

    func testAFoldDownTheMiddleShowsAPageEachSideAndNothingOnIt() {
        let band = CGRect(x: 455, y: -60, width: 40, height: 730)
        let arrangement = BookArrangement(size: book, fold: band)
        XCTAssertEqual(arrangement, .folded(band: band))

        let geometry = BookGeometry(arrangement: arrangement, size: book, readableWidth: readable)
        let slots = geometry.slots
        XCTAssertEqual(slots.count, 2)
        XCTAssertLessThanOrEqual(slots[0].maxX, band.minX, "the left page is on the fold")
        XCTAssertGreaterThanOrEqual(slots[1].minX, band.maxX, "the right page is on the fold")
        XCTAssertGreaterThanOrEqual(slots[0].minX, 0)
        XCTAssertLessThanOrEqual(slots[1].maxX, book.width)
        // The book is as wide either side of the fold, so the two pages are alike.
        XCTAssertEqual(geometry.bookFrame.midX, band.midX)
        XCTAssertEqual(slots[0].width, slots[1].width)
        XCTAssertEqual(band.midX - slots[0].maxX, slots[1].minX - band.midX)
        // The next pair of pages lies a screen further on, in the same places.
        XCTAssertEqual(geometry.frame(ofPage: 3), slots[1].offsetBy(dx: book.width, dy: 0))
    }

    func testAFoldAcrossShowsOnePageAsWhenFlat() {
        let band = CGRect(x: 0, y: 343, width: 669, height: 40)
        XCTAssertEqual(BookArrangement(size: laptop, fold: band), .page)
    }

    func testAFoldNearAnEdgeIsIgnored() {
        let band = CGRect(x: 120, y: 0, width: 40, height: 610)
        XCTAssertEqual(BookArrangement(size: book, fold: band), .spread)
    }

    func testScreensHoldOneOrTwoPages() {
        let pages = RulesPage.allCases.count
        let spread = BookGeometry(arrangement: .spread, size: book, readableWidth: readable)
        XCTAssertEqual(spread.screens(for: pages), 5)
        XCTAssertEqual(spread.screen(of: 5), 2)
        XCTAssertEqual(spread.firstPage(on: 2), 4)
        XCTAssertEqual(spread.screen(at: 2 * book.width + 30), 2)
        XCTAssertEqual(spread.firstPage(turning: 1, from: 3), 4)
        XCTAssertEqual(spread.firstPage(turning: -1, from: 3), 0)
        XCTAssertNil(spread.firstPage(turning: -1, from: 1), "nothing before the first pages")
        XCTAssertNil(spread.firstPage(turning: 1, from: 8), "nothing after the last page")

        let page = BookGeometry(arrangement: .page, size: book, readableWidth: readable)
        XCTAssertEqual(page.screens(for: pages), pages)
        XCTAssertEqual(page.screen(of: 5), 5)
        XCTAssertEqual(page.firstPage(turning: 1, from: 7), 8)
        XCTAssertNil(page.firstPage(turning: 1, from: 8))
        XCTAssertEqual(page.slots[0].width, readable)
        XCTAssertEqual(page.slots[0].midX, book.width / 2)
    }
}
