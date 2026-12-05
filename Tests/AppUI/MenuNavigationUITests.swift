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

    /// The day's puzzle is on the board, and asking for the solution plays it out.
    @MainActor
    func testThePuzzlesTabSetsTheDaysPuzzle() {
        let app = launchApp()

        require(app.buttons[A11y.Tab.puzzles], "the Puzzles tab")
        app.buttons[A11y.Tab.puzzles].tap()
        require(element(A11y.Puzzle.board, in: app), "the puzzle's board")
        require(app.buttons[A11y.Puzzle.showSolution], "the Show Solution button")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected the settings icon on every tab")

        app.buttons[A11y.Puzzle.showSolution].tap()
        XCTAssertTrue(
            app.buttons[A11y.Puzzle.showSolution].waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the button should go once the solution has been played")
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
        XCTAssertTrue(
            element(A11y.Menu.variantPicker, in: app).exists, "expected the variant picker")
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
    /// bar and the tab bar without scrolling: the title clear of the top bar, and Back and Resume,
    /// the page's last row, clear of the tab bar. On a screen too short for it the page scrolls,
    /// and this fails.
    @MainActor
    func testTheTallestSubmenuFitsOnScreen() {
        let app = launchApp(resetState: true, extraArguments: ["-uiTestingSeedSinglePlayerGame"])
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        let resume = app.buttons[A11y.Menu.resumeGame]
        require(resume, "the Resume button for the seeded save")
        let back = app.buttons[A11y.Menu.pageBack]
        let title = app.staticTexts[A11y.Menu.title]
        let topBar = app.buttons[A11y.Menu.back] // the corner chevron
        let tabBar = app.buttons[A11y.Tab.play]
        require(back, "the back button")

        let frames = "top bar \(topBar.frame), title \(title.frame), back \(back.frame), "
            + "resume \(resume.frame), tab bar \(tabBar.frame)"
        XCTAssertGreaterThan(title.frame.minY, topBar.frame.maxY, "the title is under the top bar: \(frames)")
        XCTAssertLessThanOrEqual(back.frame.maxY, tabBar.frame.minY, "Back is behind the tab bar: \(frames)")
        XCTAssertLessThanOrEqual(resume.frame.maxY, tabBar.frame.minY, "Resume is behind the tab bar: \(frames)")
        XCTAssertTrue(back.isHittable, "Back cannot be tapped: \(frames)")
        XCTAssertTrue(resume.isHittable, "Resume cannot be tapped: \(frames)")
    }

    /// Back is a button of the page's own, beside Resume, and goes back to the main menu.
    @MainActor
    func testBackLeavesASubmenuForTheMainMenu() {
        let app = launchApp()
        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()
        require(app.buttons[A11y.Menu.pageBack], "the back button")

        app.buttons[A11y.Menu.pageBack].tap()

        require(app.buttons[A11y.Menu.singlePlayer], "the main menu again")
        XCTAssertFalse(app.buttons[A11y.Menu.pageBack].exists, "the main menu has no back button")
    }

    @MainActor
    func testStartingAndLeavingASinglePlayerGameReturnsToTheMenu() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
        // A game covers the tabs: from another tab it would stop, running behind it (`HomeView`).
        let puzzlesTab = app.buttons[A11y.Tab.puzzles]
        XCTAssertFalse(puzzlesTab.exists && puzzlesTab.isHittable, "the tab bar shows over the game")
        require(app.buttons[A11y.Game.back], "the in-game back button")
        app.buttons[A11y.Game.back].tap()

        require(app.staticTexts[A11y.Menu.title], "the menu title after leaving the game")
        XCTAssertTrue(puzzlesTab.waitForExistence(timeout: 5) && puzzlesTab.isHittable, "the tab bar did not come back")
    }

    /// With a variant to choose, Pass & Play opens its submenu even when there is nothing to
    /// resume.
    @MainActor
    func testPassAndPlayStartsAGame() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()
        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        XCTAssertTrue(
            element(A11y.Menu.variantPicker, in: app).exists, "expected the variant picker")
        XCTAssertFalse(app.buttons[A11y.Menu.resumeGame].exists, "nothing to resume on a fresh install")
        app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
    }
}
