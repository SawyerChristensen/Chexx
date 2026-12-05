import CoreGraphics
import XCTest
@testable import HexChess

/// How the Play tab lays out its logo and buttons: flat as one group, and on a partly folded
/// iPhone Duo either side of the fold (`MenuArrangement`, `MenuFold`).
@MainActor
final class MenuArrangementTests: XCTestCase {
    // The Duo's inner display less the tab bar and the top bar, held like a book and like a laptop.
    private let book = CGSize(width: 880, height: 600)
    private let laptop = CGSize(width: 669, height: 756)

    func testWithoutAFoldTheGroupStacksOrSitsSideBySideAsBefore() {
        XCTAssertEqual(MenuArrangement(size: CGSize(width: 393, height: 700), fold: nil), .stacked)
        XCTAssertEqual(MenuArrangement(size: book, fold: nil), .sideBySide)
        XCTAssertEqual(MenuArrangement(size: laptop, fold: nil), .stacked)
        // Wide, but too narrow for the logo beside the buttons.
        XCTAssertEqual(MenuArrangement(size: CGSize(width: 700, height: 500), fold: nil), .stacked)
    }

    func testAFoldDownTheMiddlePutsTheLogoLeftAndTheButtonsRight() throws {
        let band = CGRect(x: 455, y: -60, width: 40, height: 720)
        guard case .folded(let fold) = MenuArrangement(size: book, fold: band) else {
            return XCTFail("a fold down the middle should part the menu")
        }
        XCTAssertTrue(fold.isVertical)

        let halves = fold.halves(in: book)
        XCTAssertEqual(halves.before, CGRect(x: 20, y: 16, width: 435, height: 568))
        XCTAssertEqual(halves.after, CGRect(x: 495, y: 16, width: 365, height: 568))
        XCTAssertFalse(halves.before.intersects(band.insetBy(dx: 0.5, dy: 0)), "the logo's half is on the fold")
        XCTAssertFalse(halves.after.intersects(band.insetBy(dx: 0.5, dy: 0)), "the buttons' half is on the fold")
    }

    func testAFoldAcrossPutsTheTitleAboveAndTheButtonsBelow() throws {
        let band = CGRect(x: 0, y: 343, width: 669, height: 40)
        guard case .folded(let fold) = MenuArrangement(size: laptop, fold: band) else {
            return XCTFail("a fold across should part the menu")
        }
        XCTAssertFalse(fold.isVertical)

        let halves = fold.halves(in: laptop)
        XCTAssertEqual(halves.before, CGRect(x: 20, y: 16, width: 629, height: 327))
        XCTAssertEqual(halves.after, CGRect(x: 20, y: 383, width: 629, height: 357))
    }

    func testAFoldNearAnEdgeLeavesTheMenuWhole() {
        // A window that only just crosses the fold: no room for half of the menu on one side.
        let band = CGRect(x: 120, y: 0, width: 40, height: 600)
        XCTAssertEqual(MenuArrangement(size: book, fold: band), .sideBySide)
    }

    func testFoldedTheButtonsAreSizedForTheirHalf() {
        let band = CGRect(x: 455, y: 0, width: 40, height: 600)
        let arrangement = MenuArrangement(size: book, fold: band)
        // Flat, the same space would draw the menu a little larger; folded, a half is a phone's width.
        XCTAssertEqual(arrangement.scale(for: book), 1)
        XCTAssertGreaterThan(MenuArrangement.sideBySide.scale(for: book), 1)
    }
}
