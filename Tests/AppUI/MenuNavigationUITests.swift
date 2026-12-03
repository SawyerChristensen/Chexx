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
    func testMainMenuShowsTheProfileAndSettingsIcons() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.profile], "the profile icon")
        XCTAssertTrue(app.buttons[A11y.Menu.leaderboard].exists, "expected a leaderboard icon")
        XCTAssertTrue(app.buttons[A11y.Menu.settings].exists, "expected a settings icon")
        XCTAssertTrue(app.buttons[A11y.Menu.tutorial].exists, "expected a tutorial icon")
    }

    @MainActor
    func testSinglePlayerOpensTheSideChoiceSubmenu() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        XCTAssertTrue(
            app.segmentedControls[A11y.Menu.playAsPicker].exists,
            "expected the play-as-white-or-black picker"
        )
        XCTAssertTrue(app.segmentedControls[A11y.Menu.levelPicker].exists, "expected the CPU level picker")
        XCTAssertTrue(app.segmentedControls[A11y.Menu.variantPicker].exists, "expected the variant picker")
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

    /// The tallest submenu, single player with a game to resume, fits under the logo at full size:
    /// the title stays where the main menu had it, and the back button is on screen. In a window
    /// too short for it the logo shrinks, and the title moves up.
    @MainActor
    func testTheTallestSubmenuFitsUnderTheLogo() {
        let app = launchApp(resetState: true, extraArguments: ["-uiTestingSeedSinglePlayerGame"])
        let title = app.staticTexts[A11y.Menu.title]
        require(title, "the menu title")
        let onTheMainMenu = title.frame

        app.buttons[A11y.Menu.singlePlayer].tap()
        require(app.buttons[A11y.Menu.resumeGame], "the Resume button for the seeded save")
        let back = app.buttons[A11y.Menu.back]
        require(back, "the back button")

        let window = app.windows.firstMatch.frame
        let frames = "title \(onTheMainMenu) then \(title.frame), back \(back.frame), window \(window)"
        XCTAssertEqual(title.frame.minY, onTheMainMenu.minY, accuracy: 2, "the logo shrank: \(frames)")
        XCTAssertLessThanOrEqual(back.frame.maxY, window.maxY, "the back button is off screen: \(frames)")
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
        XCTAssertTrue(app.segmentedControls[A11y.Menu.variantPicker].exists, "expected the variant picker")
        XCTAssertFalse(app.buttons[A11y.Menu.resumeGame].exists, "nothing to resume on a fresh install")
        app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
    }
}
