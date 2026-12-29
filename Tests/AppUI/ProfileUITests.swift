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

    @MainActor
    private func openProfile(as seed: String?) -> XCUIApplication {
        let app = launchApp(extraArguments: seed.map { [$0] } ?? [])
        require(app.buttons[A11y.Tab.profile], "the Profile tab")
        app.buttons[A11y.Tab.profile].tap()
        return app
    }
}
