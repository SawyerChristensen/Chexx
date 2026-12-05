import XCTest
import HexChessUI

/// One side of a whole online game on the Hex Chess server running on this Mac (`npm run dev` in
/// `Backend/cloudflare`), for two simulators to play each other. Skipped unless the test runner is
/// given the server's address, so `test.sh` never runs it. Start Black's first: Random Match seats
/// whoever waits first as Black.
///
/// ```
/// TEST_RUNNER_HEXCHESS_LOCAL_SERVER=http://127.0.0.1:8787/v1 TEST_RUNNER_HEXCHESS_PLAYER=alice \
/// TEST_RUNNER_HEXCHESS_SIDE=black xcodebuild test-without-building … \
///   -only-testing:HexChessUITests/LocalServerUITests -destination id=<first simulator>
/// ```
///
/// and the same with `bob`, `white` and the second simulator. Each plays its moves of White's mate
/// in nine (`GameUITests`) and waits for the other's.
final class LocalServerUITests: HexChessUITestCase {
    private let mateInNine: [(from: String, to: String, notation: String)] = [
        ("e4", "e5", "e5"), ("d9", "g9", "Ng9"), ("h1", "f4", "Nf4"), ("i8", "h8", "Rh8"),
        ("d3", "d5", "d5"), ("c8", "d8", "Rd8"), ("i2", "i4", "i4"), ("d8", "e8", "Re8"),
        ("g4", "g5", "g5"), ("g7", "g6", "g6"), ("f3", "k7", "Bxk7"), ("e8", "i5", "Ri5"),
        ("k7", "h8", "Bxh8+"), ("f9", "h8", "Bxh8"), ("f4", "g6", "Nxg6"), ("i5", "h6", "Rh6"),
        ("g6", "i7", "Nxi7#"),
    ]

    @MainActor
    func testOneSideOfAGameOnTheLocalServer() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["HEXCHESS_LOCAL_SERVER"], let player = environment["HEXCHESS_PLAYER"],
              let side = environment["HEXCHESS_SIDE"] else {
            throw XCTSkip("needs HEXCHESS_LOCAL_SERVER, HEXCHESS_PLAYER and HEXCHESS_SIDE")
        }
        let playsWhite = side == "white"
        let app = launchApp(extraArguments: ["-serverURL", server, "-devPlayer", player])
        require(app.buttons[A11y.Menu.online], "the Online button")
        // The made-up player signs in just after launch.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "signing in")], timeout: 3)
        app.buttons[A11y.Menu.online].tap()
        require(app.buttons[A11y.Online.randomMatch], "the Random Match button")
        app.buttons[A11y.Online.randomMatch].tap()

        require(element(A11y.Game.board, in: app), "the board, once paired", timeout: 120)
        require(element(A11y.Online.opponent, in: app), "the opponent's name")

        var played: [String] = []
        for (ply, move) in mateInNine.enumerated() {
            if ply.isMultiple(of: 2) == playsWhite {
                tap(move.from, then: move.to, in: app)
            }
            played.append(move.notation)
            // The other side may have answered already.
            let sofar = played.joined(separator: " ")
            let moves = element(A11y.Game.moveHistory, in: app)
            let shown = expectation(for: NSPredicate(format: "value == %@ OR value BEGINSWITH %@", sofar, sofar + " "),
                                    evaluatedWith: moves)
            XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 120), .completed,
                           "expected \(sofar), saw \(moves.value ?? "")")
        }

        require(app.buttons[A11y.GameOver.viewBoard], "the game-over window")
        // The rating line comes with the server's end.
        let rating = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "ELO")).firstMatch
        require(rating, "the rating line")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "\(player) at the end"
        shot.lifetime = .keepAlways
        add(shot)
        print("RATING LINE (\(player)): \(rating.label)")
    }
}
