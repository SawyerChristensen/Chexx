import HexChessCore
import HexChessEngine
import HexChessFormats
import XCTest
@testable import HexChess

/// The player's history as games are played (`HistoryReaction`): one file a game, however it was
/// played, that goes on when the game is picked up again and follows a move taken back.
@MainActor
final class HistoryReactionTests: XCTestCase {
    private let glinski = Variant.glinski
    private var folder: URL!
    private var history: GameHistory { GameHistory(directory: folder.appending(path: "Games")) }
    private var saves: SavedGames { SavedGames(directory: folder) }
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        folder = try TestGames.folder()
        UserDefaults().removePersistentDomain(forName: "HistoryReactionTests")
        defaults = UserDefaults(suiteName: "HistoryReactionTests")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// The game `setup` makes, as the menu makes it, with everything that reacts to it.
    private func controller(_ setup: GameSetup) -> GameController {
        setup.makeController(
            services: GameServices(
                achievements: SpyAchievementService(), reviews: SpyReviewPrompting(), history: history),
            saves: saves, defaults: defaults)
    }

    // MARK: - On this device

    func testAGamePassedBetweenTwoPeopleIsKeptFromItsFirstMoveToItsMate() throws {
        let controller = controller(.passAndPlay(resume: false))
        XCTAssertEqual(history.games().count, 0, "nothing is kept of a game nobody has moved in")

        for move in TestGames.whiteMatesInNine { controller.play(move) }

        let game = try XCTUnwrap(history.games().first)
        XCTAssertEqual(history.games().count, 1)
        XCTAssertEqual(game.opponent, .passAndPlay)
        XCTAssertNil(game.side, "both sides were played here")
        XCTAssertEqual(game.moves, TestGames.whiteMatesInNine)
        XCTAssertEqual(game.outcome, .checkmate(winner: .white))
    }

    func testAMoveTakenBackIsTakenOutOfTheHistory() {
        let controller = controller(.passAndPlay(resume: false))
        for move in ["f5 f6", "e7 e6"] { controller.play(glinski.move(move)) }

        controller.undo()
        XCTAssertEqual(history.games().map(\.moves), [glinski.moves("f5 f6")])
        controller.play(glinski.move("g7 g6"))
        XCTAssertEqual(history.games().map(\.moves), [glinski.moves("f5 f6, g7 g6")])

        controller.undo()
        controller.undo()
        XCTAssertEqual(history.games().count, 0, "back at the start, there is no game")
    }

    func testARematchIsAGameOfItsOwn() {
        let controller = controller(.passAndPlay(resume: false))
        for move in TestGames.whiteMatesInNine { controller.play(move) }
        controller.rematch()
        XCTAssertEqual(history.games().count, 1, "not until a move is made in it")

        controller.play(glinski.move("f5 f6"))

        XCTAssertEqual(history.games().count, 2)
        XCTAssertEqual(Set(history.games().map(\.moves.count)), [1, 17])
    }

    func testAGamePickedUpAgainGoesOnInItsOwnFile() {
        let left = controller(.passAndPlay(resume: false))
        for move in ["f5 f6", "e7 e6"] { left.play(glinski.move(move)) }
        left.stop()

        let resumed = controller(.passAndPlay(resume: true))
        XCTAssertEqual(resumed.game.moves.count, 2)
        resumed.play(glinski.move("e4 e5"))

        XCTAssertEqual(history.games().map(\.moves), [glinski.moves("f5 f6, e7 e6, e4 e5")])

        // A new game leaves the one it replaces in the history.
        controller(.passAndPlay(resume: false)).play(glinski.move("g4 g5"))
        XCTAssertEqual(history.games().count, 2)
    }

    func testAGameAgainstTheCPUKeepsItsLevelAndThePlayersSide() throws {
        defaults.set(CPULevel.hard.id, for: .cpuLevel)
        let controller = controller(.cpu(resume: false))
        controller.play(glinski.move("f5 f6"))
        controller.resign()
        controller.stop()

        let game = try XCTUnwrap(history.games().first)
        XCTAssertEqual(game.opponent, .cpu(level: "hard"))
        XCTAssertEqual(game.side, .white)
        XCTAssertEqual(game.moves.first, glinski.move("f5 f6"))
    }

    // MARK: - With someone elsewhere

    /// A friend, who came by the game's code, is kept by their id too, for their photo; a stranger
    /// from Random Match by their name alone.
    func testAnOnlineOpponentIsKeptByNameAndOnlyAFriendById() async throws {
        let server = InMemoryServer()
        server.putPlayer("ana", name: "Ana", country: "PT")
        server.putPlayer("bo", name: "Bo", country: "DK")
        let made = try await OnlineDevice("ana", on: server).lobby.create()
        let joined = try await OnlineDevice("bo", on: server).lobby.join(made.code)
        try await waitFor("Bo to see Ana") { joined.opponentName != nil }

        XCTAssertEqual(
            OnlineMode(match: joined).recordedOpponent,
            .online(.init(name: "Ana 🇵🇹", id: "ana"), code: made.code, isRandomMatch: false))

        let first = OnlineDevice("ana", on: server), second = OnlineDevice("bo", on: server)
        let waiting = Task { try await first.lobby.findRandomMatch() }
        try await waitFor("Ana to wait") { server.waitingInQueue == ["ana"] }
        let stranger = try await second.lobby.findRandomMatch()
        _ = try await waiting.value
        try await waitFor("Bo to see Ana again") { stranger.opponentName != nil }

        XCTAssertEqual(
            OnlineMode(match: stranger).recordedOpponent,
            .online(.init(name: "Ana 🇵🇹"), code: stranger.code, isRandomMatch: true))
    }

    func testAnOnlineGameIsKeptAsItIsPlayedAndOnceHoweverOftenItIsOpened() async throws {
        let server = InMemoryServer()
        server.putPlayer("ana", name: "Ana")
        server.putPlayer("bo", name: "Bo")
        let ana = OnlineDevice("ana", on: server), bo = OnlineDevice("bo", on: server)
        let made = try await ana.lobby.create()
        let joined = try await bo.lobby.join(made.code)
        let black = ana.play(made), white = controller(.online(joined))
        white.start()

        white.play(glinski.move("f5 f6"))
        try await waitFor("Ana to have the move") { black.game.moves.count == 1 }
        black.play(glinski.move("e7 e6"))
        try await waitFor("Bo to have the answer") { white.game.moves.count == 2 }

        let kept = try XCTUnwrap(history.games().first)
        XCTAssertEqual(kept.moves, glinski.moves("f5 f6, e7 e6"), "both players' moves")
        XCTAssertEqual(kept.side, .white)
        XCTAssertEqual(kept.id, "online-\(made.code)")

        white.stop()
        let again = controller(.online(try await bo.lobby.join(made.code)))
        XCTAssertEqual(again.game.moves.count, 2)
        again.stop()
        XCTAssertEqual(history.games(), [kept])
    }

    func testAGameNearbyIsKeptByTheNameTheirDeviceGave() async {
        let air = NearbyAir()
        let matches = [("0000000000000001", "Ada 🇬🇧"), ("0000000000000002", "Bo")].map { token, name in
            NearbyMatch(token: token, name: name, photo: nil, variant: .glinski, link: air.link())
        }
        for match in matches { match.start() }
        await air.settle()

        XCTAssertEqual(
            NearbyMode(match: matches[1]).recordedOpponent, .nearby(.init(name: "Ada 🇬🇧"), isSharePlay: false))
    }

    /// Looking at a game, from a link or from the history itself, keeps nothing.
    func testAGameOnlyLookedAtIsNotKept() throws {
        let mate = try Game(.glinski, trusting: TestGames.whiteMatesInNine)
        let replay = try XCTUnwrap(GameReplay(try XCTUnwrap(SharedGame(mate))) { _ in nil })
        let controller = controller(.replay(replay))
        controller.start()
        controller.show(ply: 3)
        XCTAssertEqual(history.games().count, 0)
    }
}
