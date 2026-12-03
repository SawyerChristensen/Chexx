import XCTest
import HexChessUI

/// Games on the new board, from the menu, played by tapping tiles.
///
/// Moves are read back from the move list, whose accessibility value is every move in notation and
/// so the same in every language.
final class GameUITests: HexChessUITestCase {

    /// e5 Ng9 Nf4 Rh8 d5 Rd8 i4 Re8 g5 g6 Bxk7 Ri5 Bxh8+ Bxh8 Nxg6 Rh6 Nxi7#: White mates in nine
    /// against a Black that helps. `TestGames.whiteMatesInNine` in the unit tests is the same game.
    private let mateInNine: [(from: String, to: String, notation: String)] = [
        ("e4", "e5", "e5"), ("d9", "g9", "Ng9"), ("h1", "f4", "Nf4"), ("i8", "h8", "Rh8"),
        ("d3", "d5", "d5"), ("c8", "d8", "Rd8"), ("i2", "i4", "i4"), ("d8", "e8", "Re8"),
        ("g4", "g5", "g5"), ("g7", "g6", "g6"), ("f3", "k7", "Bxk7"), ("e8", "i5", "Ri5"),
        ("k7", "h8", "Bxh8+"), ("f9", "h8", "Bxh8"), ("f4", "g6", "Nxg6"), ("i5", "h6", "Rh6"),
        ("g6", "i7", "Nxi7#"),
    ]

    @MainActor
    func testAPassAndPlayGameIsPlayedToCheckmateAndARematchStartsAgain() {
        let app = launchApp()
        openPassAndPlay(in: app)
        app.buttons[A11y.Menu.newGame].tap()
        require(tile("f5", in: app), "the board")

        var played: [String] = []
        for move in mateInNine {
            tap(move.from, then: move.to, in: app)
            played.append(move.notation)
            waitForMoves(played.joined(separator: " "), in: app)
            waitForTheBoardToTurn()
        }

        require(app.buttons[A11y.GameOver.rematch], "the game-over window's Rematch button")
        app.buttons[A11y.GameOver.rematch].tap()
        waitForTheBoardToTurn()

        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)
    }

    @MainActor
    func testTheCPUAnswersAMove() {
        let app = launchApp()
        openSinglePlayer(in: app)
        app.segmentedControls[A11y.Menu.levelPicker].buttons.element(boundBy: 0).tap()  // Easy
        app.buttons[A11y.Menu.newGame].tap()
        require(tile("f5", in: app), "the board")

        tap("f5", then: "f6", in: app)

        waitForMoves(matching: #"f6 \S+"#, in: app)
    }

    @MainActor
    func testAGameAgainstTheCPUIsResumedAfterARelaunch() {
        let app = launchApp()
        openSinglePlayer(in: app)
        app.segmentedControls[A11y.Menu.playAsPicker].buttons.element(boundBy: 1).tap()  // Black
        app.buttons[A11y.Menu.newGame].tap()
        waitForMoves(matching: #"\S+"#, in: app)  // the CPU opens, which saves the game
        app.buttons[A11y.Game.back].tap()

        let relaunched = launchApp(resetState: false)
        openSinglePlayer(in: relaunched)
        require(relaunched.buttons[A11y.Menu.resumeGame], "the Resume button")
        relaunched.buttons[A11y.Menu.resumeGame].tap()

        waitForMoves(matching: #"\S+"#, in: relaunched)
    }

    /// Another variant is chosen in the menu like a level. McCooey's is the second.
    @MainActor
    func testAVariantChosenInTheMenuIsTheOnePlayed() {
        let app = launchApp()
        openPassAndPlay(in: app)
        require(app.segmentedControls[A11y.Menu.variantPicker], "the variant picker")
        app.segmentedControls[A11y.Menu.variantPicker].buttons.element(boundBy: 1).tap()
        app.buttons[A11y.Menu.newGame].tap()
        require(tile("c1", in: app), "the board")

        // A pawn's first move. In Gliński's game a rook stands on c1, behind a pawn.
        tap("c1", then: "c3", in: app)

        waitForMoves("c3", in: app)
    }

    // MARK: - Helpers

    @MainActor
    private func openPassAndPlay(in app: XCUIApplication) {
        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()
        require(app.buttons[A11y.Menu.newGame], "the New Game button")
    }

    @MainActor
    private func openSinglePlayer(in app: XCUIApplication) {
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()
        require(app.buttons[A11y.Menu.newGame], "the New Game button")
    }

    /// In Pass & Play the board turns to face whoever is to move, which takes half a second, and
    /// XCUITest does not wait for a SwiftUI animation: a tap meanwhile lands on whatever is passing.
    private func waitForTheBoardToTurn() {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "the board turns")], timeout: 0.7)
    }

    @MainActor
    private func waitForMoves(_ expected: String, in app: XCUIApplication,
                              file: StaticString = #filePath, line: UInt = #line) {
        waitForMoves(NSPredicate(format: "value == %@", expected), expected, in: app, file: file, line: line)
    }

    /// - Parameter pattern: a regular expression the whole move list must match.
    @MainActor
    private func waitForMoves(matching pattern: String, in app: XCUIApplication,
                              file: StaticString = #filePath, line: UInt = #line) {
        waitForMoves(NSPredicate(format: "value MATCHES %@", pattern), pattern, in: app, file: file, line: line)
    }

    @MainActor
    private func waitForMoves(_ predicate: NSPredicate, _ expected: String, in app: XCUIApplication,
                              file: StaticString, line: UInt) {
        let moves = element(A11y.Game.moveHistory, in: app)
        let shown = expectation(for: predicate, evaluatedWith: moves)
        let result = XCTWaiter.wait(for: [shown], timeout: Self.timeout)
        XCTAssertEqual(result, .completed, "expected the moves \"\(expected)\", saw \"\(moves.value ?? "")\"",
                       file: file, line: line)
    }
}
