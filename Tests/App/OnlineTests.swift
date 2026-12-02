import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// Online play against an in-memory server: the documents as 1.x writes and reads them, the
/// lobby, ratings, and whole games between two devices, or between this one and someone on 1.x.
@MainActor
final class OnlineTests: XCTestCase {
    private let glinski = Variant.glinski

    // MARK: - The documents 1.x shares

    func testANewGameIsWrittenAs1xWritesIt() async throws {
        let server = InMemoryServer()
        server.putUser("maker", ["eloScore": 1234])
        let maker = OnlineDevice("maker", on: server)

        let match = try await maker.lobby.create()

        let fields = try XCTUnwrap(server.games[match.code])
        XCTAssertEqual(fields["player1Id"] as? String, "maker")
        XCTAssertEqual(fields["player1Color"] as? String, "black")
        XCTAssertEqual(fields["player1Elo"] as? Int, 1234)
        XCTAssertEqual(fields["hexPgn"] as? [Int], [])
        XCTAssertEqual(fields["status"] as? String, "waiting")
        XCTAssertEqual(Set(fields.keys), ["player1Id", "player1Color", "player1Elo", "hexPgn", "status"])
        XCTAssertEqual(match.side, .black, "whoever makes a game plays Black")
        XCTAssertEqual(match.code.count, 6)
        XCTAssertTrue(match.code.allSatisfy { "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains($0) })
        XCTAssertEqual(maker.lastGame.code, match.code)
    }

    func testJoiningTakesWhiteAndWritesWhat1xWrites() async throws {
        let server = InMemoryServer()
        let made = try await OnlineDevice("maker", on: server).lobby.create()

        let joined = try await OnlineDevice("joiner", on: server).lobby.join(made.code)

        XCTAssertEqual(joined.side, .white)
        XCTAssertEqual(joined.opponentID, "maker")
        let fields = try XCTUnwrap(server.games[made.code])
        XCTAssertEqual(fields["player2Id"] as? String, "joiner")
        XCTAssertEqual(fields["player2Color"] as? String, "white")
        XCTAssertEqual(fields["player2Elo"] as? Int, Elo.start, "a player with no rating plays as a new one")
        XCTAssertEqual(fields["status"] as? String, "in-progress")
    }

    func testAGame1xWroteIsReadAndWrittenBackByteForByte() throws {
        let bytes = RecordedGames.first.hexPgn.map(Int.init)
        let document = try XCTUnwrap(OnlineGameDocument(fields: [
            "player1Id": "b", "player1Color": "black", "player1Elo": 990,
            "player2Id": "w", "player2Color": "white", "player2Elo": 1010,
            "hexPgn": bytes, "status": "in-progress", "lastUpdated": Date(),
        ]))

        XCTAssertEqual(document.moves.count, try OnlineMoves.moves(from: bytes).count)
        XCTAssertEqual(document.fields["hexPgn"] as? [Int], bytes)
        XCTAssertEqual(document.seat(of: "w")?.side, .white)
        XCTAssertEqual(document.seat(of: "w")?.elo, 1010)
        XCTAssertEqual(document.opponent(of: "w")?.playerID, "b")
        XCTAssertNil(document.seat(of: "someone else"))
        XCTAssertFalse(document.isRandomMatch)
        XCTAssertNil(OnlineGameDocument(fields: ["player1Id": "b", "hexPgn": [0, 6, 300]]),
                     "a game whose moves cannot be read is no game")
    }

    // MARK: - Ratings

    /// Every rating change phase 0 recorded from 1.x.
    func testRatingsChangeAs1xChangedThem() throws {
        struct Change: Decodable { let a, b, newA, newB: Int; let score: Double }
        let fixture = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../Support/Fixtures/v1-elo.json")
        let changes = try JSONDecoder().decode([Change].self, from: Data(contentsOf: fixture))
        XCTAssertFalse(changes.isEmpty)

        for change in changes {
            XCTAssertEqual(Elo.rating(change.a, against: change.b, scoring: change.score), change.newA, "\(change)")
            XCTAssertEqual(Elo.rating(change.b, against: change.a, scoring: 1 - change.score), change.newB, "\(change)")
        }
    }

    func testTheRatingLineSignsTheChangeAndTellsAGuestToSignIn() {
        typealias Change = OnlineMatch.RatingChange
        XCTAssertEqual(Change.changed(from: 1200, to: 1216).text, "Your ELO rating changed from 1200 to 1216 (+16)")
        XCTAssertTrue(Change.changed(from: 1200, to: 1184).text.hasSuffix("(-16)"))
        XCTAssertTrue(Change.changed(from: 1200, to: 1200).text.hasSuffix("(+0)"))
        XCTAssertEqual(Change.guest.text, "Sign in to track your ELO rating")
        XCTAssertEqual(Change.unknown.text, "")
    }

    // MARK: - The lobby

    func testAFullGameCannotBeJoinedButItsPlayersCanCarryOn() async throws {
        let server = InMemoryServer()
        let made = try await OnlineDevice("maker", on: server).lobby.create()
        let joiner = OnlineDevice("joiner", on: server)
        _ = try await joiner.lobby.join(made.code)

        await assertFails(with: .gameIsFull) { try await OnlineDevice("third", on: server).lobby.join(made.code) }
        await assertFails(with: .noSuchGame) { try await joiner.lobby.join("NOSUCH") }
        let again = try await joiner.lobby.join(made.code)

        XCTAssertEqual(again.side, .white, "typing in a game's code again carries on with it")
        XCTAssertEqual(server.games[made.code]?["player2Id"] as? String, "joiner")
    }

    func testANewGameReplacesTheLastAndOneNobodyJoinedIsDeleted() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let first = try await maker.lobby.create()

        let second = try await maker.lobby.create()

        XCTAssertNil(server.games[first.code], "1.x deletes the game it was last in when it makes another")
        XCTAssertNotNil(server.games[second.code])

        maker.lobby.discard(second)

        try await waitFor("the unjoined game to go") { server.games[second.code] == nil }
        XCTAssertNil(maker.lastGame.code)
        XCTAssertFalse(maker.lobby.hasGameToResume)
    }

    func testResumingStartsFromTheServersMovesAndForgetsAGameThatHasGone() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let made = try await maker.lobby.create()
        _ = try await OnlineDevice("joiner", on: server).lobby.join(made.code)
        let moves = Array(TestGames.whiteMatesInNine.prefix(3))
        try await server.send(moves, to: made.code)
        XCTAssertTrue(maker.lobby.hasGameToResume)

        let resumed = try await maker.lobby.resume()

        XCTAssertEqual(resumed.side, .black)
        XCTAssertEqual(resumed.startingMoves, moves)
        XCTAssertEqual(resumed.opponentID, "joiner")

        try await server.delete(made.code)
        await assertFails(with: .noSuchGame) { try await maker.lobby.resume() }
        XCTAssertNil(maker.lastGame.code)
        XCTAssertFalse(maker.lobby.hasGameToResume)
    }

    func testMatchmakingPairsTheFirstToWaitAsBlack() async throws {
        let server = InMemoryServer()
        server.matchCodes = ["RANDOM"]
        let first = OnlineDevice("first", on: server)
        let second = OnlineDevice("second", on: server)

        let waiting = Task { try await first.lobby.findRandomMatch() }
        try await waitFor("the first player to wait") { server.waitingInQueue == ["first"] }
        let white = try await second.lobby.findRandomMatch()
        let black = try await waiting.value

        XCTAssertEqual([black.code, white.code], ["RANDOM", "RANDOM"])
        XCTAssertEqual(black.side, .black)
        XCTAssertEqual(white.side, .white)
        XCTAssertTrue(black.isRandomMatch && white.isRandomMatch)
        XCTAssertEqual(server.waitingInQueue, [], "both left the queue")
        XCTAssertEqual(first.lastGame.code, "RANDOM")
    }

    func testGivingUpTheSearchLeavesTheQueue() async throws {
        let server = InMemoryServer()
        let device = OnlineDevice("alone", on: server)
        let search = Task { try await device.lobby.findRandomMatch() }
        try await waitFor("the search to start") { server.waitingInQueue == ["alone"] }

        search.cancel()

        do {
            _ = try await search.value
            XCTFail("nobody else was looking")
        } catch is CancellationError {}
        XCTAssertEqual(server.waitingInQueue, [])
    }

    // MARK: - Whole games

    func testTwoDevicesPlayToMateAndEachChangesItsOwnRating() async throws {
        let server = InMemoryServer()
        server.putUser("maker", ["displayName": "Ana", "country": "PL"])
        server.putUser("joiner", ["displayName": "Sam"])
        let maker = OnlineDevice("maker", on: server)
        let joiner = OnlineDevice("joiner", on: server)
        let made = try await maker.lobby.create()
        let black = maker.play(made)
        let joined = try await joiner.lobby.join(made.code)
        let white = joiner.play(joined)

        try await waitFor("the maker to see someone join") { made.opponent != nil }
        XCTAssertEqual(made.opponent?.name, "Sam")
        XCTAssertEqual(maker.achievements.unlocked, [.friendlyHexchange], "someone joined a game made here")
        XCTAssertEqual(maker.liveActivity.started.map(\.opponentName), ["Sam"])

        for (ply, move) in TestGames.whiteMatesInNine.enumerated() {
            let (mover, other) = ply.isMultiple(of: 2) ? (white, black) : (black, white)
            mover.play(move)
            XCTAssertEqual(mover.game.moves.count, ply + 1)
            try await waitFor("move \(ply + 1) to reach the other device") { other.game.moves.count == ply + 1 }
        }

        XCTAssertEqual(white.game.outcome?.winner, .white)
        XCTAssertEqual(black.game.outcome?.winner, .white)
        try await waitFor("both ratings to change") { joined.rating != .unknown && made.rating != .unknown }
        XCTAssertEqual(joined.rating, .changed(from: 1000, to: 1016))
        XCTAssertEqual(made.rating, .changed(from: 1000, to: 984))
        XCTAssertEqual(server.users["joiner"]?["eloScore"] as? Int, 1016)
        XCTAssertEqual(server.users["maker"]?["eloScore"] as? Int, 984)
        XCTAssertEqual(joiner.player.ratings, [1016])
        XCTAssertEqual(maker.player.ratings, [984])
        try await waitFor("the game to go once both have seen the end") { server.games[made.code] == nil }
        XCTAssertNil(maker.lastGame.code)
        XCTAssertNil(joiner.lastGame.code)

        // The Lock Screen heard each of the opponent's moves.
        XCTAssertEqual(maker.liveActivity.updates.count, 9)
        XCTAssertEqual(maker.liveActivity.updates.first, "Sam moved to e5")
        XCTAssertEqual(maker.liveActivity.updates[5], "Sam captured Pawn at k7")
        XCTAssertGreaterThan(maker.liveActivity.ends, 0)
    }

    func testAGuestIsToldToSignInAndKeepsNoRating() async throws {
        let server = InMemoryServer()
        server.putUser("maker", ["displayName": "Ana"])
        let maker = OnlineDevice("maker", on: server)
        let guest = OnlineDevice("guest", on: server, isGuest: true)
        let made = try await maker.lobby.create()
        let black = maker.play(made)
        let joined = try await guest.lobby.join(made.code)
        let white = guest.play(joined)

        for (ply, move) in TestGames.whiteMatesInNine.enumerated() {
            (ply.isMultiple(of: 2) ? white : black).play(move)
            try await waitFor("move \(ply + 1)") { black.game.moves.count == ply + 1 && white.game.moves.count == ply + 1 }
        }

        try await waitFor("both ratings to settle") { joined.rating != .unknown && made.rating != .unknown }
        XCTAssertEqual(joined.rating, .guest)
        XCTAssertNil(server.users["guest"]?["eloScore"])
        XCTAssertEqual(guest.player.ratings, [])
        XCTAssertEqual(made.rating, .changed(from: 1000, to: 984), "a guest still plays as a new player")
    }

    /// Black here, against someone on 1.x who joined. What each writes the other reads, in whole
    /// games 1.x recorded.
    func testWholeGamesAgainstSomeoneOn1x() async throws {
        let games = try RecordedGames.prefix(20)
            .map { try OnlineMoves.moves(from: $0.hexPgn.map(Int.init)) }
            .filter { (try? Game(glinski, replaying: Array($0.dropLast())))?.outcome == nil }
            .filter { (try? Game(glinski, replaying: $0)) != nil }
            .prefix(3)
        XCTAssertEqual(games.count, 3)

        for (number, moves) in games.enumerated() {
            let server = InMemoryServer()
            let device = OnlineDevice("here", on: server)
            let made = try await device.lobby.create()
            server.update(made.code, with: [
                "player2Id": "v1", "player2Color": "white", "player2Elo": 1000, "status": "in-progress",
            ])
            let black = device.play(made)

            for (ply, move) in moves.enumerated() {
                let field = try OnlineMoves.field(for: Array(moves[...ply]))
                if ply.isMultiple(of: 2) {
                    // 1.x writes the whole game, every time.
                    server.update(made.code, with: ["hexPgn": field])
                    try await waitFor("game \(number), move \(ply + 1) to arrive") { black.game.moves.count == ply + 1 }
                } else {
                    black.play(move)
                    try await waitFor("game \(number), move \(ply + 1) to be sent") {
                        server.games[made.code]?["hexPgn"] as? [Int] == field
                    }
                }
            }
            XCTAssertEqual(black.game.moves, moves)
        }
    }

    /// 1.x lets a pawn take en passant later than 2.0 does. Played here, its move is taken on trust.
    func testAMoveOnly1xAllowsIsPlayedOnTrust() async throws {
        let lateCapture = ["b1 b2", "f7 f6", "e4 e6", "b7 b5", "c2 c3", "f6 e5"].map(glinski.move)
        let server = InMemoryServer()
        server.put(OnlineGameDocument(creator: "v1", elo: 1000).fields, at: "VERONE")
        let device = OnlineDevice("here", on: server)
        let joined = try await device.lobby.join("VERONE")
        let white = device.play(joined)

        for (ply, move) in lateCapture.enumerated() {
            let field = try OnlineMoves.field(for: Array(lateCapture[...ply]))
            if ply.isMultiple(of: 2) {
                white.play(move)
                try await waitFor("move \(ply + 1) to be sent") { server.games["VERONE"]?["hexPgn"] as? [Int] == field }
            } else {
                server.update("VERONE", with: ["hexPgn": field])
                try await waitFor("move \(ply + 1) to arrive") { white.game.moves.count == ply + 1 }
            }
        }

        XCTAssertNil(white.game.position[glinski.board.cell(named: "e6")!], "the pawn on e6 was taken")
        XCTAssertEqual(white.game.sideToMove, .white)
    }
}
