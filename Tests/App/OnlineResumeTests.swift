import Foundation
import HexChessCore
import XCTest
@testable import HexChess

/// The game an online page offers to resume, against the in-memory server: only one with an
/// opponent, so a code made and thrown away is never offered, and a game someone joined is kept
/// until it ends (`OnlineLobby.hasGameToResume`).
@MainActor
final class OnlineResumeTests: XCTestCase {
    func testANewGameLeavesTheLastAndADiscardedOneGoes() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let first = try await maker.lobby.create()

        let second = try await maker.lobby.create()

        XCTAssertNil(server.games[first.code], "a game nobody joined goes when its maker makes another")
        XCTAssertNotNil(server.games[second.code])

        maker.lobby.discard(second)

        try await waitFor("the unjoined game to go") { server.games[second.code] == nil }
        XCTAssertNil(maker.lastGame.code)
        XCTAssertFalse(maker.lobby.hasGameToResume)
    }

    /// Resume is for a game with an opponent: a code made and walked away from never offers it, and
    /// one a friend joined does, from the moment the maker sees them join.
    func testAGameIsToResumeOnceSomeoneJoinsIt() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let made = try await maker.lobby.create()
        made.begin()
        XCTAssertFalse(maker.lobby.hasGameToResume, "nobody has joined")

        _ = try await OnlineDevice("joiner", on: server).lobby.join(made.code)

        try await waitFor("the maker to see someone join") { made.opponentID != nil }
        XCTAssertTrue(maker.lobby.hasGameToResume)
        XCTAssertEqual(maker.lastGame.code, made.code)
    }

    /// A code made and thrown away leaves the game there was to resume as it was.
    func testAThrownAwayCodeKeepsTheGameToResume() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let first = try await maker.lobby.create()
        first.begin()
        _ = try await OnlineDevice("joiner", on: server).lobby.join(first.code)
        try await waitFor("the maker to see someone join") { first.opponentID != nil }
        first.leave()

        let second = try await maker.lobby.create()
        XCTAssertEqual(maker.lastGame.code, first.code, "a new code is no game to resume")
        maker.lobby.discard(second)

        try await waitFor("the unjoined game to go") { server.games[second.code] == nil }
        XCTAssertNotNil(server.games[first.code], "a game someone joined stays")
        XCTAssertEqual(maker.lastGame.code, first.code)
        XCTAssertTrue(maker.lobby.hasGameToResume)
    }

    /// Leaving a game someone joined leaves it on the server, to come back to.
    func testAGameSomeoneJoinedStaysWhenItsScreenCloses() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let made = try await maker.lobby.create()
        _ = try await OnlineDevice("joiner", on: server).lobby.join(made.code)
        _ = maker.play(made)
        try await waitFor("the maker to see someone join") { made.opponentID != nil }

        made.leave()

        XCTAssertNotNil(server.games[made.code])
        XCTAssertEqual(maker.lastGame.code, made.code)
    }

    func testResumingStartsFromTheServersMovesAndForgetsAGameThatHasGone() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let made = try await maker.lobby.create()
        made.begin()
        _ = try await OnlineDevice("joiner", on: server).lobby.join(made.code)
        try await waitFor("the maker to see someone join") { made.opponentID != nil }
        let moves = Array(TestGames.whiteMatesInNine.prefix(3))
        for (ply, move) in moves.enumerated() {
            try server.play(move, ply: ply, in: made.code, by: ply.isMultiple(of: 2) ? "joiner" : "maker")
        }
        XCTAssertTrue(maker.lobby.hasGameToResume)

        let resumed = try await maker.lobby.resume()

        XCTAssertEqual(resumed.side, .black)
        XCTAssertEqual(resumed.startingMoves, moves)
        XCTAssertEqual(resumed.opponentID, "joiner")

        server.removeGame(made.code)
        await assertFails(with: .noSuchGame) { try await maker.lobby.resume() }
        XCTAssertNil(maker.lastGame.code)
        XCTAssertFalse(maker.lobby.hasGameToResume)
    }

    /// A turn notification names a game; one this player is not in opens nothing.
    func testOpeningANotifiedGame() async throws {
        let server = InMemoryServer()
        let made = try await OnlineDevice("maker", on: server).lobby.create()
        let joiner = OnlineDevice("joiner", on: server)
        _ = try await joiner.lobby.join(made.code)
        let elsewhere = OnlineDevice("elsewhere", on: server)

        let opened = try await joiner.lobby.open(made.code)

        XCTAssertEqual(opened.side, .white)
        await assertFails(with: .noSuchGame) { try await elsewhere.lobby.open(made.code) }
        XCTAssertNil(elsewhere.lastGame.code)
    }
}
