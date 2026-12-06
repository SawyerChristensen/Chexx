import HexChessCore
import HexChessEngine
import HexChessFormats
import XCTest
@testable import HexChess

/// Taking a move back: one move in pass and play, against the CPU its reply too, and nothing where
/// the opponent is on another device. The game then goes on as if the move had never been made:
/// its saved file follows, and it earns what it would have earned (Sawyer, December 2026).
@MainActor
final class UndoTests: XCTestCase {
    private let glinski = Variant.glinski
    private var saves: SavedGames!

    override func setUpWithError() throws {
        saves = SavedGames(directory: try TestGames.folder())
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: saves.directory)
    }

    private func controller(_ mode: any GameMode) -> (GameController, RecordingReaction) {
        let reaction = RecordingReaction()
        return (GameController(game: Game(.glinski), mode: mode, reactions: [reaction]), reaction)
    }

    /// The CPU, as far as the controller can tell: it answers with `replies`, and has Undo.
    private func cpu(_ players: Players = Players(white: .person, black: .cpu), replies: String) -> ScriptedMode {
        let mode = ScriptedMode(players: players, replies: glinski.moves(replies))
        mode.actions = [.undo]
        return mode
    }

    /// Lets the opponent's task run until `done`, for at most two seconds.
    private func wait(until done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(10)) }
    }

    // MARK: - Pass and play

    func testInPassAndPlayUndoTakesBackOneMove() {
        let (controller, reaction) = controller(PassAndPlayMode())
        XCTAssertFalse(controller.canUndo, "nothing has been played")
        for move in ["f5 f6", "e7 e6"] { controller.play(glinski.move(move)) }

        controller.undo()

        XCTAssertEqual(controller.game.moves, [glinski.move("f5 f6")])
        XCTAssertEqual(controller.game.sideToMove, .black)
        XCTAssertEqual(controller.orientation, .black, "the board turns back to whoever moves again")
        XCTAssertEqual(controller.movableSides, [.white, .black])
        XCTAssertEqual(reaction.takenBack, [1])
        XCTAssertEqual(reaction.heard.count, 2, "taking a move back is no event of the game")

        controller.play(glinski.move("g7 g6"))
        XCTAssertEqual(controller.game.moves, glinski.moves("f5 f6, g7 g6"), "and something else is played")
        controller.undo()
        controller.undo()
        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertFalse(controller.canUndo, "back at the start")
        controller.undo()
        XCTAssertEqual(reaction.takenBack, [1, 1, 0])
    }

    func testUndoPutsLookingBackAway() {
        let (controller, _) = controller(PassAndPlayMode())
        for move in ["f5 f6", "e7 e6", "e4 e5"] { controller.play(glinski.move(move)) }
        controller.show(ply: 0)

        controller.undo()

        XCTAssertEqual(controller.game.moves.count, 2)
        XCTAssertEqual(controller.shownPly, 2, "the board shows the game as it now stands")
    }

    func testAFinishedGameIsNotUndone() {
        let (controller, reaction) = controller(PassAndPlayMode())
        for move in TestGames.whiteMatesInNine { controller.play(move) }

        XCTAssertFalse(controller.canUndo, "its ending has been heard, and its win counted")
        controller.undo()

        XCTAssertEqual(controller.game.outcome, .checkmate(winner: .white))
        XCTAssertEqual(reaction.takenBack, [])
    }

    // MARK: - Against the CPU

    func testAgainstTheCPUUndoTakesBackItsReplyToo() async throws {
        let mode = cpu(replies: "f7 f6, e7 e6")
        let (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("e4 e5"))
        try await wait { controller.game.moves.count == 2 }

        XCTAssertTrue(controller.canUndo)
        controller.undo()

        XCTAssertTrue(controller.game.moves.isEmpty, "the person's move and the CPU's answer to it")
        XCTAssertEqual(controller.movableSides, [.white], "the person is to move again")
        XCTAssertEqual(reaction.takenBack, [0])
        XCTAssertEqual(mode.held.count, 3, "the CPU is told the person is thinking again, about this position")

        controller.play(glinski.move("f5 f6"))
        try await wait { controller.game.moves.count == 2 }
        XCTAssertEqual(controller.game.moves, glinski.moves("f5 f6, e7 e6"), "and the CPU answers the new move")
    }

    func testUndoWhileTheCPUThinksTakesBackThePersonsMoveAndNoReplyComes() async throws {
        let mode = cpu(replies: "f7 f6")
        mode.thinkingTime = .milliseconds(200)
        let (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("e4 e5"))
        XCTAssertTrue(controller.isWaitingForOpponent)

        controller.undo()

        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertFalse(controller.isWaitingForOpponent)
        XCTAssertEqual(controller.movableSides, [.white])
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(controller.game.moves.isEmpty, "what the CPU was thinking of playing is forgotten")
        XCTAssertEqual(reaction.heard.count, 1, "only the person's move was ever an event")
    }

    /// The CPU's opening is not the person's to take back.
    func testThereIsNothingToUndoUntilSomeoneHereHasMoved() async throws {
        let mode = cpu(Players(white: .cpu, black: .person), replies: "e4 e5, f5 f6")
        let (controller, _) = controller(mode)
        controller.start()
        XCTAssertFalse(controller.canUndo, "the CPU is thinking about its first move")
        try await wait { controller.game.moves.count == 1 }
        XCTAssertFalse(controller.canUndo, "only the CPU has moved")
        controller.undo()
        XCTAssertEqual(controller.game.moves.count, 1)

        mode.thinkingTime = .seconds(10)
        controller.play(glinski.move("e7 e6"))
        XCTAssertTrue(controller.canUndo)
        controller.undo()

        XCTAssertEqual(controller.game.moves, [glinski.move("e4 e5")], "the CPU's opening stays")
        XCTAssertEqual(controller.movableSides, [.black])
        controller.stop()
    }

    /// The real CPU, through the menu's own setup: its reply taken back, the file following, and a
    /// reply it was still holding back never played.
    func testTheRealCPUIsUndoneAndItsSavedGameFollows() async throws {
        let suite = "UndoTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(CPULevel.easy.id, forKey: SettingsKey.cpuLevel.name)
        let controller = GameSetup.cpu(resume: false)
            .makeController(services: .disconnected, saves: saves, defaults: defaults)
        controller.start()

        controller.play(glinski.move("e4 e5"))
        try await wait { controller.game.moves.count == 2 }
        XCTAssertEqual(saves.load(.singlePlayer, legacyOpponent: .passAndPlay)?.moves.count, 2)
        controller.undo()
        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertFalse(saves.exists(.singlePlayer), "nothing to resume, as before the first move")

        // Taken back before the CPU's piece has set off (`CPUMode`'s pace).
        controller.play(glinski.move("f5 f6"))
        controller.undo()
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertTrue(controller.game.moves.isEmpty)

        controller.play(glinski.move("e4 e5"))
        try await wait { controller.game.moves.count == 2 }
        XCTAssertEqual(controller.game.moves.count, 2, "the CPU still answers")
        XCTAssertEqual(saves.load(.singlePlayer, legacyOpponent: .passAndPlay)?.moves.count, 2)
        controller.stop()
    }

    // MARK: - Where there is none

    func testAgainstAnotherDeviceThereIsNoUndo() {
        let mode = ScriptedMode(players: Players(white: .person, black: .remote))
        mode.actions = [.resign, .offerDraw]
        mode.thinkingTime = .seconds(10)
        let (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("e4 e5"))

        XCTAssertFalse(controller.canUndo)
        controller.undo()

        XCTAssertEqual(controller.game.moves.count, 1, "a move sent to an opponent stays made")
        XCTAssertEqual(reaction.takenBack, [])
        controller.stop()
    }

    // MARK: - What follows the game

    func testAMoveTakenBackIsTakenBackInTheSavedGame() throws {
        let mode = PassAndPlayMode()
        let reactions = GameReactions.all(for: mode, rulesRevision: 2, services: .disconnected, saves: saves)
            .filter { $0 is SaveReaction }
        let controller = GameController(game: Game(.glinski), mode: mode, reactions: reactions)
        for move in ["f5 f6", "e7 e6"] { controller.play(glinski.move(move)) }

        controller.undo()
        XCTAssertEqual(saves.load(.passAndPlay, legacyOpponent: .passAndPlay)?.moves, [glinski.move("f5 f6")])

        controller.undo()
        XCTAssertFalse(saves.exists(.passAndPlay), "back at the start there is nothing to resume")
    }

    /// A game with a move taken back earns what it would have earned without, and its win is
    /// counted once.
    func testAGameWithAMoveTakenBackEarnsEverythingAsUsual() {
        let achievements = SpyAchievementService()
        let againstCPU = Players(white: .person, black: .cpu)
        // Played from one device, so the test makes both sides' moves; the reaction is told Black
        // is the CPU.
        let controller = GameController(
            game: Game(.glinski), mode: PassAndPlayMode(),
            reactions: [AchievementReaction(players: againstCPU, achievements: achievements)])
        let moves = TestGames.whiteMatesInNine

        for move in moves.prefix(4) { controller.play(move) }
        controller.undo()
        controller.undo()
        for move in moves.dropFirst(2) { controller.play(move) }

        XCTAssertEqual(controller.game.outcome, .checkmate(winner: .white))
        XCTAssertTrue(achievements.unlocked.contains(.hexceptionalWin))
        XCTAssertTrue(achievements.unlocked.contains(.hexMachina))
        XCTAssertEqual(achievements.recordedWins, ["33-34"])
    }
}
