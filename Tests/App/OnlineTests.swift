import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import XCTest
@testable import HexChess

/// Online play against the in-memory server, which keeps the Hex Chess server's rules: the lobby,
/// ratings the server works out, and whole games between two devices. What goes over the wire to
/// the real server is `WireTests`'s.
@MainActor
final class OnlineTests: XCTestCase {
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

    func testANewGameSeatsItsMakerAsBlack() async throws {
        let server = InMemoryServer()
        server.putPlayer("maker", name: "Ana", elo: 1234)
        let maker = OnlineDevice("maker", on: server)

        let match = try await maker.lobby.create()

        let game = try XCTUnwrap(server.games[match.code])
        XCTAssertEqual(game.status, .waiting)
        XCTAssertEqual(game.black.id, "maker")
        XCTAssertEqual(game.black.rating, 1234)
        XCTAssertNil(game.white)
        XCTAssertEqual(match.side, .black, "whoever makes a game plays Black")
        XCTAssertNil(match.opponentID)
        XCTAssertEqual(match.code.count, 6)
        XCTAssertTrue(match.code.allSatisfy { "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains($0) })
        XCTAssertEqual(maker.lastGame.code, match.code)
    }

    func testJoiningTakesWhite() async throws {
        let server = InMemoryServer()
        let made = try await OnlineDevice("maker", on: server).lobby.create()

        let joined = try await OnlineDevice("joiner", on: server).lobby.join(made.code.lowercased())

        XCTAssertEqual(joined.side, .white)
        XCTAssertEqual(joined.opponentID, "maker")
        let game = try XCTUnwrap(server.games[made.code])
        XCTAssertEqual(game.status, .playing)
        XCTAssertEqual(game.white?.id, "joiner")
        XCTAssertEqual(game.white?.rating, Elo.start, "a player the server has not seen starts at 1000")
    }

    func testAFullGameCannotBeJoinedButItsPlayersCanCarryOn() async throws {
        let server = InMemoryServer()
        let made = try await OnlineDevice("maker", on: server).lobby.create()
        let joiner = OnlineDevice("joiner", on: server)
        _ = try await joiner.lobby.join(made.code)

        await assertFails(with: .gameIsFull) { try await OnlineDevice("third", on: server).lobby.join(made.code) }
        await assertFails(with: .noSuchGame) { try await joiner.lobby.join("NOSUCH") }
        await assertFails(with: .noSuchGame) { try await joiner.lobby.join("") }
        let again = try await joiner.lobby.join(made.code)

        XCTAssertEqual(again.side, .white, "typing in a game's code again carries on with it")
        XCTAssertEqual(server.games[made.code]?.white?.id, "joiner")
    }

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
        _ = try await OnlineDevice("joiner", on: server).lobby.join(made.code)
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

    func testWithoutAPlayerThereIsNoOnlinePlay() async throws {
        let server = InMemoryServer()
        let services = OnlineMatch.Services(
            server: server.session { nil }, player: FakeOnlinePlayer(nil), achievements: SpyAchievementService(),
            liveActivity: SpyLiveActivity(), lastGame: LastOnlineGame(defaults: UserDefaults(suiteName: "OnlineTests.nobody")!))
        let lobby = OnlineLobby(services: services)

        await assertFails(with: .noPlayer) { try await lobby.create() }
        XCTAssertTrue(server.games.isEmpty)
    }

    func testMatchmakingPairsTheFirstToWaitAsBlack() async throws {
        let server = InMemoryServer()
        server.codes = ["RANDOM"]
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

    /// The Lock Screen shows a friend's Game Center photo, but a stranger's no more than the game
    /// screen does.
    func testTheLockScreenShowsAFriendsPhotoButNotAStrangers() async throws {
        let photo = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let server = InMemoryServer()
        server.putPlayer("maker", name: "Ana", photo: photo)
        server.putPlayer("joiner", name: "Sam", photo: photo)
        let maker = OnlineDevice("maker", on: server)
        let joiner = OnlineDevice("joiner", on: server)
        let made = try await maker.lobby.create()
        _ = maker.play(made)
        _ = joiner.play(try await joiner.lobby.join(made.code))
        try await waitFor("the maker to see someone join") { !maker.liveActivity.started.isEmpty }
        XCTAssertEqual(maker.liveActivity.started.map(\.photo), [.jpeg(photo)])

        server.codes = ["RANDOM"]
        let first = OnlineDevice("first", on: server)
        let second = OnlineDevice("second", on: server)
        server.putPlayer("first", name: "Kai", photo: photo)
        server.putPlayer("second", name: "Lu", photo: photo)
        let waiting = Task { try await first.lobby.findRandomMatch() }
        try await waitFor("the first player to wait") { server.waitingInQueue == ["first"] }
        _ = second.play(try await second.lobby.findRandomMatch())
        _ = first.play(try await waiting.value)
        try await waitFor("both to see their stranger") {
            !first.liveActivity.started.isEmpty && !second.liveActivity.started.isEmpty
        }
        XCTAssertEqual((first.liveActivity.started + second.liveActivity.started).map(\.photo), [nil, nil])
        XCTAssertEqual(first.liveActivity.started.first?.game.opponentName, "Lu")
    }

    func testTwoDevicesPlayToMateAndTheServerRatesBoth() async throws {
        let server = InMemoryServer()
        server.putPlayer("maker", name: "Ana", country: "PL")
        server.putPlayer("joiner", name: "Sam")
        let maker = OnlineDevice("maker", on: server)
        let joiner = OnlineDevice("joiner", on: server)
        let made = try await maker.lobby.create()
        let black = maker.play(made)
        let joined = try await joiner.lobby.join(made.code)
        let white = joiner.play(joined)

        try await waitFor("the maker to see someone join") { made.opponent != nil }
        XCTAssertEqual(made.opponent?.name, "Sam")
        XCTAssertEqual(maker.achievements.unlocked, [.friendlyHexchange], "someone joined a game made here")
        XCTAssertEqual(maker.liveActivity.started.map(\.game.opponentName), ["Sam"])
        XCTAssertEqual(maker.liveActivity.started.first?.game.playsWhite, false)
        XCTAssertEqual(maker.liveActivity.started.first?.game.headline, "Waiting on Sam…")

        try await play(TestGames.whiteMatesInNine, white: white, black: black)

        XCTAssertEqual(white.game.outcome?.winner, .white)
        XCTAssertEqual(black.game.outcome?.winner, .white)
        try await waitFor("both ratings") { joined.rating != .unknown && made.rating != .unknown }
        XCTAssertEqual(joined.rating, .changed(from: 1000, to: 1016))
        XCTAssertEqual(made.rating, .changed(from: 1000, to: 984))
        XCTAssertEqual(server.players["joiner"]?.elo, 1016)
        XCTAssertEqual(server.players["maker"]?.elo, 984)
        XCTAssertEqual(joiner.player.ratings, [1016])
        XCTAssertEqual(maker.player.ratings, [984])
        try await waitFor("both ends reported") { server.reports[made.code]?.count == 2 }
        XCTAssertEqual(server.reports[made.code], [.white: "checkmate white", .black: "checkmate white"])
        XCTAssertEqual(server.games[made.code]?.rated, true, "both saw the server's end")
        XCTAssertNil(maker.lastGame.code)
        XCTAssertNil(joiner.lastGame.code)

        // The Lock Screen saw every move but the last, by either player, then the result.
        let shown = maker.liveActivity.updates
        XCTAssertEqual(shown.count, 16)
        XCTAssertEqual(shown.first?.moveLine, "Pawn to e5")
        XCTAssertEqual(shown.first?.headline, "Your turn!")
        XCTAssertEqual(shown[1].moveLine, "Knight to g9")
        XCTAssertEqual(shown[1].headline, "Waiting on Sam…")
        XCTAssertTrue(shown.contains { $0.moveLine == "Bishop took pawn on k7" })
        XCTAssertEqual(maker.liveActivity.finished.map(\.headline), ["You lost"])
        XCTAssertEqual(maker.liveActivity.finished.first?.endingLine, "Checkmate")
        XCTAssertEqual(joiner.liveActivity.finished.map(\.headline), ["You won!"])
        XCTAssertNotNil(maker.liveActivity.finished.first?.check, "the mated king")
    }

    /// A guest has no rating, so a game against one counts for neither player.
    func testAGameAgainstAGuestCountsForNeither() async throws {
        let server = InMemoryServer()
        server.putPlayer("maker", name: "Ana")
        let maker = OnlineDevice("maker", on: server)
        let guest = OnlineDevice("guest", on: server, isGuest: true)
        let made = try await maker.lobby.create()
        let black = maker.play(made)
        let joined = try await guest.lobby.join(made.code)
        let white = guest.play(joined)

        try await play(TestGames.whiteMatesInNine, white: white, black: black)

        try await waitFor("the guest to be told") { joined.rating == .guest }
        try await waitFor("both ends reported") { server.reports[made.code]?.count == 2 }
        XCTAssertEqual(server.games[made.code]?.rated, false)
        XCTAssertNil(server.players["guest"]?.elo)
        XCTAssertEqual(server.players["maker"]?.elo, 1000)
        XCTAssertEqual(made.rating, .unknown)
        XCTAssertEqual(guest.player.ratings, [])
        XCTAssertEqual(maker.player.ratings, [])
    }

    /// The same two players: three rated games, and then the rest of the day's are not.
    func testTheSameTwoPlayersGetThreeRatedGames() throws {
        let server = InMemoryServer()
        server.putPlayer("ana")
        server.putPlayer("sam")
        var rated: [Bool?] = []
        for _ in 0..<4 {
            let code = server.create(by: "ana").code
            _ = try server.join(code, by: "sam")
            for (ply, move) in TestGames.whiteMatesInNine.enumerated() {
                try server.play(move, ply: ply, in: code, by: ply.isMultiple(of: 2) ? "sam" : "ana")
            }
            rated.append(server.games[code]?.rated)
        }

        XCTAssertEqual(rated, [true, true, true, false])
        XCTAssertEqual(InMemoryServer.ratedGamesPerPair, 3)
    }

    /// The server takes a move only from the side to move, in order, and only a legal one.
    func testTheServerRefusesWhatTheRulesDoNot() throws {
        let server = InMemoryServer()
        let code = server.create(by: "ana").code
        _ = try server.join(code, by: "sam")
        let first = TestGames.whiteMatesInNine[0]

        XCTAssertThrowsError(try server.play(first, ply: 0, in: code, by: "ana"))
        XCTAssertThrowsError(try server.play(first, ply: 1, in: code, by: "sam"))
        XCTAssertThrowsError(try server.play(TestGames.whiteMatesInNine[1], ply: 0, in: code, by: "sam"))
        XCTAssertThrowsError(try server.play(first, ply: 0, in: code, by: "kim"))
        try server.play(first, ply: 0, in: code, by: "sam")
        XCTAssertNoThrow(try server.play(first, ply: 0, in: code, by: "sam"), "the same move again is harmless")
        XCTAssertEqual(server.games[code]?.moves, [first])
    }

    /// An app that says the game is over while the server's goes on: the game ends, disputed.
    func testAnEndTheServerDidNotSeeIsDisputed() throws {
        let server = InMemoryServer()
        let code = server.create(by: "ana").code
        _ = try server.join(code, by: "sam")

        try server.report(.checkmate(winner: .white), ply: 0, in: code, by: "sam")

        XCTAssertEqual(server.games[code]?.status, .over)
        XCTAssertEqual(server.games[code]?.end?.kind, "disputed")
        XCTAssertEqual(server.games[code]?.rated, false)
    }

    /// An app that saw another end than the server's, after it: the ratings are taken back, and
    /// the device that had shown its change shows none.
    func testAnotherEndAfterTheServersTakesTheRatingsBack() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let made = try await maker.lobby.create()
        made.begin()
        _ = try await OnlineDevice("joiner", on: server).lobby.join(made.code)
        for (ply, move) in TestGames.whiteMatesInNine.enumerated() {
            try server.play(move, ply: ply, in: made.code, by: ply.isMultiple(of: 2) ? "joiner" : "maker")
        }
        try await waitFor("the maker's rating") { made.rating == .changed(from: 1000, to: 984) }

        try server.report(.repetition, ply: 17, in: made.code, by: "joiner")

        try await waitFor("the change taken back") { made.rating == .unknown }
        XCTAssertEqual(maker.player.ratings, [984, 1000])
        XCTAssertEqual(server.players["maker"]?.elo, 1000)
        XCTAssertEqual(server.players["joiner"]?.elo, 1000)
    }

    // MARK: - Helpers

    /// Plays `moves` on the two devices' boards, each waiting for the other to see it.
    private func play(_ moves: [Move], white: GameController, black: GameController) async throws {
        for (ply, move) in moves.enumerated() {
            let (mover, other) = ply.isMultiple(of: 2) ? (white, black) : (black, white)
            mover.play(move)
            XCTAssertEqual(mover.game.moves.count, ply + 1)
            try await waitFor("move \(ply + 1) to reach the other device") { other.game.moves.count == ply + 1 }
        }
    }
}
