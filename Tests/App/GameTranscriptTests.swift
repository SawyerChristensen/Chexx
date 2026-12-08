import HexChessCore
import HexChessFormats
import HexChessUI
import XCTest
@testable import HexChess

/// A finished game in words (`GameTranscript`): who played, where they have names, how it ended,
/// the moves in pairs with the score after them, and last the link that opens it in Hex Chess
/// (`SharedGame`). Share sends the link alone (`GameShareTests`); the words are sent nowhere now.
@MainActor
final class GameTranscriptTests: XCTestCase {
    private var white: String { GameSeats.name(of: .white) }
    private var black: String { GameSeats.name(of: .black) }

    /// Two people sharing the device are known by their colours alone.
    private var colours: GameSeats {
        GameSeats(
            white: GameSeat(side: .white, name: white, isNameless: true),
            black: GameSeat(side: .black, name: black, isNameless: true))
    }

    private func mate() throws -> Game {
        try Game(.glinski, trusting: TestGames.whiteMatesInNine)
    }

    /// The first `plies` moves of the mate, ended by its players.
    private func game(plies: Int, ended outcome: Outcome) throws -> Game {
        let played = try Game(.glinski, trusting: Array(TestGames.whiteMatesInNine.prefix(plies)))
        return try XCTUnwrap(played.ended(outcome)).game
    }

    func testAGameOnOneDeviceIsItsResultAndItsMoves() throws {
        let transcript = GameTranscript(try mate(), seats: colours, result: "White wins by Checkmate!")

        XCTAssertTrue(transcript.title.hasSuffix(" · " + Variant.glinski.localizedName), transcript.title)
        // Nobody is named: "White: White" says nothing. The last pair is White's move alone. The
        // link, on a line of its own, is the one `SharedGameTests` has written out.
        XCTAssertEqual(transcript.text, """
            \(transcript.title)
            White wins by Checkmate!

            1. e5 Ng9 2. Nf4 Rh8 3. d5 Rd8 4. i4 Re8 5. g5 g6 6. Bxk7 Ri5 7. Bxh8+ Bxh8 8. Nxg6 Rh6 9. Nxi7# 1–0

            https://owlorchard.com/hexchess/game?g=glinski&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw
            """)
    }

    func testPlayersOnTwoDevicesAreNamedWithTheirRatings() throws {
        let seats = GameSeats(
            white: GameSeat(side: .white, name: "Sam", rating: 1512),
            black: GameSeat(side: .black, name: "Ada", isOpponentElsewhere: true))
        let resigned = try game(plies: 4, ended: .resignation(winner: .black))

        let transcript = GameTranscript(resigned, seats: seats, result: "Ada wins by Resignation!")

        // Ada is a guest, with no rating.
        XCTAssertEqual(transcript.players, ["\(white): Sam (1512)", "\(black): Ada"])
        XCTAssertEqual(transcript.movetext, "1. e5 Ng9 2. Nf4 Rh8 0–1")
        let link = try XCTUnwrap(transcript.link)
        XCTAssertEqual(transcript.text, """
            \(transcript.title)
            \(white): Sam (1512)
            \(black): Ada
            Ada wins by Resignation!

            1. e5 Ng9 2. Nf4 Rh8 0–1

            \(link.absoluteString)
            """)
        XCTAssertTrue(link.absoluteString.hasPrefix("https://owlorchard.com/hexchess/game?g=glinski&w=Sam&b=Ada&m="))
        XCTAssertTrue(link.absoluteString.hasSuffix("&e=rw"), "White resigned")
    }

    /// The link is the game itself, and who played it: by name as the text names them, and by
    /// their id on the server where the game knew it.
    func testTheLinkOpensTheSameGameWithItsPlayers() throws {
        let seats = GameSeats(
            white: GameSeat(side: .white, name: "Sam", rating: 1512, playerID: "sam1"),
            black: GameSeat(side: .black, name: "Hard", isCPU: true))
        let drawn = try game(plies: 6, ended: .agreement)

        let transcript = GameTranscript(drawn, seats: seats, result: "Draw by Agreement!")

        let shared = try SharedGame(url: try XCTUnwrap(transcript.link))
        XCTAssertEqual(shared.white, SharedGame.Player(name: "Sam", id: "sam1"))
        XCTAssertEqual(shared.black, SharedGame.Player(name: "CPU (Hard)"))
        let opened = try shared.game()
        XCTAssertEqual(opened.moves, drawn.moves)
        XCTAssertEqual(opened.outcome, .agreement)
    }

    /// A player with no name here has none in the link either, but is still who they are on the
    /// server, where they may have a name by the time the link is opened.
    func testAPlayerWithNoNameIsInTheLinkByTheirIDAlone() throws {
        let seats = GameSeats(
            white: GameSeat(side: .white, name: "You", playerID: "guest1", isNameless: true),
            black: GameSeat(side: .black, name: black, isNameless: true))

        let transcript = GameTranscript(try mate(), seats: seats, result: "")

        let shared = try SharedGame(url: try XCTUnwrap(transcript.link))
        XCTAssertEqual(shared.white, SharedGame.Player(id: "guest1"))
        XCTAssertEqual(shared.black, SharedGame.Player())
    }

    /// A level's name alone would not say whose it is; a player with no name is "You" at the
    /// board, which to whoever reads the text would be themselves.
    func testTheCPUIsNamedAsOneAndAPlayerWithNoNameIsNot() throws {
        let seats = GameSeats(
            white: GameSeat(side: .white, name: "You", isNameless: true),
            black: GameSeat(side: .black, name: "Hard", isCPU: true))

        let transcript = GameTranscript(try mate(), seats: seats, result: "White wins by Checkmate!")

        XCTAssertEqual(transcript.players, ["\(black): CPU (Hard)"])
    }

    func testAnEmptySeatIsLeftOut() throws {
        let seats = GameSeats(
            white: GameSeat(side: .white, name: "Waiting for opponent", isEmpty: true),
            black: GameSeat(side: .black, name: "Sam"))

        let transcript = GameTranscript(try mate(), seats: seats, result: "")

        XCTAssertEqual(transcript.players, ["\(black): Sam"])
    }

    func testADrawIsAHalfEach() throws {
        let drawn = try game(plies: 3, ended: .agreement)

        let transcript = GameTranscript(drawn, seats: colours, result: "Draw by Agreement!")

        XCTAssertEqual(transcript.movetext, "1. e5 Ng9 2. Nf4 ½–½")
    }

    /// A game given up before its first move is its score alone.
    func testAGameWithNoMovesIsItsScore() throws {
        let resigned = try game(plies: 0, ended: .resignation(winner: .black))

        let transcript = GameTranscript(resigned, seats: colours, result: "Black wins by Resignation!")

        XCTAssertEqual(transcript.movetext, "0–1")
    }
}
