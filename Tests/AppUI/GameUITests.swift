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
        require(tile("f5", in: app), "the board")

        var played: [String] = []
        for move in mateInNine {
            tap(move.from, then: move.to, in: app)
            played.append(move.notation)
            waitForMoves(played.joined(separator: " "), in: app)
            waitForTheBoardToTurn()
        }

        require(app.buttons[A11y.GameOver.rematch], "the game-over card's Rematch button")
        XCTAssertTrue(element(A11y.GameOver.result, in: app).exists, "expected the card to say who won")
        XCTAssertTrue(app.buttons[A11y.GameOver.share].exists, "expected Share at the card's corner")
        XCTAssertTrue(app.buttons[A11y.GameOver.newGame].exists, "expected New Game under Rematch")
        XCTAssertTrue(app.buttons[A11y.GameOver.viewBoard].exists, "expected View Board beside it")
        app.buttons[A11y.GameOver.rematch].tap()
        waitForTheBoardToTurn()

        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)
    }

    /// The buttons under the board step back through the game and forward again. The game and its
    /// list of moves stay as they are, and each player has a bar.
    @MainActor
    func testSteppingBackShowsTheBoardAsItWas() {
        let app = launchApp()
        openPassAndPlay(in: app)
        require(tile("f5", in: app), "the board")
        XCTAssertTrue(element(A11y.Game.whiteBar, in: app).exists, "expected White's bar")
        XCTAssertTrue(element(A11y.Game.blackBar, in: app).exists, "expected Black's bar")
        XCTAssertFalse(app.buttons[A11y.Game.previousMove].isEnabled, "nothing to step back to yet")

        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)
        waitForTheBoardToTurn()

        // An empty tile's label is its name alone; a tile with a piece on it names the piece too.
        app.buttons[A11y.Game.previousMove].tap()
        waitForLabel("f6", of: tile("f6", in: app))
        XCTAssertNotEqual(tile("f5", in: app).label, "f5", "expected the pawn back on f5")
        XCTAssertEqual(element(A11y.Game.moveHistory, in: app).value as? String, "f6")
        XCTAssertFalse(app.buttons[A11y.Game.previousMove].isEnabled, "that was the first move")

        app.buttons[A11y.Game.nextMove].tap()
        waitForLabel("f5", of: tile("f5", in: app))
        XCTAssertFalse(app.buttons[A11y.Game.nextMove].isEnabled, "that is the newest move")
    }

    /// Another tab and back finds the game where it was: the home screen keeps it (`PlayingGame`).
    @MainActor
    func testAGameIsStillThereAfterAnotherTab() {
        let app = launchApp()
        openPassAndPlay(in: app)
        require(tile("f5", in: app), "the board")
        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)

        // Waited for: after a first launch the tab bar's buttons have their labels at once but
        // their identifiers only some seconds later, and this test reaches the tab bar early.
        require(app.buttons[A11y.Tab.puzzles], "the Puzzles tab")
        app.buttons[A11y.Tab.puzzles].tap()
        require(element(A11y.Puzzle.board, in: app), "the puzzle's board")
        app.buttons[A11y.Tab.play].tap()

        require(element(A11y.Game.board, in: app), "the game's board again")
        waitForMoves("f6", in: app)
    }

    @MainActor
    func testTheCPUAnswersAMove() {
        let app = launchApp()
        openSinglePlayer(in: app)
        element(A11y.Menu.levelPicker, in: app).buttons.element(boundBy: 0).tap()  // Easy
        app.buttons[A11y.Menu.newGame].tap()
        require(tile("f5", in: app), "the board")

        tap("f5", then: "f6", in: app)

        waitForMoves(matching: #"f6 \S+"#, in: app)
    }

    /// The arrow under the board takes a move back, one move in Pass & Play, and whoever made it
    /// plays something else. Where both players hold this device there is nobody to resign to.
    @MainActor
    func testUndoTakesAMoveBackInPassAndPlay() {
        let app = launchApp()
        openPassAndPlay(in: app)
        require(tile("f5", in: app), "the board")
        let undo = app.buttons[A11y.Game.undo]
        require(undo, "the Undo button")
        XCTAssertFalse(undo.isEnabled, "nothing to take back yet")
        XCTAssertFalse(app.buttons[A11y.Game.resign].exists, "nobody to resign to on one device")
        XCTAssertFalse(app.buttons[A11y.Game.draw].exists)

        tap("f5", then: "f6", in: app)
        waitForMoves("f6", in: app)
        waitForTheBoardToTurn()
        tap("e7", then: "e6", in: app)
        waitForMoves("f6 e6", in: app)
        waitForTheBoardToTurn()

        undo.tap()
        waitForMoves("f6", in: app)
        waitForTheBoardToTurn()

        tap("g7", then: "g6", in: app)
        waitForMoves("f6 g6", in: app)
    }

    /// Against the CPU the arrow takes back its reply as well, so the player is to move again.
    @MainActor
    func testUndoAgainstTheCPUTakesBackItsReplyToo() {
        let app = launchApp()
        openSinglePlayer(in: app)
        element(A11y.Menu.levelPicker, in: app).buttons.element(boundBy: 0).tap()  // Easy
        app.buttons[A11y.Menu.newGame].tap()
        require(tile("f5", in: app), "the board")
        let undo = app.buttons[A11y.Game.undo]
        tap("f5", then: "f6", in: app)
        waitForMoves(matching: #"f6 \S+"#, in: app)

        undo.tap()

        // Both moves are gone: nothing is left to take back, and the pawn is on f5 again.
        let dimmed = expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: undo)
        XCTAssertEqual(XCTWaiter.wait(for: [dimmed], timeout: Self.timeout), .completed,
                       "expected nothing left to take back")
        waitForLabel("f6", of: tile("f6", in: app))
        tap("e4", then: "e5", in: app)
        waitForMoves(matching: #"e5 \S+"#, in: app)
    }

    /// Against the CPU the flag asks first, ends the game as a loss, and the card offers a rematch.
    /// View Board puts the card away, the checkered flag under the board brings it back, and New
    /// Game leaves for the page the game was started from.
    @MainActor
    func testResigningToTheCPUAsksFirstAndEndsTheGame() {
        let app = launchApp()
        openSinglePlayer(in: app)
        app.buttons[A11y.Menu.newGame].tap()
        require(tile("f5", in: app), "the board")
        let flag = app.buttons[A11y.Game.resign]
        require(flag, "the flag under the board")
        XCTAssertTrue(app.buttons[A11y.Game.undo].exists, "expected Undo beside it")
        XCTAssertFalse(app.buttons[A11y.Game.draw].exists, "the CPU agrees to no draw")

        flag.tap()
        require(app.buttons[A11y.Game.confirmResign], "the question, in the row's place")
        app.buttons[A11y.Game.cancel].tap()
        require(flag, "the flag again")
        XCTAssertFalse(app.buttons[A11y.GameOver.rematch].exists, "Cancel ends nothing")

        flag.tap()
        require(app.buttons[A11y.Game.confirmResign], "the question again")
        app.buttons[A11y.Game.confirmResign].tap()

        require(app.buttons[A11y.GameOver.rematch], "the game-over card, with a rematch")
        XCTAssertTrue(element(A11y.GameOver.result, in: app).exists, "expected the card to say who won")
        app.buttons[A11y.GameOver.viewBoard].tap()
        require(app.buttons[A11y.Game.previousMove], "the step buttons")
        XCTAssertFalse(flag.exists, "a game that is over has nothing left to give up")

        let checkeredFlag = app.buttons[A11y.Game.showResult]
        require(checkeredFlag, "the checkered flag, where the flag was")
        waitForTheCardToGo(in: app)
        checkeredFlag.tap()
        require(app.buttons[A11y.GameOver.newGame], "the card again, with New Game")
        app.buttons[A11y.GameOver.newGame].tap()
        require(app.buttons[A11y.Menu.newGame], "the single-player page the game was started from")
        XCTAssertFalse(app.buttons[A11y.Menu.resumeGame].exists, "a game given up is not resumed")
    }

    @MainActor
    func testAGameAgainstTheCPUIsResumedAfterARelaunch() {
        let app = launchApp()
        openSinglePlayer(in: app)
        element(A11y.Menu.playAsPicker, in: app).buttons.element(boundBy: 1).tap()  // Black
        app.buttons[A11y.Menu.newGame].tap()
        waitForMoves(matching: #"\S+"#, in: app)  // the CPU opens, which saves the game
        app.buttons[A11y.Game.back].tap()

        let relaunched = launchApp(resetState: false)
        openSinglePlayer(in: relaunched)
        require(relaunched.buttons[A11y.Menu.resumeGame], "the Resume button")
        relaunched.buttons[A11y.Menu.resumeGame].tap()

        waitForMoves(matching: #"\S+"#, in: relaunched)
    }

    /// A finished game's link opened (`-invite` stands in for the tap): the game is on the board to
    /// step through, with no card over it, and takes no moves. Its players are who the link names,
    /// or, where it has their id, who the server says they are now. The checkered flag shows the
    /// card, which has no rematch, and New Game leaves for the menu.
    @MainActor
    func testAFinishedGamesLinkOpensItToStepThrough() {
        // `mateInNine`, as `SharedGameTests` has it written out. White by a name and an id, which
        // the test server knows as Magda; Black by a name alone.
        let link = "https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=seed0&b=Ada"
            + "&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw"
        let app = launchApp(extraArguments: ["-uiTestingSeedLeaderboard", "-invite", link])

        require(element(A11y.Game.board, in: app), "the board")
        let moves = mateInNine.map(\.notation).joined(separator: " ")
        waitForMoves(moves, in: app)
        // Magda's flag, Poland's, ends her name.
        waitForLabel("Magda 🇵🇱", of: element(A11y.Game.whiteBar, in: app))
        XCTAssertEqual(element(A11y.Game.blackBar, in: app).label, "Ada")
        XCTAssertFalse(app.buttons[A11y.GameOver.viewBoard].exists, "a game to look at opens uncovered")
        XCTAssertFalse(app.buttons[A11y.Game.undo].exists, "nothing to take back")
        XCTAssertFalse(app.buttons[A11y.Game.resign].exists, "nothing to give up")
        XCTAssertFalse(app.buttons[A11y.Game.nextMove].isEnabled, "it opens on its last move")

        // Back to the start, where no piece can be picked up, and on through the first move.
        app.buttons[A11y.Game.firstMove].tap()
        waitForLabel("e5", of: tile("e5", in: app))
        XCTAssertFalse(app.buttons[A11y.Game.previousMove].isEnabled, "that is the start")
        tap("e4", then: "e5", in: app)
        XCTAssertEqual(tile("e5", in: app).label, "e5", "expected the pawn still on e4")
        XCTAssertEqual(element(A11y.Game.moveHistory, in: app).value as? String, moves)
        app.buttons[A11y.Game.nextMove].tap()
        waitForLabel("e4", of: tile("e4", in: app))
        XCTAssertNotEqual(tile("e5", in: app).label, "e5", "expected the pawn on e5")
        // Black's pawn left g7 for g6 on its fifth move, and was taken there.
        app.buttons[A11y.Game.newestMove].tap()
        waitForLabel("g7", of: tile("g7", in: app))

        let checkeredFlag = app.buttons[A11y.Game.showResult]
        require(checkeredFlag, "the checkered flag under the board")
        checkeredFlag.tap()
        require(element(A11y.GameOver.result, in: app), "the card, saying who won")
        XCTAssertTrue(app.buttons[A11y.GameOver.share].exists, "expected Share at the card's corner")
        XCTAssertFalse(app.buttons[A11y.GameOver.rematch].exists, "nobody here played it")
        app.buttons[A11y.GameOver.newGame].tap()
        require(app.buttons[A11y.Menu.singlePlayer], "the main menu")
    }

    // Off while variants cannot be switched.
    //
    // /// Another variant is chosen in the menu like a level. McCooey's is the second.
    // @MainActor
    // func testAVariantChosenInTheMenuIsTheOnePlayed() {
    //     let app = launchApp()
    //     openPassAndPlay(in: app)
    //     require(element(A11y.Menu.variantPicker, in: app), "the variant picker")
    //     element(A11y.Menu.variantPicker, in: app).buttons.element(boundBy: 1).tap()
    //     app.buttons[A11y.Menu.newGame].tap()
    //     require(tile("c1", in: app), "the board")
    //
    //     // A pawn's first move. In Gliński's game a rook stands on c1, behind a pawn.
    //     tap("c1", then: "c3", in: app)
    //
    //     waitForMoves("c3", in: app)
    // }

    // MARK: - Helpers

    /// With no game to resume, Pass & Play starts one at once.
    @MainActor
    private func openPassAndPlay(in app: XCUIApplication) {
        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()
        // require(app.buttons[A11y.Menu.newGame], "the New Game button")  // with variants to switch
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

    /// The card fades out over a quarter of a second, and takes the taps under it until it has.
    @MainActor
    private func waitForTheCardToGo(in app: XCUIApplication) {
        let gone = expectation(
            for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons[A11y.GameOver.viewBoard])
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: Self.timeout), .completed, "expected the card to go")
    }

    @MainActor
    private func waitForLabel(_ expected: String, of element: XCUIElement,
                              file: StaticString = #filePath, line: UInt = #line) {
        let shown = expectation(for: NSPredicate(format: "label == %@", expected), evaluatedWith: element)
        let result = XCTWaiter.wait(for: [shown], timeout: Self.timeout)
        XCTAssertEqual(result, .completed, "expected the label \"\(expected)\", saw \"\(element.label)\"",
                       file: file, line: line)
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
