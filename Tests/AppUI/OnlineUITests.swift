import XCTest
import HexChessUI

/// The online pages: Online, Host and Join. Under UI test the app plays on an in-memory server as a
/// guest, and Bluetooth is a room in memory where someone is always looking too, so nothing here
/// reaches the network, Firebase or the radio.
final class OnlineUITests: HexChessUITestCase {

    @MainActor
    func testTheOnlinePageOffersRandomMatchHostAndJoin() {
        let app = openOnline()

        XCTAssertTrue(app.buttons[A11y.Online.randomMatch].exists, "expected a Random Match button")
        XCTAssertTrue(app.buttons[A11y.Online.join].exists, "expected a Join button")
        XCTAssertTrue(app.buttons[A11y.Menu.pageBack].exists, "expected a Back button")
        XCTAssertFalse(app.buttons[A11y.Online.resume].exists, "a reset install has no game to resume")

        app.buttons[A11y.Menu.pageBack].tap()
        require(app.buttons[A11y.Menu.singlePlayer], "the main menu again")
    }

    /// Game Code turns into the game's code; Start opens the board to wait there.
    @MainActor
    func testAGameHostedShowsItsCodeAndOpensTheBoard() {
        let app = openOnline()
        app.buttons[A11y.Online.host].tap()
        require(app.buttons[A11y.Online.gameCode], "the Game Code button")

        app.buttons[A11y.Online.gameCode].tap()
        let code = element(A11y.Online.code, in: app)
        require(code, "the new game's code")
        XCTAssertTrue(code.label.range(of: "^[A-Z]{6}$", options: .regularExpression) != nil,
                      "expected six capital letters, got \(code.label)")
        app.buttons[A11y.Online.start].tap()

        require(element(A11y.Game.board, in: app), "the board")
        XCTAssertFalse(element(A11y.Online.opponent, in: app).exists, "nobody has joined yet")
    }

    /// As in 1.x: a game nobody joined is deleted when its maker leaves, so nobody joins it later.
    /// Host is then ready to make another.
    @MainActor
    func testLeavingAGameNobodyJoinedLeavesNothingToResume() {
        let app = openOnline()
        app.buttons[A11y.Online.host].tap()
        require(app.buttons[A11y.Online.gameCode], "the Game Code button")
        app.buttons[A11y.Online.gameCode].tap()
        require(element(A11y.Online.code, in: app), "the new game's code")
        app.buttons[A11y.Online.start].tap()
        require(app.buttons[A11y.Game.back], "the in-game back button")

        app.buttons[A11y.Game.back].tap()

        require(app.buttons[A11y.Online.gameCode], "Game Code again, for a new game")
        app.buttons[A11y.Menu.pageBack].tap()
        require(app.buttons[A11y.Online.host], "the Online page again")
        XCTAssertFalse(app.buttons[A11y.Online.resume].exists, "the unjoined game was deleted")
    }

    /// A code nobody made is refused, and Back puts the code away again.
    @MainActor
    func testJoinTakesACode() {
        let app = openOnline()
        app.buttons[A11y.Online.join].tap()
        require(app.buttons[A11y.Online.enterCode], "the Enter Code button")
        XCTAssertTrue(app.buttons[A11y.Online.bluetooth].exists, "expected a Bluetooth button")

        app.buttons[A11y.Online.enterCode].tap()
        let slots = element(A11y.Online.codeSlots, in: app)
        require(slots, "the code's slots")
        XCTAssertFalse(app.buttons[A11y.Online.confirmJoin].isEnabled, "Join waits for six letters")
        // A simulator's first keyboard comes up under a card of the system's own, on typing by
        // sliding a finger, which takes the keys until it is closed. Its button has only a label.
        let slidingIntro = app.buttons["Continue"]
        if slidingIntro.waitForExistence(timeout: 1) { slidingIntro.tap() }

        // Into the field out of sight behind the slots, which has the keyboard.
        app.textFields[A11y.Online.codeField].typeText("abc1def")
        XCTAssertEqual(slots.value as? String, "ABCDEF", "letters only, as capitals")
        XCTAssertTrue(app.buttons[A11y.Online.confirmJoin].isEnabled, "Join takes six letters")

        app.buttons[A11y.Online.confirmJoin].tap()
        require(app.alerts.firstMatch, "the alert for a code nobody made")
        app.alerts.firstMatch.buttons.firstMatch.tap()

        app.buttons[A11y.Menu.pageBack].tap()
        require(app.buttons[A11y.Online.enterCode], "Enter Code again")
    }

    /// Bluetooth finds the one who is always looking under UI test, and the board opens with them
    /// as the opponent. Leaving it, Join is as it was.
    @MainActor
    func testBluetoothPlaysSomeoneNearby() {
        let app = openOnline()
        app.buttons[A11y.Online.join].tap()
        require(app.buttons[A11y.Online.bluetooth], "the Bluetooth button")

        app.buttons[A11y.Online.bluetooth].tap()

        require(element(A11y.Game.board, in: app), "the board")
        require(element(A11y.Online.opponent, in: app), "the opponent's name")
        tap("f5", then: "f6", in: app)
        require(app.buttons[A11y.Game.back], "the in-game back button")
        app.buttons[A11y.Game.back].tap()
        require(app.buttons[A11y.Online.bluetooth], "Join's buttons again")
    }

    // MARK: -

    @MainActor
    private func openOnline() -> XCUIApplication {
        let app = launchApp()
        require(app.buttons[A11y.Menu.online], "the Online button")
        app.buttons[A11y.Menu.online].tap()
        require(app.buttons[A11y.Online.host], "the Host button")
        return app
    }
}
