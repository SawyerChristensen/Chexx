import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

@MainActor
final class PuzzleSessionTests: XCTestCase {
    private let glinski = Variant.glinski

    private func move(_ text: String) -> Move {
        let names = text.split(separator: " ")
        return Move(from: glinski.board.cell(named: names[0])!, to: glinski.board.cell(named: names[1])!)
    }

    /// The rook takes the queen, the king steps aside, the rook steps down: three moves, so the
    /// player makes two and the session one.
    private func rookTakesQueen() throws -> PuzzleSession {
        let start = Game(glinski, from: Position(glinski, white: "Ka1 Rf3", black: "Kl6 Qf9"))
        let puzzle = try XCTUnwrap(DailyPuzzle(
            start: start, solution: [move("f3 f9"), move("l6 l5"), move("f9 f8")], goal: .material))
        return PuzzleSession(puzzle, pause: .zero, sounds: nil)
    }

    func testARightMoveStaysAndTheReplyFollows() async throws {
        let session = try rookTakesQueen()
        await session.play(move("f3 f9"))
        XCTAssertEqual(session.game.moves, [move("f3 f9"), move("l6 l5")])
        XCTAssertEqual(session.feedback, .right)
        XCTAssertTrue(session.canMove)
        XCTAssertFalse(session.isOver)
    }

    func testAWrongMoveIsTakenBack() async throws {
        let session = try rookTakesQueen()
        await session.play(move("f3 f4"))
        XCTAssertEqual(session.game.position, session.puzzle.start.position)
        XCTAssertEqual(session.feedback, .wrong)
        XCTAssertEqual(session.played, 0)
        XCTAssertTrue(session.canMove, "the player tries again")
    }

    func testTheLastRightMoveSolvesIt() async throws {
        let session = try rookTakesQueen()
        await session.play(move("f3 f9"))
        await session.play(move("f9 f8"))
        XCTAssertTrue(session.isSolved)
        XCTAssertFalse(session.canMove)

        await session.play(move("a1 a2"))
        XCTAssertEqual(session.game.moves.count, 3, "nothing moves once it is solved")
    }

    /// The miner only keeps mates with one mating move, but a second one is just as right.
    func testAnyMateSolvesAMatePuzzle() async throws {
        let start = Game(glinski, from: Position(glinski, white: "Ka1 Rb1", black: "Kf11 Pe10 Pg10 Pe9 Pg9"))
        let puzzle = try XCTUnwrap(DailyPuzzle(start: start, solution: [move("b1 f5")], goal: .mate))
        let session = PuzzleSession(puzzle, pause: .zero, sounds: nil)
        await session.play(move("b1 f1"))
        XCTAssertTrue(session.isSolved)
    }

    func testShowingTheSolutionPlaysItOut() async throws {
        let session = try rookTakesQueen()
        await session.reveal()
        XCTAssertEqual(session.game.moves, session.puzzle.solution)
        XCTAssertTrue(session.isOver)
        XCTAssertFalse(session.isSolved, "seen, not solved")
    }

    /// Every puzzle in the file can be set: a bad one would be left out and move every later day.
    /// All are Gliński's game, since puzzles in more than one variant were confusing.
    func testTheAppShipsAYearOfGlinskiPuzzlesItCanSet() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "DailyPuzzles", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let records = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [Any])
        XCTAssertGreaterThanOrEqual(records.count, 365)
        let puzzles = try DailyPuzzles.puzzles(from: data)
        XCTAssertEqual(puzzles.count, records.count)
        XCTAssertEqual(Set(puzzles.map(\.variant.id)), [Variant.glinski.id])
        XCTAssertNotNil(PuzzleSession.today())
    }
}
