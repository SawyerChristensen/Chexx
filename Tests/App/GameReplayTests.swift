import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// A finished game opened from its link (`GameReplay`, `GameSetup.replay`): a game to look at.
/// Nobody plays it, nothing reacts to it, and its players are who the link says, or who the server
/// says they are now.
@MainActor
final class GameReplayTests: XCTestCase {
    private func shared(
        white: SharedGame.Player = .init(), black: SharedGame.Player = .init()
    ) throws -> SharedGame {
        let mate = try Game(.glinski, trusting: TestGames.whiteMatesInNine)
        return try XCTUnwrap(SharedGame(mate, white: white, black: black))
    }

    private func replay(_ shared: SharedGame) throws -> GameReplay {
        try XCTUnwrap(GameReplay(shared) { _ in nil })
    }

    // MARK: - A game to look at

    func testAReplayIsOverAndTakesNoMoves() throws {
        let controller = GameSetup.replay(try replay(try shared())).makeController(services: .disconnected)
        controller.start()

        XCTAssertEqual(controller.game.outcome, .checkmate(winner: .white))
        XCTAssertEqual(controller.game.moves, TestGames.whiteMatesInNine)
        XCTAssertEqual(controller.orientation, .white)
        XCTAssertEqual(controller.movableSides, [])
        XCTAssertEqual(controller.mode.actions, [])
        XCTAssertFalse(controller.canUndo)
        XCTAssertFalse(controller.canResign)
        XCTAssertFalse(controller.canOfferDraw)
        XCTAssertFalse(controller.isWaitingForOpponent)
    }

    func testAReplayIsSteppedThrough() throws {
        let controller = GameSetup.replay(try replay(try shared())).makeController(services: .disconnected)
        controller.start()

        controller.show(ply: 0)
        XCTAssertEqual(controller.shownPly, 0)
        XCTAssertEqual(controller.movableSides, [], "the start of a finished game takes no move either")
        controller.play(TestGames.whiteMatesInNine[0])
        XCTAssertEqual(controller.game.moves.count, 17, "a move on the board changes nothing")

        controller.step(by: 1)
        XCTAssertEqual(controller.shownGame.lastMove?.notation, "e5")
        controller.show(ply: 17)
        XCTAssertNil(controller.reviewed, "back at the newest move")
    }

    /// No file, no achievement, no win counted: the game was played somewhere else, by someone else.
    func testNothingIsSavedEarnedOrCounted() throws {
        let achievements = SpyAchievementService()
        let reviews = SpyReviewPrompting()
        let folder = try TestGames.folder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let controller = GameSetup.replay(try replay(try shared())).makeController(
            services: GameServices(achievements: achievements, reviews: reviews),
            saves: SavedGames(directory: folder))
        controller.start()
        controller.show(ply: 3)
        controller.stop()

        XCTAssertEqual(achievements.unlocked, [])
        XCTAssertEqual(achievements.recordedWins.count, 0)
        XCTAssertEqual(reviews.requests, 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    func testALinkThatIsNoWholeGameIsNotShown() {
        let going = SharedGame(variant: "glinski", moves: Array(TestGames.whiteMatesInNine.prefix(5)))
        XCTAssertNil(GameReplay(going) { _ in nil })
        XCTAssertNil(GameReplay(SharedGame(variant: "shogi", moves: [])) { _ in nil })
    }

    // MARK: - Who played

    func testWithNothingInTheLinkThePlayersAreTheirColours() throws {
        let seats = GameSeats(replay: try replay(try shared()))

        XCTAssertEqual(seats.white.name, GameSeats.name(of: .white))
        XCTAssertEqual(seats.black.name, GameSeats.name(of: .black))
        XCTAssertTrue(seats.white.isNameless && seats.black.isNameless)
        XCTAssertNil(seats.white.photo)
    }

    /// With no network the lookup finds nobody, and the link's names stand.
    func testThePlayersAreNamedAsTheLinkNamesThem() async throws {
        var asked: [String] = []
        let shared = try shared(white: .init(name: "Sam", id: "sam1"), black: .init(name: "CPU (Hard)"))
        let replay = try XCTUnwrap(GameReplay(shared) { id in
            asked.append(id)
            return nil
        })

        replay.begin()
        try await waitFor("the server to be asked") { !asked.isEmpty }
        replay.begin()

        let seats = GameSeats(replay: replay)
        XCTAssertEqual(seats.white.name, "Sam")
        XCTAssertEqual(seats.white.playerID, "sam1")
        XCTAssertEqual(seats.black.name, "CPU (Hard)")
        XCTAssertFalse(seats.white.isNameless || seats.black.isNameless)
        XCTAssertEqual(asked, ["sam1"], "once, and only for a player with an id")
    }

    /// Where the server knows a player, their name and picture are theirs as they are now.
    func testThePlayersAreAsTheServerKnowsThemNow() async throws {
        let server = InMemoryServer()
        let photo = Data([0xFF, 0xD8, 0xFF])
        server.putPlayer("sam1", name: "Samantha", country: "NZ", photo: photo)
        let device = OnlineDevice("reader", on: server)
        let shared = try shared(white: .init(name: "Sam", id: "sam1"), black: .init(name: "Ada", id: "nobody"))
        let replay = try XCTUnwrap(GameReplay(shared, profile: device.lobby.profile(of:)))
        XCTAssertEqual(GameSeats(replay: replay).white.name, "Sam", "until the server answers")

        _ = GameSetup.replay(replay).makeController(services: .disconnected)
        try await waitFor("the server's answer") { replay.profiles[.white] != nil }

        let seats = GameSeats(replay: replay)
        XCTAssertEqual(seats.white.name, "Samantha")
        XCTAssertEqual(seats.white.country, "NZ")
        XCTAssertEqual(seats.white.photo, .jpeg(photo))
        XCTAssertEqual(seats.black.name, "Ada", "nobody of that id: the link's name stands")
        XCTAssertNil(seats.black.photo)
    }

    /// With nobody signed in, not even as a guest, there is no server to ask.
    func testWithNobodySignedInNobodyIsLookedUp() async throws {
        let server = InMemoryServer()
        server.putPlayer("sam1", name: "Samantha")
        let lobby = OnlineLobby(services: OnlineMatch.Services(
            server: server.session { nil }, player: FakeOnlinePlayer(nil), achievements: SpyAchievementService(),
            liveActivity: SpyLiveActivity(), lastGame: LastOnlineGame(defaults: UserDefaults(suiteName: #function)!)))

        let found = await lobby.profile(of: "sam1")

        XCTAssertNil(found)
    }

    /// Shared again from the replay, the game's link still says who played.
    func testAReplaySharedAgainIsTheSameLink() throws {
        let shared = try shared(white: .init(name: "Sam", id: "sam1"), black: .init(name: "CPU (Hard)"))
        let replay = try replay(shared)

        let transcript = GameTranscript(replay.game, seats: GameSeats(replay: replay), result: "")

        XCTAssertEqual(transcript.link, try shared.url())
        XCTAssertEqual(transcript.players.count, 2)
    }
}
