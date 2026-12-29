import XCTest
import HexChessUI

/// The Profile tab of a signed-in player: a Game Center player's name is fixed and their account
/// is Game Center's, so there is nothing to rename, sign out of or delete; a 1.x player without
/// Game Center still has all three.
final class ProfileUITests: HexChessUITestCase {

    @MainActor
    func testAGameCenterPlayerHasTheirNameAndNoWayToSignOutOrDelete() {
        let app = openProfile(as: "-uiTestingSeedGameCenterProfile")

        let name = element(A11y.Profile.name, in: app)
        require(name, "the player's name")
        XCTAssertEqual(name.label, "Robin")
        XCTAssertFalse(element(A11y.Profile.editName, in: app).exists, "a Game Center name is not edited here")
        XCTAssertFalse(element(A11y.Profile.signOut, in: app).exists, "Game Center signs out in Settings")
        XCTAssertFalse(element(A11y.Profile.deleteAccount, in: app).exists, "the account is Game Center's")
        XCTAssertFalse(element(A11y.Profile.gameCenterSignIn, in: app).exists, "they are signed in to Game Center")
        XCTAssertTrue(element(A11y.Profile.rating, in: app).exists, "expected the rating")
        XCTAssertTrue(element(A11y.Profile.achievement("hex_machina"), in: app).exists, "expected the achievements")

        // A secret one not yet earned says neither its name nor what it takes; any other says both.
        // Under the "???" are words that say it is a secret, which are translated.
        let secret = element(A11y.Profile.achievement("un_hexciting_finish"), in: app).label
        XCTAssertTrue(secret.hasPrefix("???, "), secret)
        XCTAssertFalse(secret.dropFirst(5).contains("?"), secret)
        XCTAssertFalse(element(A11y.Profile.achievement("hexodus"), in: app).label.contains("???"))

        // A tap on one opens it in Game Center, earned or not. Offline there is none to open.
        XCTAssertTrue(app.buttons[A11y.Profile.achievement("hex_machina")].exists, "expected a way to it in Game Center")
        XCTAssertTrue(app.buttons[A11y.Profile.achievement("un_hexciting_finish")].exists, "a secret one opens too")
    }

    /// A tap on the rating opens the leaderboard, as the main menu's trophy does, and Close goes back.
    @MainActor
    func testTheRatingOpensTheLeaderboard() {
        let app = openProfile(as: "-uiTestingSeedGameCenterProfile")

        let rating = element(A11y.Profile.rating, in: app)
        require(rating, "the rating")
        XCTAssertFalse(app.buttons[A11y.Profile.rating].exists, "an extra, not marked as a button")
        rating.tap()
        require(app.buttons[A11y.Leaderboard.close], "the leaderboard's Close button")

        app.buttons[A11y.Leaderboard.close].tap()
        XCTAssertTrue(
            app.buttons[A11y.Leaderboard.close].waitForNonExistence(timeout: HexChessUITestCase.timeout),
            "the leaderboard never closed")
        XCTAssertTrue(rating.isHittable, "expected the profile again")
    }

    @MainActor
    func testA1xPlayerCanRenameSignOutAndDelete() {
        let app = openProfile(as: "-uiTestingSeedLegacyProfile")

        require(element(A11y.Profile.name, in: app), "the player's name")
        XCTAssertEqual(element(A11y.Profile.name, in: app).label, "Robin the Rook")
        XCTAssertTrue(element(A11y.Profile.editName, in: app).exists, "expected the pencil")
        let signOut = element(A11y.Profile.signOut, in: app)
        if !signOut.isHittable { app.swipeUp() }
        if !signOut.isHittable { app.swipeUp() }
        XCTAssertTrue(signOut.exists, "expected Sign Out")
        XCTAssertTrue(element(A11y.Profile.deleteAccount, in: app).exists, "expected Delete Account")

        // In the place of View in Game Center. Offline, it says where to sign in.
        let signIn = element(A11y.Profile.gameCenterSignIn, in: app)
        require(signIn, "Sign In to Game Center")
        signIn.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: HexChessUITestCase.timeout),
                      "expected word of where to sign in to Game Center")
    }

    /// A guest is asked to sign in to Game Center, and nothing else; offline, as under test, Game
    /// Center has no sheet to show, so the profile says where to sign in.
    @MainActor
    func testAGuestIsAskedToSignInToGameCenter() {
        let app = openProfile(as: nil)

        let signIn = element(A11y.Profile.gameCenterSignIn, in: app)
        require(signIn, "Sign In to Game Center")
        XCTAssertFalse(element(A11y.Profile.signOut, in: app).exists, "a guest has nothing to sign out of")
        XCTAssertTrue(element(A11y.Profile.achievement("hex_machina"), in: app).exists, "a guest earns achievements too")
        XCTAssertFalse(app.buttons[A11y.Profile.achievement("hex_machina")].exists, "a guest has no Game Center to open it in")

        signIn.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: HexChessUITestCase.timeout),
                      "expected word of where to sign in to Game Center")
    }

    /// Under the rating, one button turns the achievements into the player's past games and back. The
    /// app opens on the achievements, whichever was there last.
    @MainActor
    func testOneButtonTurnsTheAchievementsIntoPastGamesAndBack() {
        let app = openProfile(as: "-uiTestingSeedGameCenterProfile", "-uiTestingSeedGameHistory")
        let achievement = element(A11y.Profile.achievement("hex_machina"), in: app)
        let game = app.buttons[A11y.Profile.historyGame(1)]
        let listSwitch = app.buttons[A11y.Profile.listSwitch]
        require(achievement, "the achievements first")
        XCTAssertFalse(game.exists)
        XCTAssertGreaterThanOrEqual(
            listSwitch.frame.minY, element(A11y.Profile.rating, in: app).frame.maxY - 1, "it is under the rating")
        let words = listSwitch.label

        listSwitch.tap()
        require(game, "the past games")
        XCTAssertFalse(achievement.exists, "in the achievements' place")
        XCTAssertTrue(element(A11y.Profile.name, in: app).exists, "under the profile, which stays")
        XCTAssertNotEqual(listSwitch.label, words, "the button now names the achievements")
        XCTAssertTrue(app.buttons[A11y.Profile.gameCenter].exists, "no way back is needed")

        listSwitch.tap()
        require(achievement, "the achievements again")
        XCTAssertFalse(game.exists)
        XCTAssertEqual(listSwitch.label, words)

        listSwitch.tap()
        require(game, "the past games")
        app.terminate()
        let reopened = openProfile(as: "-uiTestingSeedGameCenterProfile", "-uiTestingSeedGameHistory")
        require(element(A11y.Profile.achievement("hex_machina"), in: reopened), "the achievements, as the app opens")
    }

    /// A past game opens from the side the player had, is stepped through and takes no move, and the
    /// button at the top left leads back to the games.
    @MainActor
    func testAPastGameIsSteppedThrough() {
        let app = openProfile(as: "-uiTestingSeedGameCenterProfile", "-uiTestingSeedGameHistory")
        app.buttons[A11y.Profile.listSwitch].tap()
        // The second game: lost to Ada, playing Black.
        let game = app.buttons[A11y.Profile.historyGame(2)]
        require(game, "the past games")
        game.tap()

        let moves = element(A11y.Game.moveHistory, in: app)
        require(moves, "the game's moves")
        XCTAssertTrue((moves.value as? String ?? "").hasSuffix("Nxi7#"), "it opens on its last move")
        XCTAssertFalse(game.exists, "the list is out of sight")
        XCTAssertFalse(element(A11y.Profile.name, in: app).exists, "and so is the profile")
        XCTAssertLessThan(tile("f1", in: app).frame.minY, tile("f11", in: app).frame.minY, "Black is at the bottom")
        XCTAssertFalse(app.buttons[A11y.Game.undo].exists, "nothing is taken back")
        XCTAssertFalse(app.buttons[A11y.Game.showResult].exists, "there is no card to bring back")
        XCTAssertTrue(app.buttons[A11y.Game.share].isEnabled, "its link can be shared")

        let next = app.buttons[A11y.Game.nextMove], previous = app.buttons[A11y.Game.previousMove]
        XCTAssertFalse(next.isEnabled, "that is the last move")
        previous.tap()
        XCTAssertTrue(next.isEnabled, "one back, there is one to go on to")
        app.buttons[A11y.Game.firstMove].tap()
        XCTAssertFalse(previous.isEnabled, "that is the start")
        XCTAssertFalse(app.buttons[A11y.Board.tile("e4")].exists, "no piece can be picked up")
        tap("e4", then: "e5", in: app)
        XCTAssertFalse(previous.isEnabled, "and none was moved")
        next.tap()
        XCTAssertTrue(previous.isEnabled, "the first move is shown")

        app.buttons[A11y.Profile.back].tap()
        require(game, "the games again")
        require(app.buttons[A11y.Profile.gameCenter], "Game Center in the way back's place")
    }

    /// A guest's games are on this device, and need no account.
    @MainActor
    func testAGuestHasPastGamesToo() {
        let app = openProfile(as: nil, "-uiTestingSeedGameHistory")
        app.buttons[A11y.Profile.listSwitch].tap()
        let game = app.buttons[A11y.Profile.historyGame(1)]
        require(game, "a guest's past games")
        game.tap()
        let back = app.buttons[A11y.Profile.back]
        require(back, "the way back")
        back.tap()
        require(game, "the games again")
        XCTAssertFalse(back.exists, "a guest has nothing at the top left")
    }

    @MainActor
    private func openProfile(as seed: String?, _ others: String...) -> XCUIApplication {
        let app = launchApp(extraArguments: (seed.map { [$0] } ?? []) + others)
        require(app.buttons[A11y.Tab.profile], "the Profile tab")
        app.buttons[A11y.Tab.profile].tap()
        return app
    }
}
