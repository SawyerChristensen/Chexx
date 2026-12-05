import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

@MainActor
final class PuzzleSessionTests: XCTestCase {
    private let glinski = Variant.glinski
    private var store: UserDefaults!
    private let suite = "PuzzleSessionTests"

    override func setUp() {
        store = UserDefaults(suiteName: suite)
        store.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        store.removePersistentDomain(forName: suite)
    }

    private func move(_ text: String) -> Move {
        let names = text.split(separator: " ")
        return Move(from: glinski.board.cell(named: names[0])!, to: glinski.board.cell(named: names[1])!)
    }

    /// The rook takes the queen, the king steps aside, the rook steps down: three moves, so the
    /// player makes two and the session one.
    private func rookTakesQueen(day: Int = 0, streakStore: UserDefaults? = nil) throws -> PuzzleSession {
        let start = Game(glinski, from: Position(glinski, white: "Ka1 Rf3", black: "Kl6 Qf9"))
        let puzzle = try XCTUnwrap(DailyPuzzle(
            start: start, solution: [move("f3 f9"), move("l6 l5"), move("f9 f8")], goal: .material))
        return PuzzleSession(puzzle, day: day, pause: .zero, sounds: nil, streakStore: streakStore)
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
        XCTAssertNotNil(PuzzleSession.today(streakStore: nil))
    }

    // MARK: - The streak

    /// Solving puts the day on the streak, and keeps it where the session was told to.
    func testSolvingAddsTheDayToTheStreak() async throws {
        var yesterday = PuzzleStreak()
        yesterday.solve(on: 9)
        store.puzzleStreak = yesterday
        let session = try rookTakesQueen(day: 10, streakStore: store)
        XCTAssertEqual(session.streak.count(on: 10), 1, "yesterday's, still going")

        await session.play(move("f3 f9"))
        XCTAssertEqual(session.streak.count(on: 10), 1, "not until the last move")
        await session.play(move("f9 f8"))
        XCTAssertEqual(session.streak.count(on: 10), 2)
        XCTAssertEqual(store.puzzleStreak.count(on: 10), 2)
    }

    func testShowingTheSolutionEndsTheStreak() async throws {
        var yesterday = PuzzleStreak()
        yesterday.solve(on: 9)
        store.puzzleStreak = yesterday
        let session = try rookTakesQueen(day: 10, streakStore: store)
        await session.reveal()
        XCTAssertEqual(session.streak.count(on: 10), 0)
        XCTAssertEqual(store.puzzleStreak.result(on: 10), .revealed)
    }

    /// Opened again the same day, a puzzle already done is as it was left: it cannot be solved a
    /// second time for a second day on the streak.
    func testAPuzzleAlreadyDoneTodayOpensFinished() async throws {
        let first = try rookTakesQueen(day: 10, streakStore: store)
        await first.play(move("f3 f9"))
        await first.play(move("f9 f8"))

        let again = try rookTakesQueen(day: 10, streakStore: store)
        XCTAssertTrue(again.isSolved)
        XCTAssertFalse(again.canMove)
        XCTAssertEqual(again.game.moves, again.puzzle.solution)
        XCTAssertEqual(again.streak.count(on: 10), 1)

        let tomorrow = try rookTakesQueen(day: 11, streakStore: store)
        XCTAssertTrue(tomorrow.canMove, "a new day, a puzzle to solve")
        XCTAssertEqual(tomorrow.game.position, tomorrow.puzzle.start.position)
    }

    func testAPuzzleShownTodayOpensShown() async throws {
        let first = try rookTakesQueen(day: 10, streakStore: store)
        await first.reveal()

        let again = try rookTakesQueen(day: 10, streakStore: store)
        XCTAssertTrue(again.isOver)
        XCTAssertFalse(again.isSolved, "seen, not solved")
        XCTAssertTrue(again.isRevealed)
    }

    /// Without somewhere to keep it, a session leaves the player's real streak alone.
    func testASessionWithNoStoreKeepsNothing() async throws {
        let session = try rookTakesQueen(day: 10)
        await session.play(move("f3 f9"))
        await session.play(move("f9 f8"))
        XCTAssertEqual(session.streak.count(on: 10), 1)
        XCTAssertNil(store.data(forKey: SettingsKey.puzzleStreak.name))
    }
}
