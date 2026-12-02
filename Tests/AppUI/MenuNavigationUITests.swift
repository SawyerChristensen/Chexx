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

    @MainActor
    func testPassAndPlayStartsAGame() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.passAndPlay], "the Pass & Play button")
        app.buttons[A11y.Menu.passAndPlay].tap()

        require(element(A11y.Game.board, in: app), "the game board")
    }

    /// Starts a game as Black, so the CPU plays White and moves first.
    ///
    /// This is the one end-to-end flow reachable without touching the board: individual hexagons
    /// are SKNodes, which XCUITest cannot address. Letting the CPU open exercises scene setup, the
    /// engine search, applying a move, generating its notation and the SwiftUI binding that
    /// renders the move history — all from a button tap.
    ///
    /// Segments are selected by index, not label: "white" and "black" are localized.
    @MainActor
    func testPlayingAsBlackLetsTheCPUOpenAndRecordsItsMove() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        let picker = app.segmentedControls[A11y.Menu.playAsPicker]
        require(picker, "the play-as picker")
        picker.buttons.element(boundBy: 1).tap() // second segment: play as Black

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        app.buttons[A11y.Menu.newGame].tap()

        require(element(A11y.Game.board, in: app), "the game board")
        require(
            element(A11y.Game.moveHistory, in: app),
            "the move history, which only appears once the CPU has played White's first move"
        )
    }

    /// A game with a move in it should be resumable after a relaunch.
    ///
    /// Saves are written inside `finalizeMove`, so merely opening a game writes nothing — the CPU
    /// has to actually move first, which is why this plays as Black too.
    @MainActor
    func testAGameWithAMovePlayedIsResumableAfterRelaunch() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.singlePlayer], "the Single Player button")
        app.buttons[A11y.Menu.singlePlayer].tap()

        let picker = app.segmentedControls[A11y.Menu.playAsPicker]
        require(picker, "the play-as picker")
        picker.buttons.element(boundBy: 1).tap()

        require(app.buttons[A11y.Menu.newGame], "the New Game button")
        app.buttons[A11y.Menu.newGame].tap()

        // Wait for the CPU's move, which is what writes the save.
        require(element(A11y.Game.moveHistory, in: app), "the CPU's recorded first move")
        app.buttons[A11y.Game.back].tap()
        require(app.staticTexts[A11y.Menu.title], "the menu title")

        // Relaunch without resetting, so the save written above survives.
        let relaunched = launchApp(resetState: false)
        require(relaunched.buttons[A11y.Menu.singlePlayer], "the Single Player button after relaunch")
        relaunched.buttons[A11y.Menu.singlePlayer].tap()
        require(relaunched.buttons[A11y.Menu.resumeGame], "the Resume button for the game just played")
    }
}
