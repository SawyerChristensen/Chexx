import HexChessCore
import HexChessEngine
import HexChessFormats
import XCTest
@testable import HexChess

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

    // MARK: - Ended by the players

    /// The mode says when the players have ended the game; the controller ends it then, tells
    /// every reaction, and takes no more moves.
    func testAGameItsPlayersEndIsOverForTheBoardAndEveryReaction() async throws {
        let mode = ScriptedMode(players: Players(white: .person, black: .remote))
        mode.thinkingTime = .seconds(10)
        let (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("f5 f6"))
        XCTAssertTrue(controller.isWaitingForOpponent)

        mode.end = (.resignation(winner: .white), after: 1)
        try await wait { controller.game.outcome != nil }

        XCTAssertEqual(controller.game.outcome, .resignation(winner: .white))
        XCTAssertEqual(controller.game.moves.count, 1)
        guard case .ended(.resignation(winner: .white))? = reaction.events.last else {
            return XCTFail("\(reaction.events)")
        }
        XCTAssertEqual(reaction.heard.map(\.moves), [1, 1], "the move, then the end")
        XCTAssertFalse(controller.isWaitingForOpponent, "nobody is asked for a move in a game that is over")
        XCTAssertEqual(controller.movableSides, [])
        XCTAssertEqual(mode.stops, 1)
        controller.play(glinski.move("e7 e6"))
        XCTAssertEqual(controller.game.moves.count, 1)
    }

    /// An end that comes with a move the board has not shown yet waits for that move.
    func testThePlayersEndWaitsForTheMovesMadeBeforeIt() async throws {
        let mode = ScriptedMode(players: personAgainstCPU, replies: [glinski.move("e7 e6")])
        mode.thinkingTime = .milliseconds(100)
        let (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("f5 f6"))

        mode.end = (.agreement, after: 2)
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertNil(controller.game.outcome, "the reply is still on its way")
        try await wait { controller.game.outcome != nil }

        XCTAssertEqual(controller.game.outcome, .agreement)
        XCTAssertEqual(reaction.heard.map(\.moves), [1, 2, 2])
    }

    func testLookingBackIsPutAwayWhenThePlayersEndTheGame() async throws {
        let mode = ScriptedMode(players: Players(white: .person, black: .person))
        let (controller, _) = controller(mode)
        controller.start()
        for move in ["f5 f6", "e7 e6"] { controller.play(glinski.move(move)) }
        controller.show(ply: 0)

        mode.end = (.agreement, after: 2)
        try await wait { controller.game.outcome != nil }

        XCTAssertEqual(controller.shownPly, 2)
        controller.step(by: -1)
        XCTAssertEqual(controller.shownPly, 1, "a finished game can still be looked back through")
    }

    /// The buttons under the board ask the controller, which asks the mode only while the game
    /// goes on and the mode allows it.
    func testResigningAndOfferingADrawGoToTheModeOnlyWhenItAllows() async throws {
        let mode = ScriptedMode(players: Players(white: .person, black: .remote))
        mode.thinkingTime = .seconds(10)
        let (controller, _) = controller(mode)
        controller.start()

        controller.resign()
        controller.offerDraw()
        controller.answerDraw(accepting: true)
        XCTAssertEqual([mode.resignations, mode.offers, mode.answers.count], [0, 0, 0], "not allowed yet")

        mode.canResign = true
        mode.canOfferDraw = true
        XCTAssertTrue(controller.canResign && controller.canOfferDraw)
        controller.offerDraw()
        controller.resign()
        XCTAssertEqual([mode.resignations, mode.offers], [1, 1])

        mode.drawOffer = .ours
        controller.answerDraw(accepting: true)
        XCTAssertEqual(mode.answers, [], "one's own offer is not one's to answer")
        mode.drawOffer = .theirs
        XCTAssertEqual(controller.drawOffer, .theirs)
        controller.answerDraw(accepting: false)
        XCTAssertEqual(mode.answers, [false])

        mode.end = (.resignation(winner: .black), after: 0)
        try await wait { controller.game.outcome != nil }
        XCTAssertFalse(controller.canResign || controller.canOfferDraw, "nothing is left to give up")
        XCTAssertNil(controller.drawOffer)
        controller.resign()
        XCTAssertEqual(mode.resignations, 1)
    }

    /// Which buttons a game shows is its mode's to say. Where everyone is on this device, or is
    /// the CPU, a move can be taken back (`UndoTests`). The CPU can be resigned to as well
    /// (`CPUModeTests`); in pass and play there is nobody to resign to.
    func testAGameOnOneDeviceOffersUndoAndAgainstTheCPUResigning() {
        XCTAssertEqual(PassAndPlayMode().actions, [.undo])
        XCTAssertEqual(CPUMode(person: .white, level: .easy, variant: .glinski).actions, [.undo, .resign])
    }

    // MARK: - Looking back

    func testSteppingBackShowsEarlierPositionsAndLeavesTheGameAlone() {
        let (controller, reaction) = controller(PassAndPlayMode())
        for move in ["f5 f6", "e7 e6", "e4 e5"] { controller.play(glinski.move(move)) }
        let heard = reaction.heard.count

        controller.step(by: -1)
        XCTAssertEqual(controller.shownPly, 2)
        XCTAssertEqual(controller.shownGame.moves.count, 2)
        XCTAssertEqual(controller.game.moves.count, 3, "the game itself is as it was")
        XCTAssertTrue(controller.movableSides.isEmpty, "nothing moves on an earlier position")

        controller.show(ply: 0)
        XCTAssertEqual(controller.shownGame.position, Game(.glinski).position)
        controller.step(by: -1)
        XCTAssertEqual(controller.shownPly, 0, "there is nothing before the start")

        controller.show(ply: 99)
        XCTAssertEqual(controller.shownPly, 3)
        XCTAssertEqual(controller.shownGame.position, controller.game.position)
        XCTAssertFalse(controller.movableSides.isEmpty, "back at the newest move, the game goes on")
        XCTAssertEqual(reaction.heard.count, heard, "looking back is no event of the game")
    }

    func testAMoveArrivingWhileLookingBackShowsTheGameAsItStands() async throws {
        let mode = ScriptedMode(players: personAgainstCPU, replies: [glinski.move("e7 e6")])
        mode.thinkingTime = .milliseconds(50)
        let (controller, _) = controller(mode)

        controller.play(glinski.move("f5 f6"))
        controller.show(ply: 0)
        XCTAssertEqual(controller.shownPly, 0)
        try await wait { controller.game.moves.count == 2 }

        XCTAssertEqual(controller.game.moves.count, 2)
        XCTAssertEqual(controller.shownPly, 2)
    }
}
