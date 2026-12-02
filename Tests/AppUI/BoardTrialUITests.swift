import XCTest
import HexChessUI

/// The new SwiftUI board, driven the way a player drives it: by tapping and dragging tiles.
///
/// The 1.x board is SpriteKit, whose hexagons XCUITest cannot see. These tests open the board
/// playground in place of the menu (`-boardTrial`), where every tile is an accessibility element.
/// Moves are read back from the playground's move list, which is notation and so the same in every
/// language.
final class BoardTrialUITests: HexChessUITestCase {

    @MainActor
    func testTappingAPieceAndThenATileMovesIt() {
        let app = launchBoardTrial("game")

        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)

        tap("e7", then: "e6", in: app)
        waitForMoves("f6 e6", in: app)
    }

    @MainActor
    func testDraggingAPieceMovesIt() {
        let app = launchBoardTrial("game")

        // e4 is a pawn's first square, so it may go two.
        tile("e4", in: app).press(forDuration: 0.2, thenDragTo: tile("e6", in: app))
        waitForMoves("e6", in: app)
    }

    @MainActor
    func testAnIllegalMoveIsRefused() {
        let app = launchBoardTrial("game")
        let undo = element("playground.undo", in: app)

        tap("f5", then: "f8", in: app)

        // Nothing to undo means nothing was played. Give a wrong move time to land first.
        let played = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: undo)
        XCTAssertEqual(XCTWaiter.wait(for: [played], timeout: 2), .timedOut, "f5–f8 was played")

        // The board still takes a legal move afterwards.
        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)
    }

    @MainActor
    func testTilesStayWhereTheyAreDrawnWhenTheBoardTurns() {
        let app = launchBoardTrial("game")

        element("playground.turn", in: app).tap()
        // The board takes half a second to turn, and XCUITest does not wait for a SwiftUI
        // animation. A tap while it turns lands on whatever is passing under it.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "the board turns")], timeout: 1)
        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)
    }

    @MainActor
    func testPromotionIsPickedOnTheBoard() {
        let app = launchBoardTrial("promoting")

        tap("f10", then: "f11", in: app)
        let knight = element(A11y.Board.promotion("knight"), in: app)
        require(knight, "the promotion picker")
        knight.tap()

        waitForMoves("f11=N", in: app)
    }

    @MainActor
    func testUndoTakesBackTheLastMove() {
        let app = launchBoardTrial("game")

        tap("f5", then: "f6", in: app)
        tap("e7", then: "e6", in: app)
        waitForMoves("f6 e6", in: app)

        element("playground.undo", in: app).tap()
        waitForMoves("f6", in: app)
    }

    // MARK: - Helpers

    @MainActor
    private func launchBoardTrial(_ start: String) -> XCUIApplication {
        let app = launchApp(extraArguments: ["-\(BoardPlayground.launchKey)", start])
        require(tile("f5", in: app), "the board")
        return app
    }

    @MainActor
    private func tile(_ name: String, in app: XCUIApplication) -> XCUIElement {
        element(A11y.Board.tile(name), in: app)
    }

    @MainActor
    private func tap(_ from: String, then to: String, in app: XCUIApplication) {
        tile(from, in: app).tap()
        tile(to, in: app).tap()
    }

    /// Waits for the move list to read `expected`, failing with what it read instead.
    @MainActor
    private func waitForMoves(
        _ expected: String,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let moves = element("playground.moves", in: app)
        let shown = expectation(for: NSPredicate(format: "label == %@", expected), evaluatedWith: moves)
        let result = XCTWaiter.wait(for: [shown], timeout: Self.timeout)
        XCTAssertEqual(
            result, .completed,
            "expected the moves \"\(expected)\", saw \"\(moves.label)\"",
            file: file, line: line
        )
    }
}
