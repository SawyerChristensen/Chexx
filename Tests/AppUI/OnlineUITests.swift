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
        XCTAssertTrue(app.buttons[A11y.Menu.back].exists, "expected the back chevron")
        XCTAssertFalse(app.buttons[A11y.Menu.pageBack].exists, "expected no second back button")
        XCTAssertFalse(app.buttons[A11y.Online.resume].exists, "a reset install has no game to resume")

        app.buttons[A11y.Menu.back].tap()
        require(app.buttons[A11y.Menu.singlePlayer], "the main menu again")
    }

    /// Nobody else plays on the in-memory server: Random Match says it may take a while, and its
    /// sheet has a way to play the CPU or a friend at once, each opening that page.
    @MainActor
    func testRandomMatchSaysWhatToExpectAndOffersOtherWaysToPlay() {
        let app = openOnline()
        let waysToPlay = [
            (A11y.Online.searchHost, A11y.Online.gameCode), (A11y.Online.searchSinglePlayer, A11y.Menu.newGame)
        ]

        app.buttons[A11y.Online.randomMatch].tap()
        require(element(A11y.Online.searchOutlook, in: app), "what to expect of the wait")
        XCTAssertTrue(app.buttons[A11y.Online.searchCancel].isHittable, "expected Cancel on screen without scrolling")
        app.buttons[A11y.Online.searchCancel].tap()
        require(app.buttons[A11y.Online.randomMatch], "the Online page again")

        for (way, button) in waysToPlay {
            app.buttons[A11y.Online.randomMatch].tap()
            require(app.buttons[way], "\(way) on the sheet")
            app.buttons[way].tap()
            require(app.buttons[button], "\(button) on the page \(way) opens")
            app.buttons[A11y.Menu.back].tap()
            if way == A11y.Online.searchHost {
                require(app.buttons[A11y.Online.randomMatch], "the Online page again")
            }
        }
    }

    /// Get Game Code makes the game: its code takes the title's place, under the king, and the button
    /// turns into Share Code. Start opens the board to wait there.
    @MainActor
    func testAGameHostedShowsItsCodeAndOpensTheBoard() {
        let app = openOnline()
        app.buttons[A11y.Online.host].tap()
        require(app.buttons[A11y.Online.gameCode], "the Get Game Code button")

        app.buttons[A11y.Online.gameCode].tap()
        let code = app.staticTexts[A11y.Online.code]
        require(code, "the new game's code, in the title")
        XCTAssertTrue(code.label.range(of: "^[A-Z]{6}$", options: .regularExpression) != nil,
                      "expected six capital letters, got \(code.label)")
        XCTAssertTrue(app.buttons[A11y.Online.shareCode].exists, "expected Share Code in Get Game Code's place")
        XCTAssertFalse(app.buttons[A11y.Online.gameCode].exists, "expected Get Game Code gone")
        XCTAssertFalse(app.staticTexts[A11y.Menu.title].exists, "expected the code in Host's place, not beside it")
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
        require(app.buttons[A11y.Online.gameCode], "the Get Game Code button")
        app.buttons[A11y.Online.gameCode].tap()
        require(element(A11y.Online.code, in: app), "the new game's code")
        app.buttons[A11y.Online.start].tap()
        require(app.buttons[A11y.Game.back], "the in-game back button")

        app.buttons[A11y.Game.back].tap()

        require(app.buttons[A11y.Online.gameCode], "Get Game Code again, for a new game")
        app.buttons[A11y.Menu.back].tap()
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
        // What is no letter is left out, and takes none of the letters round it along: taken out of
        // the field as it was typed into, it did.
        let field = app.textFields[A11y.Online.codeField]
        field.typeText("a1b2c3d4e5f6")
        XCTAssertEqual(slots.value as? String, "A B C D E F", "letters only, as capitals, said one by one")
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(slots.value as? String, "A B C D E", "a backspace takes the last letter shown")
        field.typeText("f")
        XCTAssertEqual(slots.value as? String, "A B C D E F", "and it can be typed again")
        XCTAssertTrue(app.buttons[A11y.Online.confirmJoin].isEnabled, "Join takes six letters")

        app.buttons[A11y.Online.confirmJoin].tap()
        require(app.alerts.firstMatch, "the alert for a code nobody made")
        app.alerts.firstMatch.buttons.firstMatch.tap()

        app.buttons[A11y.Menu.back].tap()
        require(app.buttons[A11y.Online.enterCode], "Enter Code again")

        // With nothing to put away, the next press leaves Join for the Online page.
        app.buttons[A11y.Menu.back].tap()
        require(app.buttons[A11y.Online.host], "the Online page again")
    }

    /// An invite link opened (`-invite` stands in for the tap) opens Join with its code typed in,
    /// and joins: here a code nobody made, so the alert says so and the code stays, to try again.
    @MainActor
    func testAnInviteLinkJoinsItsGame() {
        let app = launchApp(extraArguments: ["-invite", "https://owlorchard.com/hexchess/join/abcdef"])

        let slots = element(A11y.Online.codeSlots, in: app)
        require(slots, "Join's slots, with the invite's code")
        XCTAssertEqual(slots.value as? String, "A B C D E F", "the code, as capitals")
        require(app.alerts.firstMatch, "the alert for a code nobody made")
        app.alerts.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(slots.value as? String, "A B C D E F", "the code is still there")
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

    // MARK: - Giving the game up, and offering a draw

    /// Against someone nearby: the flag under the board asks first, Cancel changes nothing, and
    /// Resign ends the game, which the card then says. No draw is offered nearby.
    @MainActor
    func testResigningAsksFirstAndEndsTheGame() {
        let app = openOnline()
        app.buttons[A11y.Online.join].tap()
        require(app.buttons[A11y.Online.bluetooth], "the Bluetooth button")
        app.buttons[A11y.Online.bluetooth].tap()
        require(element(A11y.Game.board, in: app), "the board")
        let flag = app.buttons[A11y.Game.resign]
        requireEnabled(flag, "the flag under the board")
        XCTAssertFalse(app.buttons[A11y.Game.draw].exists, "no draw by agreement nearby")
        XCTAssertTrue(app.buttons[A11y.Game.previousMove].exists, "expected the step buttons beside it")

        flag.tap()
        require(app.buttons[A11y.Game.confirmResign], "the question, in the row's place")
        XCTAssertFalse(app.buttons[A11y.Game.previousMove].exists, "the question takes the whole row")
        app.buttons[A11y.Game.cancel].tap()
        require(flag, "the flag again")
        XCTAssertFalse(app.buttons[A11y.GameOver.viewBoard].exists, "Cancel ends nothing")

        flag.tap()
        require(app.buttons[A11y.Game.confirmResign], "the question again")
        app.buttons[A11y.Game.confirmResign].tap()

        require(app.buttons[A11y.GameOver.viewBoard], "the game-over card")
        XCTAssertTrue(element(A11y.GameOver.result, in: app).exists, "expected the card to say who won")
        XCTAssertFalse(app.buttons[A11y.GameOver.rematch].exists, "no rematch nearby")
        app.buttons[A11y.GameOver.viewBoard].tap()
        require(app.buttons[A11y.Game.previousMove], "the step buttons")
        XCTAssertFalse(flag.exists, "a game that is over has nothing left to give up")
    }

    /// Online, the ½ asks first too. Ada, who stands in for an opponent under UI test, joins the
    /// game made here and accepts any draw offered her: the game is over, and the flag and the ½
    /// are gone from under the board.
    @MainActor
    func testADrawOfferedAndAcceptedEndsTheGame() {
        let app = openOnline(extraArguments: ["-uiTestingOnlineOpponent"])
        app.buttons[A11y.Online.host].tap()
        require(app.buttons[A11y.Online.gameCode], "the Get Game Code button")
        app.buttons[A11y.Online.gameCode].tap()
        // Ada joins the moment the game is made, and the board opens by itself (`HostMenu`).
        require(element(A11y.Game.board, in: app), "the board")
        require(element(A11y.Online.opponent, in: app), "Ada, who joined")
        let draw = app.buttons[A11y.Game.draw]
        requireEnabled(draw, "the ½ under the board")
        XCTAssertTrue(app.buttons[A11y.Game.resign].isEnabled, "expected the flag beside it")

        draw.tap()
        require(app.buttons[A11y.Game.confirmDraw], "the question, in the row's place")
        XCTAssertFalse(app.buttons[A11y.Game.acceptDraw].exists, "nobody has offered this player one")
        app.buttons[A11y.Game.confirmDraw].tap()

        require(app.buttons[A11y.GameOver.newGame], "the game-over card")
        XCTAssertTrue(element(A11y.GameOver.result, in: app).exists, "expected the card to say it was drawn")
        app.buttons[A11y.GameOver.viewBoard].tap()
        require(app.buttons[A11y.Game.previousMove], "the step buttons")
        XCTAssertFalse(draw.exists, "a game that is over has no draw to offer")
        XCTAssertFalse(app.buttons[A11y.Game.resign].exists)
    }

    // MARK: -

    /// Waits for a button that is there to press: one under the board is dimmed until the game
    /// can take it.
    @MainActor
    private func requireEnabled(_ button: XCUIElement, _ description: String, line: UInt = #line) {
        require(button, description, line: line)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: Self.timeout), .completed,
                       "expected \(description) to be enabled", line: line)
    }

    @MainActor
    private func openOnline(extraArguments: [String] = []) -> XCUIApplication {
        let app = launchApp(extraArguments: extraArguments)
        require(app.buttons[A11y.Menu.online], "the Online button")
        app.buttons[A11y.Menu.online].tap()
        require(app.buttons[A11y.Online.host], "the Host button")
        return app
    }
}
