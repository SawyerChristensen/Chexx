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

        require(app.buttons[A11y.Menu.profile], "the profile icon")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected a settings icon")
        XCTAssertTrue(app.buttons[A11y.Tab.play].exists, "expected a Play tab")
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

    /// The trophy moved from the main menu to the Profile tab.
    @MainActor
    func testTheLeaderboardIsOnTheProfileTab() {
        let app = launchApp()

        require(app.buttons[A11y.Tab.profile], "the Profile tab")
        app.buttons[A11y.Tab.profile].tap()
        require(app.buttons[A11y.Menu.leaderboard], "the leaderboard trophy")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected the settings icon on every tab")
        XCTAssertFalse(app.buttons[A11y.Menu.singlePlayer].exists, "the Play tab should be gone")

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
    /// bar and the tab bar without scrolling: the back button and the title at the top, Resume
    /// clear of the tab bar. On a screen too short for it the page scrolls, and this fails.
    @MainActor
    func testTheTallestSubmenuFitsOnScreen() {
        let app = launchApp(resetState: true, extraArguments: ["-uiTestingSeedSinglePlayerGame"])
        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        let resume = app.buttons[A11y.Menu.resumeGame]
        require(resume, "the Resume button for the seeded save")
        let back = app.buttons[A11y.Menu.back]
        let title = app.staticTexts[A11y.Menu.title]
        let tabBar = app.buttons[A11y.Tab.play]
        require(back, "the back button")

        let window = app.windows.firstMatch.frame
        let frames = "back \(back.frame), title \(title.frame), resume \(resume.frame), "
            + "tab bar \(tabBar.frame), window \(window)"
        XCTAssertGreaterThanOrEqual(back.frame.minY, window.minY, "the back button is off screen: \(frames)")
        XCTAssertGreaterThan(title.frame.minY, back.frame.maxY, "the title is under the top bar: \(frames)")
        XCTAssertLessThanOrEqual(resume.frame.maxY, tabBar.frame.minY, "Resume is behind the tab bar: \(frames)")
        XCTAssertTrue(resume.isHittable, "Resume cannot be tapped: \(frames)")
    }

    @MainActor
    func testStartingAndLeavingASinglePlayerGameReturnsToTheMenu() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
        require(app.buttons[A11y.Game.back], "the in-game back button")
        app.buttons[A11y.Game.back].tap()

        require(app.staticTexts[A11y.Menu.title], "the menu title after leaving the game")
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
