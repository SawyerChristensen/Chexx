import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// A mode whose opponent plays the moves it is given, in order.
@MainActor
private final class ScriptedMode: GameMode {
    let players: Players
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay
    var replies: [Move]
    /// How long the opponent takes to answer.
    var thinkingTime = Duration.zero
    private(set) var held: [Cell?] = []
    private(set) var stops = 0

    init(players: Players, replies: [Move] = []) {
        self.players = players
        self.replies = replies
    }

    func orientation(in game: Game) -> Side { .white }

    func opponentMove(in game: Game) async -> Move? {
        try? await Task.sleep(for: thinkingTime)
        return replies.isEmpty ? nil : replies.removeFirst()
    }

    func personIsThinking(in game: Game, holding cell: Cell?) { held.append(cell) }

    func stop() { stops += 1 }
}

@MainActor
final class GameControllerTests: XCTestCase {
    private let glinski = Variant.glinski
    private let personAgainstCPU = Players(white: .person, black: .cpu)

    private func controller(
        _ mode: any GameMode, game: Game = Game(.glinski)
    ) -> (GameController, RecordingReaction) {
        let reaction = RecordingReaction()
        return (GameController(game: game, mode: mode, reactions: [reaction]), reaction)
    }

    /// Lets the opponent's task run until `done`, for at most two seconds.
    private func wait(until done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(10)) }
    }

    func testAMoveMadeOnTheBoardIsPlayedAndEveryReactionHearsIt() {
        let (controller, reaction) = controller(PassAndPlayMode())

        controller.play(glinski.move("f5 f6"))

        XCTAssertEqual(controller.game.moves, [glinski.move("f5 f6")])
        XCTAssertEqual(controller.game.sideToMove, .black)
        guard case .moved(let record)? = reaction.events.first else { return XCTFail("no move heard") }
        XCTAssertEqual(record.notation, "f6")
        XCTAssertEqual(reaction.heard.count, 1)
    }

    func testAnIllegalMoveIsIgnored() {
        let (controller, reaction) = controller(PassAndPlayMode())

        controller.play(glinski.move("f5 f8"))

        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertTrue(reaction.events.isEmpty)
    }

    func testEveryEventOfAMoveArrivesInOrder() {
        let (controller, reaction) = controller(PassAndPlayMode())

        for move in TestGames.whiteMatesInNine { controller.play(move) }

        XCTAssertEqual(controller.game.outcome, .checkmate(winner: .white))
        let last = reaction.events.suffix(2)
        guard case .moved = last.first, case .ended(.checkmate(winner: .white)) = last.last else {
            return XCTFail("expected the mating move, then the ending: \(last)")
        }
        // Bxh8+ is the only check before the mate, which is an ending rather than a check.
        let checks = reaction.heard.filter { if case .check = $0.event { true } else { false } }
        XCTAssertEqual(checks.map(\.moves), [13])
    }

    func testTheOpponentAnswersAPersonsMove() async throws {
        let mode = ScriptedMode(players: personAgainstCPU, replies: [glinski.move("f7 f6")])
        let (controller, reaction) = controller(mode)
        controller.start()

        controller.play(glinski.move("f5 f5"))  // not a move: ignored
        controller.play(glinski.move("e4 e5"))
        try await wait { controller.game.moves.count == 2 }

        XCTAssertEqual(controller.game.moves, [glinski.move("e4 e5"), glinski.move("f7 f6")])
        XCTAssertEqual(reaction.heard.map(\.moves), [1, 2])
        XCTAssertFalse(controller.isWaitingForOpponent)
        XCTAssertEqual(controller.movableSides, [.white])
    }

    func testTheOpponentOpensWhenItPlaysWhite() async throws {
        let mode = ScriptedMode(players: Players(white: .cpu, black: .person), replies: [glinski.move("e4 e5")])
        let (controller, _) = controller(mode)

        controller.start()
        XCTAssertTrue(controller.isWaitingForOpponent)
        XCTAssertEqual(controller.movableSides, [], "nothing can be picked up while the CPU thinks")
        try await wait { !controller.game.moves.isEmpty }

        XCTAssertEqual(controller.game.moves, [glinski.move("e4 e5")])
    }

    func testAMoveForTheOpponentsSideIsIgnored() {
        let mode = ScriptedMode(players: Players(white: .cpu, black: .person))
        mode.thinkingTime = .seconds(10)
        let (controller, reaction) = controller(mode)
        controller.start()

        controller.play(glinski.move("e4 e5"))

        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertTrue(reaction.events.isEmpty)
        controller.stop()
    }

    func testLeavingWhileTheOpponentThinksPlaysNothing() async throws {
        let mode = ScriptedMode(players: Players(white: .cpu, black: .person), replies: [glinski.move("e4 e5")])
        mode.thinkingTime = .milliseconds(300)
        let (controller, reaction) = controller(mode)
        controller.start()

        controller.stop()
        try await Task.sleep(for: .milliseconds(500))

        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertTrue(reaction.events.isEmpty)
        XCTAssertFalse(controller.isWaitingForOpponent)
        XCTAssertEqual(mode.stops, 1)
    }

    func testARematchStartsAgainAndTheOpponentOpensAgain() async throws {
        let opening = glinski.move("e4 e5")
        let mode = ScriptedMode(players: Players(white: .cpu, black: .person), replies: [opening, opening])
        let (controller, reaction) = controller(mode)
        controller.start()
        try await wait { controller.game.moves.count == 1 }

        controller.rematch()
        XCTAssertTrue(controller.game.moves.isEmpty)
        try await wait { controller.game.moves.count == 1 }

        XCTAssertEqual(controller.game.moves, [opening])
        XCTAssertEqual(reaction.heard.map(\.moves), [1, 1], "a rematch itself is not an event")
    }

    func testThePieceInHandIsPassedToTheMode() {
        let mode = ScriptedMode(players: personAgainstCPU)
        let (controller, _) = controller(mode)
        controller.start()
        let f5 = glinski.board.cell(named: "f5")

        controller.pickedUp(f5)
        controller.pickedUp(nil)

        XCTAssertEqual(mode.held, [nil, f5, nil], "starting play counts as thinking with nothing in hand")
    }

    func testAFinishedGameAsksNobodyForAMove() throws {
        let mode = ScriptedMode(players: Players(white: .person, black: .cpu), replies: [glinski.move("f7 f6")])
        let mated = try Game(.glinski, replaying: TestGames.whiteMatesInNine)
        let (controller, _) = controller(mode, game: mated)

        controller.start()
        controller.pickedUp(glinski.board.cell(named: "f5"))

        XCTAssertFalse(controller.isWaitingForOpponent)
        XCTAssertEqual(mode.held, [])
    }

    func testTheModeStopsThinkingWhenTheGameEnds() {
        let mode = ScriptedMode(players: Players(white: .person, black: .person))
        let (controller, _) = controller(mode)

        for move in TestGames.whiteMatesInNine { controller.play(move) }

        XCTAssertNotNil(controller.game.outcome)
        XCTAssertEqual(mode.stops, 1, "a CPU pondering the person's mating move would otherwise run on")
    }

    func testPassAndPlayTurnsTheBoardToWhoeverIsToMove() {
        let (controller, _) = controller(PassAndPlayMode())
        XCTAssertEqual(controller.orientation, .white)

        controller.play(glinski.move("f5 f6"))

        XCTAssertEqual(controller.orientation, .black)
        XCTAssertEqual(controller.movableSides, [.white, .black])
    }
}
