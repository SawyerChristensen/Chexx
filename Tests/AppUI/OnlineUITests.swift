import XCTest
import HexChessUI

/// The online menu. Under UI test the app plays on an in-memory server as a guest, so nothing here
/// reaches the network or Firebase.
final class OnlineUITests: HexChessUITestCase {

    @MainActor
    func testAGameMadeOnlineShowsItsCodeAndOpensTheBoard() {
        let app = launchApp()

        require(app.buttons[A11y.Menu.online], "the Online button")
        app.buttons[A11y.Menu.online].tap()
        require(app.buttons[A11y.Online.create], "the Create Game button")
        XCTAssertTrue(app.buttons[A11y.Online.joinGame].exists, "expected a Join Game button")
        XCTAssertTrue(app.buttons[A11y.Online.randomMatch].exists, "expected a Random Match button")
        XCTAssertFalse(app.buttons[A11y.Online.resume].exists, "a reset install has no game to resume")

        app.buttons[A11y.Online.create].tap()
        let code = element(A11y.Online.code, in: app)
        require(code, "the new game's code")
        XCTAssertTrue(code.label.range(of: "^[A-Z]{6}$", options: .regularExpression) != nil,
                      "expected six capital letters, got \(code.label)")
        app.buttons[A11y.Online.start].tap()

        require(element(A11y.Game.board, in: app), "the board")
        XCTAssertFalse(element(A11y.Online.opponent, in: app).exists, "nobody has joined yet")
    }

    /// As in 1.x: a game nobody joined is deleted when its maker leaves, so nobody joins it later.
    @MainActor
    func testLeavingAGameNobodyJoinedLeavesNothingToResume() {
        let app = launchApp()
        require(app.buttons[A11y.Menu.online], "the Online button")
        app.buttons[A11y.Menu.online].tap()
        require(app.buttons[A11y.Online.create], "the Create Game button")
        app.buttons[A11y.Online.create].tap()
        require(element(A11y.Online.code, in: app), "the new game's code")
        app.buttons[A11y.Online.start].tap()
        require(app.buttons[A11y.Game.back], "the in-game back button")

        app.buttons[A11y.Game.back].tap()

        require(app.buttons[A11y.Online.create], "the online menu again")
        XCTAssertFalse(app.buttons[A11y.Online.resume].exists, "the unjoined game was deleted")
    }
}
