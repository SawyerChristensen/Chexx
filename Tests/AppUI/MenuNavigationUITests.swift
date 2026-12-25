import XCTest
import HexChessUI

/// Navigation through the main menu and in and out of a game.
///
/// Elements are addressed by accessibility identifier, never by visible text: every menu string is
/// localized (see Localizable.xcstrings), so a test keyed on "Single Player" would pass in English
/// and fail in Dutch.
final class MenuNavigationUITests: HexChessUITestCase {

    @MainActor
    func testMainMenuShowsTitleAndEveryGameMode() {
        let app = launchApp()

        require(app.staticTexts[A11y.Menu.title], "the menu title")
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        XCTAssertTrue(app.buttons[A11y.Menu.passAndPlay].exists, "expected a Pass & Play button")
        XCTAssertTrue(app.buttons[A11y.Menu.online].exists, "expected an Online button")
    }

    /// The launch animation, which UI tests otherwise skip (`LaunchCurtain`): its first frame is the
    /// board alone, the menu is built under it once the app is active, and the board then gives
    /// way to the menu, whose buttons take a touch. A board that never set off, or a menu never
    /// built, would leave the menu covered or missing.
    @MainActor
    func testTheLaunchAnimationGivesWayToTheMenu() {
        let app = launchApp(extraArguments: ["-launchAnimation"])

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        // The board takes every touch until it is gone, a little over a second.
        for _ in 0..<10 where !app.buttons[A11y.Menu.newGame].exists {
            if app.buttons[A11y.Menu.singlePlayer].exists { app.buttons[A11y.Menu.singlePlayer].tap() }
            _ = app.buttons[A11y.Menu.newGame].waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(app.buttons[A11y.Menu.newGame].exists, "the board never gave way to the menu")
    }

    @MainActor
    func testTheHomeScreenShowsItsTabsAndIcons() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.leaderboard], "the leaderboard button")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected a settings icon")
        // The top bar's buttons can come up a moment before the tab bar's.
        require(app.buttons[A11y.Tab.play], "the Play tab")
        XCTAssertTrue(app.buttons[A11y.Tab.puzzles].exists, "expected a Puzzles tab")
        XCTAssertTrue(app.buttons[A11y.Tab.learn].exists, "expected a Learn tab")
        XCTAssertTrue(app.buttons[A11y.Tab.profile].exists, "expected a Profile tab")
    }

    /// The day's puzzle is on the board, Hint beside Next Move, which plays it out a move at a
    /// time: each press leaves a shorter mate to find, and the heading says how short. Once a move
    /// is on the board an arrow comes in before Hint to take it back, and goes again with it; it
    /// stays once the puzzle is over, to play it again.
    @MainActor
    func testThePuzzlesTabSetsTheDaysPuzzle() {
        let app = launchApp()

        require(app.buttons[A11y.Tab.puzzles], "the Puzzles tab")
        app.buttons[A11y.Tab.puzzles].tap()
        require(element(A11y.Puzzle.board, in: app), "the puzzle's board")
        let next = app.buttons[A11y.Puzzle.nextMove]
        require(next, "the Next Move button")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected the settings icon on every tab")

        let goal = element(A11y.Puzzle.goal, in: app)
        require(goal, "the puzzle's heading")
        let whole = goal.label

        // Hint, left of Next Move, wiggles the piece to move and moves nothing; the arrow is not
        // there until there is a move to take back.
        let hint = app.buttons[A11y.Puzzle.hint]
        require(hint, "the Hint button")
        XCTAssertLessThan(hint.frame.maxX, next.frame.minX, "Hint should be left of Next Move")
        let undo = app.buttons[A11y.Puzzle.undo]
        XCTAssertFalse(undo.exists, "nothing has been played to take back")
        hint.tap()
        XCTAssertEqual(goal.label, whole, "a hint moves nothing")

        next.tap()
        let shorter = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", whole), object: goal)
        XCTAssertEqual(
            XCTWaiter.wait(for: [shorter], timeout: HexChessUITestCase.timeout), .completed,
            "the heading should count the moves left once one has been shown")

        // Back to the start, the mate as long as it was, the arrow gone, and the move shown again.
        let undoable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND isEnabled == true"), object: undo)
        XCTAssertEqual(
            XCTWaiter.wait(for: [undoable], timeout: HexChessUITestCase.timeout), .completed,
            "the arrow should take the move back once its reply is in")
        XCTAssertLessThan(undo.frame.maxX, hint.frame.minX, "the arrow should be left of Hint")
        undo.tap()
        let wholeAgain = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", whole), object: goal)
        XCTAssertEqual(
            XCTWaiter.wait(for: [wholeAgain], timeout: HexChessUITestCase.timeout), .completed,
            "the heading should count the whole mate again once the move is taken back")
        XCTAssertTrue(
            undo.waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the arrow should go once there is nothing left to take back")
        next.tap()
        let shorterAgain = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", whole), object: goal)
        XCTAssertEqual(XCTWaiter.wait(for: [shorterAgain], timeout: HexChessUITestCase.timeout), .completed)

        // The year's puzzles are mates in two and three, so two more presses at most play the
        // rest. The button is off while a reply is on its way, and goes with the last move.
        for _ in 0..<2 {
            let ready = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false OR isEnabled == true"), object: next)
            _ = XCTWaiter.wait(for: [ready], timeout: HexChessUITestCase.timeout)
            guard next.exists else { break }
            next.tap()
        }
        XCTAssertTrue(
            next.waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the button should go once the last move has been shown")
        XCTAssertEqual(goal.label, whole, "a finished puzzle is named by its whole length again")

        // The arrow stays, to play the last move again, and brings Next Move back.
        XCTAssertTrue(undo.exists, "the arrow should stay once the puzzle is over")
        undo.tap()
        XCTAssertTrue(
            next.waitForExistence(timeout: HexChessUITestCase.timeout),
            "Next Move should come back once the last move is taken back")
    }

    /// The trophy at the top left of the main menu opens the leaderboard, and Close goes back.
    @MainActor
    func testTheLeaderboardOpensFromTheMainMenu() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.leaderboard], "the leaderboard button")
        app.buttons[A11y.Menu.leaderboard].tap()
        require(app.buttons[A11y.Leaderboard.close], "the leaderboard's Close button")

        app.buttons[A11y.Leaderboard.close].tap()
        XCTAssertTrue(
            app.buttons[A11y.Leaderboard.close].waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the leaderboard never closed")
        XCTAssertTrue(app.buttons[A11y.Menu.singlePlayer].isHittable, "expected the main menu again")
    }

    /// So does a tap on the rating beside it, which is not marked as a button.
    @MainActor
    func testTheRatingOpensTheLeaderboard() {
        let app = launchApp(extraArguments: ["-uiTestingSeedGameCenterProfile"])

        let rating = element(A11y.Menu.rating, in: app)
        require(rating, "the rating")
        XCTAssertFalse(app.buttons[A11y.Menu.rating].exists, "an extra, not marked as a button")
        rating.tap()
        require(app.buttons[A11y.Leaderboard.close], "the leaderboard's Close button")
    }

    /// With the player 45th of sixty, their place is pinned along the bottom of the leaderboard;
    /// tapping it scrolls their row into sight, and the pinned copy goes.
    @MainActor
    func testTheLeaderboardPinsThePlayersPlaceUntilTheirRowIsInSight() {
        let app = launchApp(extraArguments: ["-uiTestingSeedLeaderboard"])

        require(app.buttons[A11y.Menu.leaderboard], "the leaderboard button")
        app.buttons[A11y.Menu.leaderboard].tap()
        let pinned = app.buttons[A11y.Leaderboard.ownPlace]
        require(pinned, "the player's place, pinned along the bottom")
        XCTAssertTrue(element(A11y.Leaderboard.row(4), in: app).exists, "expected the list to start at fourth")

        pinned.tap()
        XCTAssertTrue(
            pinned.waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the pinned place should go once the player's row is in sight")
        XCTAssertTrue(element(A11y.Leaderboard.ownRow, in: app).isHittable, "expected the player's own row on screen")
    }

    /// The Profile tab has the settings, like every tab, and no longer the leaderboard.
    @MainActor
    func testTheProfileTabHasNoLeaderboard() {
        let app = launchApp()

        require(app.buttons[A11y.Tab.profile], "the Profile tab")
        app.buttons[A11y.Tab.profile].tap()
        XCTAssertTrue(
            app.buttons[A11y.Menu.singlePlayer].waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the Play tab should be gone")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected the settings icon on every tab")
        XCTAssertFalse(app.buttons[A11y.Menu.leaderboard].exists, "the leaderboard is on the Play tab now")

        app.buttons[A11y.Tab.play].tap()
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button, back on the Play tab")
    }

    @MainActor
    func testSinglePlayerOpensTheSideChoiceSubmenu() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        XCTAssertTrue(
            element(A11y.Menu.playAsPicker, in: app).exists,
            "expected the play-as-white-or-black picker"
        )
        XCTAssertTrue(
            element(A11y.Menu.levelPicker, in: app).exists, "expected the CPU level picker")
        // Off while variants cannot be switched.
        // XCTAssertTrue(
        //     element(A11y.Menu.variantPicker, in: app).exists, "expected the variant picker")
    }

    /// With no saved game, the submenu offers New Game and nothing to resume.
    @MainActor
    func testFreshInstallOffersNoResume() {
        let app = launchApp(resetState: true)

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        XCTAssertFalse(
            app.buttons[A11y.Menu.resumeGame].exists,
            "a reset install should have no game to resume"
        )
    }

    /// With a save seeded before launch, the same submenu gains a Resume button.
    @MainActor
    func testSeededSaveOffersResume() {
        let app = launchApp(
            resetState: true,
            extraArguments: ["-uiTestingSeedSinglePlayerGame"]
        )

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.resumeGame], "the Resume button for the seeded save")
    }

    /// The tallest page of the Play tab, single player with a game to resume, fits between the top
    /// bar and the tab bar without scrolling: the title clear of the top bar, and Resume, the
    /// page's last row, clear of the tab bar. On a screen too short for it the page scrolls,
    /// and this fails.
    @MainActor
    func testTheTallestSubmenuFitsOnScreen() {
        let app = launchApp(resetState: true, extraArguments: ["-uiTestingSeedSinglePlayerGame"])
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        let resume = app.buttons[A11y.Menu.resumeGame]
        require(resume, "the Resume button for the seeded save")
        let title = app.staticTexts[A11y.Menu.title]
        let topBar = app.buttons[A11y.Menu.back] // the corner chevron
        let tabBar = app.buttons[A11y.Tab.play]
        require(topBar, "the back chevron")

        let frames = "top bar \(topBar.frame), title \(title.frame), "
            + "resume \(resume.frame), tab bar \(tabBar.frame)"
        XCTAssertGreaterThan(title.frame.minY, topBar.frame.maxY, "the title is under the top bar: \(frames)")
        XCTAssertLessThanOrEqual(resume.frame.maxY, tabBar.frame.minY, "Resume is behind the tab bar: \(frames)")
        XCTAssertTrue(resume.isHittable, "Resume cannot be tapped: \(frames)")
    }

    /// On an iPhone the chevron at the top left is a submenu's one way back: no Back of its own.
    @MainActor
    func testBackLeavesASubmenuForTheMainMenu() {
        let app = launchApp()
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()
        require(app.buttons[A11y.Menu.back], "the back chevron")
        XCTAssertFalse(app.buttons[A11y.Menu.pageBack].exists, "expected no second back button")

        app.buttons[A11y.Menu.back].tap()

        require(app.buttons[A11y.Menu.singlePlayer], "the main menu again")
        XCTAssertFalse(app.buttons[A11y.Menu.back].exists, "the main menu has no back button")
    }

    @MainActor
    func testStartingAndLeavingASinglePlayerGameReturnsToTheMenu() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
        // The game is in the Play tab, as the puzzle is in its own: the tabs and the settings stay.
        // Waited for, not looked for once: for a few seconds after launch the tab bar is on screen
        // with its buttons labelled but not yet identified (iOS 27.2), and this game opens within
        // them. A bar hidden under the game would never show its button; one covered by it, not
        // be hittable.
        let puzzlesTab = app.buttons[A11y.Tab.puzzles]
        require(puzzlesTab, "the Puzzles tab under the game")
        XCTAssertTrue(puzzlesTab.isHittable, "the tab bar should stay under the game")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected the settings icon in a game")
        require(app.buttons[A11y.Game.back], "the in-game back button")
        app.buttons[A11y.Game.back].tap()

        require(app.buttons[A11y.Menu.newGame], "the single-player page after leaving the game")
        XCTAssertFalse(element(A11y.Game.board, in: app).exists, "the board should go with the game")
    }

    /// With nothing to resume, Pass & Play starts a game at once.
    @MainActor
    func testPassAndPlayStartsAGame() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()
        // With variants to switch, Pass & Play opens its submenu first.
        // require(app.buttons[A11y.Menu.newGame], "the New Game button")
        // XCTAssertTrue(
        //     element(A11y.Menu.variantPicker, in: app).exists, "expected the variant picker")
        // XCTAssertFalse(app.buttons[A11y.Menu.resumeGame].exists, "nothing to resume on a fresh install")
        // app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
    }
}
