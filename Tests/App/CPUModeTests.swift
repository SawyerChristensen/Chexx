import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats
import XCTest
@testable import HexChess

/// Playing the CPU: the menu's choices reaching the game, giving a game up, and the board staying
/// alive while the CPU thinks.
@MainActor
final class CPUModeTests: XCTestCase {
    private var saves: SavedGames!
    private var defaults: UserDefaults!
    private let suite = "CPUModeTests"

    override func setUpWithError() throws {
        saves = SavedGames(directory: try TestGames.folder())
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: saves.directory)
        defaults.removePersistentDomain(forName: suite)
    }

    private func begin(_ setup: GameSetup) throws -> (GameController, CPUMode) {
        let controller = setup.makeController(services: .disconnected, saves: saves, defaults: defaults)
        return (controller, try XCTUnwrap(controller.mode as? CPUMode))
    }

    private func choose(side: String, level: String) {
        defaults.set(side, forKey: SettingsKey.singlePlayerHumanColor.name)
        defaults.set(level, forKey: SettingsKey.cpuLevel.name)
    }

    /// Lets the controller's tasks run until `done`, for at most two seconds.
    private func wait(until done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(10)) }
    }

    // MARK: - The menu's choices

    func testUntilChosenThePersonPlaysWhiteAgainstMedium() throws {
        let (_, mode) = try begin(.cpu(resume: false))

        XCTAssertEqual(mode.person, .white)
        XCTAssertEqual(mode.level, .medium)
        XCTAssertEqual(mode.players, Players(white: .person, black: .cpu))
    }

    func testANewGameTakesTheSideAndLevelChosenInTheMenu() throws {
        choose(side: "black", level: "extraHard")

        let (controller, mode) = try begin(.cpu(resume: false))

        XCTAssertEqual(mode.level, .extraHard)
        XCTAssertEqual(controller.orientation, .black, "the board faces the person")
        XCTAssertEqual(mode.savedOpponent, .cpu(side: .white, level: "extraHard"))
        controller.stop()
    }

    func testAResumedGameKeepsTheSideAndLevelItBeganWith() throws {
        let moves = Variant.glinski.moves("f5 f6")
        saves.save(SavedGame(variant: Variant.glinski.id, rulesRevision: 2, moves: moves,
                             opponent: .cpu(side: .white, level: "hard"), savedAt: Date()), to: .singlePlayer)
        choose(side: "white", level: "easy")

        let (controller, mode) = try begin(.cpu(resume: true))

        XCTAssertEqual(mode.person, .black)
        XCTAssertEqual(mode.level, .hard)
        XCTAssertEqual(controller.game.moves, moves)
    }

    func testA1xGameKeepsItsSideAndTakesTheChosenLevel() throws {
        // 1.x recorded the CPU's side, but had only the one level.
        let bytes = try HexPgnV1.bytes(for: Variant.glinski.moves("f5 f6"))
        let file = #"{"date":"2026-09-21T14:13:20Z","hexPgn":\#(bytes),"cpuColor":"white"}"#
        try Data(file.utf8).write(to: saves.directory.appendingPathComponent(SaveSlot.singlePlayer.filename))
        choose(side: "white", level: "hard")

        let (controller, mode) = try begin(.cpu(resume: true))

        XCTAssertEqual(mode.person, .black)
        XCTAssertEqual(mode.level, .hard)
        XCTAssertEqual(controller.game.moves.count, 1)
    }

    func testANewGameThrowsAwayTheSavedOne() throws {
        saves.save(SavedGame(variant: Variant.glinski.id, rulesRevision: 2, moves: Variant.glinski.moves("f5 f6"),
                             opponent: .cpu(side: .black, level: "medium"), savedAt: Date()), to: .singlePlayer)

        let (controller, _) = try begin(.cpu(resume: false))

        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertFalse(saves.exists(.singlePlayer))
    }

    // MARK: - Giving the game up

    /// Through the menu's own setup: the flag under the board ends the game as the person's loss,
    /// and its file goes, so the menu offers nothing to resume.
    func testResigningToTheCPUEndsTheGameAndLeavesNothingToResume() async throws {
        choose(side: "white", level: "easy")
        let (controller, mode) = try begin(.cpu(resume: false))
        XCTAssertEqual(mode.actions, [.undo, .resign])
        controller.start()
        controller.play(Variant.glinski.move("e4 e5"))
        try await wait { controller.game.moves.count == 2 }
        XCTAssertTrue(saves.exists(.singlePlayer))
        XCTAssertTrue(controller.canResign)

        controller.resign()
        try await wait { controller.game.outcome != nil }

        XCTAssertEqual(controller.game.outcome, .resignation(winner: .black))
        XCTAssertEqual(controller.game.moves.count, 2, "the moves stay, to look back over")
        XCTAssertEqual(controller.movableSides, [])
        XCTAssertFalse(controller.canResign || controller.canUndo, "a game that is over is neither given up nor undone")
        XCTAssertFalse(saves.exists(.singlePlayer), "a game given up is not offered to resume")
    }

    /// Given up the moment the move is made, before the controller listens for the new position
    /// and while the CPU thinks: the game still ends, the reply is never played, and the loss
    /// earns nothing.
    func testResigningWhileTheCPUThinksEndsTheGameBeforeItsReply() async throws {
        let mode = CPUMode(person: .white, level: .easy, variant: .glinski, pace: .milliseconds(300))
        let reaction = RecordingReaction()
        let achievements = SpyAchievementService()
        let controller = GameController(
            game: Game(.glinski), mode: mode,
            reactions: [reaction, AchievementReaction(players: mode.players, achievements: achievements)])
        controller.start()
        controller.play(Variant.glinski.move("e4 e5"))
        XCTAssertTrue(controller.isWaitingForOpponent)

        controller.resign()
        try await wait { controller.game.outcome != nil }

        XCTAssertEqual(controller.game.outcome, .resignation(winner: .black))
        XCTAssertFalse(controller.isWaitingForOpponent)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(controller.game.moves.count, 1, "what the CPU was thinking of playing is forgotten")
        XCTAssertEqual(reaction.events.last, .ended(.resignation(winner: .black)))
        XCTAssertEqual(reaction.events.count, 2, "the person's move, and the end, once")
        XCTAssertEqual(achievements.unlocked, [])
        XCTAssertEqual(achievements.recordedWins, [])
    }

    /// The resignation ends the game it was made in, and not the rematch after it.
    func testARematchAfterResigningIsANewGame() async throws {
        let mode = CPUMode(person: .white, level: .easy, variant: .glinski, pace: .zero)
        let controller = GameController(game: Game(.glinski), mode: mode, reactions: [])
        controller.start()
        controller.play(Variant.glinski.move("e4 e5"))
        try await wait { controller.game.moves.count == 2 }
        controller.resign()
        try await wait { controller.game.outcome != nil }

        controller.rematch()
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertNil(controller.game.outcome)
        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertEqual(controller.movableSides, [.white])
        controller.play(Variant.glinski.move("f5 f6"))
        try await wait { controller.game.moves.count == 2 }
        XCTAssertEqual(controller.game.moves.count, 2, "the CPU plays on")
        XCTAssertNil(controller.game.outcome)

        controller.resign()
        try await wait { controller.game.outcome != nil }
        XCTAssertEqual(controller.game.outcome, .resignation(winner: .black), "and can be given up in its turn")
    }

    /// A move taken back does not take the flag with it.
    func testAGameWithAMoveTakenBackCanStillBeGivenUp() async throws {
        let mode = CPUMode(person: .black, level: .easy, variant: .glinski, pace: .zero)
        let controller = GameController(game: Game(.glinski), mode: mode, reactions: [])
        controller.start()
        try await wait { controller.game.moves.count == 1 }
        controller.play(Variant.glinski.move("e7 e6"))
        try await wait { controller.game.moves.count == 3 }
        controller.undo()
        XCTAssertEqual(controller.game.moves.count, 1)

        controller.resign()
        try await wait { controller.game.outcome != nil }

        XCTAssertEqual(controller.game.outcome, .resignation(winner: .white), "the CPU, playing White, wins")
        XCTAssertEqual(controller.game.moves.count, 1)
    }

    // MARK: - Off the main thread

    /// A search on the main thread plays the very same move, so nothing but the clock can tell:
    /// the board would freeze for as long as the CPU thought.
    func testTheMainThreadKeepsRunningWhileTheCPUThinks() async throws {
        // Out of the opening book, where Extra Hard thinks for its full two seconds.
        let game = try Game(.glinski, replaying: Array(TestGames.whiteMatesInNine.prefix(8)))
        let mode = CPUMode(person: .black, level: .extraHard, variant: .glinski, pace: .zero)
        let heartbeat = Heartbeat()

        let started = ContinuousClock.now
        let move = await mode.opponentMove(in: game)
        let thinking = ContinuousClock.now - started
        heartbeat.stop()

        XCTAssertNotNil(move)
        XCTAssertGreaterThan(thinking, .milliseconds(500), "too quick to tell")
        XCTAssertLessThan(heartbeat.longestGap, .milliseconds(250), "the main thread stopped while the CPU thought")
    }

    func testTheCPUWaitsForThePersonsPieceToLand() async throws {
        let mode = CPUMode(person: .black, level: .easy, variant: .glinski, pace: .milliseconds(400))
        let started = ContinuousClock.now

        let move = await mode.opponentMove(in: Game(.glinski))  // from the book: no thinking

        XCTAssertNotNil(move)
        XCTAssertGreaterThanOrEqual(ContinuousClock.now - started, .milliseconds(400))
    }
}

/// Ticks on the main actor every 10 ms, and keeps the longest wait between two ticks.
@MainActor
private final class Heartbeat {
    private(set) var longestGap = Duration.zero
    private var task: Task<Void, Never>?

    init() {
        task = Task { [weak self] in
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(10))
                let now = ContinuousClock.now
                guard let self else { return }
                longestGap = max(longestGap, now - last)
                last = now
            }
        }
    }

    func stop() {
        task?.cancel()
    }
}
