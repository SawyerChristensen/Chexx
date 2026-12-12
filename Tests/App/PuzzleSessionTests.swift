import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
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

    /// The miner asks for one answer of every move but the last, which may be any mate: a second
    /// one is just as right.
    func testAnyMateSolvesAMatePuzzle() async throws {
        let start = Game(glinski, from: Position(glinski, white: "Ka1 Rb1", black: "Kf11 Pe10 Pg10 Pe9 Pg9"))
        let puzzle = try XCTUnwrap(DailyPuzzle(start: start, solution: [move("b1 f5")], goal: .mate))
        let session = PuzzleSession(puzzle, pause: .zero, sounds: nil)
        await session.play(move("b1 f1"))
        XCTAssertTrue(session.isSolved)
    }

    /// A mate in two from a CPU game, as the app ships them: the queen checks, the bishop steps
    /// between, the rook mates.
    private func mateInTwo(day: Int = 0, streakStore: UserDefaults? = nil) throws -> PuzzleSession {
        let start = Game(glinski, from: Position(
            glinski, white: "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
            black: "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7"))
        let puzzle = try XCTUnwrap(DailyPuzzle(
            start: start, solution: [move("d5 f9"), move("c4 f10"), move("e1 e10")], goal: .mate))
        XCTAssertEqual(puzzle.solverMoves, 2)
        return PuzzleSession(puzzle, day: day, pause: .zero, sounds: nil, streakStore: streakStore)
    }

    /// A mate in three from a CPU game: the rook is given up to bring the queen in, the king
    /// steps out of its check, and the queen mates.
    private func mateInThree(day: Int = 0, streakStore: UserDefaults? = nil) throws -> PuzzleSession {
        let start = Game(glinski, from: Position(
            glinski, white: "Kg1 Qg3 Rg5 Bd1 Bh3 Nh6 Pb2 Pc2 Pd4 Pe4",
            black: "Kh8 Qf9 Ri8 Be6 Nf8 Pb3 Pc7 Pd6 Ph5 Pi4 Pk4"))
        let solution = ["g5 g9", "f9 g9", "g3 g9", "h8 i6", "g9 h7"].map(move)
        let puzzle = try XCTUnwrap(DailyPuzzle(start: start, solution: solution, goal: .mate))
        XCTAssertEqual(puzzle.solverMoves, 3)
        return PuzzleSession(puzzle, day: day, pause: .zero, sounds: nil, streakStore: streakStore)
    }

    func testAMateInTwoTakesBothMoves() async throws {
        let session = try mateInTwo()
        XCTAssertEqual(session.movesLeft, 2)
        await session.play(move("d5 f9"))
        XCTAssertEqual(session.game.moves, [move("d5 f9"), move("c4 f10")], "the defender blocks the check")
        XCTAssertEqual(session.feedback, .right)
        XCTAssertFalse(session.isOver)
        XCTAssertEqual(session.movesLeft, 1, "a mate in one is left to find")

        await session.play(move("e1 e10"))
        XCTAssertTrue(session.isSolved)
        XCTAssertEqual(session.game.outcome, .checkmate(winner: .white))
        XCTAssertEqual(session.movesLeft, 0)
    }

    /// Another check is not the answer, however good it looks: it is taken back.
    func testACheckThatDoesNotMateInTimeIsWrong() async throws {
        let session = try mateInTwo()
        let other = try XCTUnwrap(session.game.position.legalMoves().first { candidate in
            candidate != self.move("d5 f9") && (try? session.game.playing(candidate).game.lastMove?.isCheck) == true
        })
        await session.play(other)
        XCTAssertEqual(session.feedback, .wrong)
        XCTAssertEqual(session.game.position, session.puzzle.start.position)
    }

    // MARK: - A hint

    /// A hint points to the piece the solution moves next and moves nothing; asked again, it
    /// points again, so the piece wiggles again.
    func testAHintPointsToThePieceToMoveAndMovesNothing() async throws {
        let session = try mateInThree()
        XCTAssertNil(session.hint)

        session.showHint()
        let hint = try XCTUnwrap(session.hint)
        XCTAssertEqual(hint.cell, move("g5 g9").from)
        XCTAssertEqual(session.game.moves, [], "a hint makes no move")
        XCTAssertEqual(session.movesLeft, 3)
        XCTAssertTrue(session.canMove)

        session.showHint()
        XCTAssertEqual(session.hint?.cell, hint.cell)
        XCTAssertNotEqual(session.hint, hint, "a new hint, for the board to wiggle the piece again")
    }

    /// Once a move is made the hint is gone, and the next one points to the next move's piece.
    func testAHintGoesWithTheMoveAndTheNextPointsFurtherOn() async throws {
        let session = try mateInThree()
        session.showHint()
        await session.play(move("g5 g9"))
        XCTAssertNil(session.hint, "the piece has moved")

        session.showHint()
        XCTAssertEqual(session.hint?.cell, move("g3 g9").from)
    }

    /// A hint is not the move: the player who then makes it has solved the puzzle, and the day
    /// counts. Once the puzzle is over there is nothing to point to.
    func testAPuzzleSolvedAfterAHintCounts() async throws {
        let session = try rookTakesQueen(day: 10, streakStore: store)
        session.showHint()
        await session.play(move("f3 f9"))
        session.showHint()
        await session.play(move("f9 f8"))
        XCTAssertTrue(session.isSolved)
        XCTAssertEqual(store.puzzleStreak.result(on: 10), .solved)

        session.showHint()
        XCTAssertNil(session.hint)
    }

    // MARK: - Showing a move

    /// One press makes the solver's move and the reply follows: a mate in three is a mate in two,
    /// still the player's to find.
    func testShowingAMoveLeavesAShorterMateToFind() async throws {
        let session = try mateInThree()
        XCTAssertEqual(session.movesLeft, 3)

        await session.showNextMove()
        XCTAssertEqual(session.game.moves, [move("g5 g9"), move("f9 g9")])
        XCTAssertEqual(session.movesLeft, 2)
        XCTAssertNil(session.feedback, "the move was not the player's to praise")
        XCTAssertTrue(session.canMove, "the rest is the player's to find")
        XCTAssertFalse(session.isRevealed)

        await session.play(move("g3 g2"))
        XCTAssertEqual(session.feedback, .wrong, "a wrong move is still wrong")
        XCTAssertEqual(session.movesLeft, 2)
    }

    /// Asked for every move, the session plays the whole solution, a move and its reply a press.
    func testShowingEveryMovePlaysTheSolutionOut() async throws {
        let session = try mateInThree()
        await session.showNextMove()
        await session.showNextMove()
        XCTAssertEqual(session.game.moves.count, 4)
        XCTAssertEqual(session.movesLeft, 1)
        XCTAssertFalse(session.isOver)

        await session.showNextMove()
        XCTAssertEqual(session.game.moves, session.puzzle.solution)
        XCTAssertEqual(session.game.outcome, .checkmate(winner: .white))
        XCTAssertTrue(session.isOver)
        XCTAssertFalse(session.isSolved, "seen, not solved")

        await session.showNextMove()
        XCTAssertEqual(session.game.moves.count, 5, "nothing is left to show")
    }

    /// A move may be shown after one the player found, as well as before.
    func testAMoveCanBeShownAfterThePlayersOwn() async throws {
        let session = try mateInThree()
        await session.play(move("g5 g9"))
        await session.showNextMove()
        XCTAssertEqual(session.game.moves.count, 4)
        XCTAssertEqual(session.movesLeft, 1)

        await session.play(move("g9 h7"))
        XCTAssertTrue(session.isSolved)
    }

    // MARK: - Taking a move back

    /// The arrow takes back the solver's last move and the reply to it: the board is as it was
    /// before that move, and the mate is as long to find as it was.
    func testUndoTakesBackAShownMoveAndItsReply() async throws {
        let session = try mateInThree()
        XCTAssertFalse(session.canUndo, "nothing has been played")
        XCTAssertFalse(session.hasMoveToTakeBack, "the arrow is not there yet")

        await session.showNextMove()
        XCTAssertTrue(session.canUndo)
        XCTAssertTrue(session.hasMoveToTakeBack)
        session.undo()
        XCTAssertEqual(session.game.position, session.puzzle.start.position)
        XCTAssertEqual(session.played, 0)
        XCTAssertEqual(session.movesLeft, 3)
        XCTAssertTrue(session.canMove, "the move is the player's to make again")
        XCTAssertFalse(session.canUndo)
        XCTAssertFalse(session.hasMoveToTakeBack, "the arrow goes again")

        await session.play(move("g5 g9"))
        XCTAssertEqual(session.game.moves, [move("g5 g9"), move("f9 g9")], "the reply follows again")
    }

    /// One press, one of the solver's moves: two in, the arrow goes back one, then the other.
    func testUndoGoesBackAMoveAPress() async throws {
        let session = try mateInThree()
        await session.showNextMove()
        await session.play(move("g3 g9"))
        XCTAssertEqual(session.game.moves.count, 4)
        XCTAssertEqual(session.feedback, .right)
        session.showHint()
        XCTAssertNotNil(session.hint)

        session.undo()
        XCTAssertEqual(session.game.moves, [move("g5 g9"), move("f9 g9")])
        XCTAssertEqual(session.movesLeft, 2)
        XCTAssertNil(session.feedback, "the last move is no longer on the board to praise")
        XCTAssertNil(session.hint, "a hint is for the board it was given on")

        session.undo()
        XCTAssertTrue(session.game.moves.isEmpty)
        session.undo()
        XCTAssertTrue(session.game.moves.isEmpty, "nothing is left to take back")
    }

    /// A move taken back settles nothing: the player who then makes the last one has solved it.
    func testAPuzzleSolvedAfterAnUndoKeepsTheStreak() async throws {
        let session = try mateInThree(day: 10, streakStore: store)
        await session.showNextMove()
        await session.showNextMove()
        session.undo()
        XCTAssertNil(store.puzzleStreak.result(on: 10))

        await session.play(move("g3 g9"))
        await session.play(move("g9 h7"))
        XCTAssertTrue(session.isSolved)
        XCTAssertEqual(store.puzzleStreak.result(on: 10), .solved)
    }

    /// Over, the arrow takes the last move back to play it again, and playing it again counts for
    /// nothing more: no second day on the streak, nothing earned twice.
    func testAFinishedPuzzleCanBeTakenBackAndPlayedAgain() async throws {
        var streak = PuzzleStreak()
        for day in 5...9 { streak.solve(on: day) }
        store.puzzleStreak = streak
        let achievements = SpyAchievementService()
        let start = Game(glinski, from: Position(glinski, white: "Ka1 Rf3", black: "Kl6 Qf9"))
        let puzzle = try XCTUnwrap(DailyPuzzle(
            start: start, solution: [move("f3 f9"), move("l6 l5"), move("f9 f8")], goal: .material))
        let session = PuzzleSession(
            puzzle, day: 10, pause: .zero, sounds: nil, streakStore: store, achievements: achievements)
        await session.play(move("f3 f9"))
        await session.play(move("f9 f8"))
        XCTAssertTrue(session.isSolved)
        XCTAssertTrue(session.hasMoveToTakeBack, "the arrow stays once it is over")
        XCTAssertTrue(session.canUndo)

        session.undo()
        XCTAssertEqual(session.game.moves, [move("f3 f9"), move("l6 l5")])
        XCTAssertFalse(session.isOver)
        XCTAssertTrue(session.canMove, "the last move is the player's to make again")
        XCTAssertEqual(session.dayResult, .solved, "the day stays as it went")

        await session.play(move("f9 f8"))
        XCTAssertTrue(session.isSolved)
        XCTAssertEqual(session.streak.count(on: 10), 6)
        XCTAssertEqual(store.puzzleStreak.count(on: 10), 6)
        XCTAssertEqual(achievements.unlocked, [.sixthSense], "earned once")
    }

    /// Taken back after it was over and left so, the puzzle opens finished next time, as the day
    /// went.
    func testAPuzzleTakenBackOpensFinishedNextTime() async throws {
        let first = try rookTakesQueen(day: 10, streakStore: store)
        await first.play(move("f3 f9"))
        await first.play(move("f9 f8"))
        first.undo()
        first.undo()
        XCTAssertTrue(first.game.moves.isEmpty)

        let again = try rookTakesQueen(day: 10, streakStore: store)
        XCTAssertTrue(again.isOver)
        XCTAssertTrue(again.isSolved)
        XCTAssertEqual(again.game.moves, again.puzzle.solution)
    }

    /// Solved, then taken back and shown the mate: seen this time, but the day stays solved.
    func testBeingShownTheMateOfASolvedPuzzleKeepsTheDay() async throws {
        let session = try mateInTwo(day: 10, streakStore: store)
        await session.play(move("d5 f9"))
        await session.play(move("e1 e10"))
        session.undo()

        await session.showNextMove()
        XCTAssertTrue(session.isOver)
        XCTAssertTrue(session.isRevealed, "shown, this time")
        XCTAssertFalse(session.isSolved)
        XCTAssertEqual(session.dayResult, .solved)
        XCTAssertEqual(store.puzzleStreak.result(on: 10), .solved)
        XCTAssertEqual(store.puzzleStreak.count(on: 10), 1)
    }

    /// Shown the mate, then taken back to make it: a mate of the player's own, but the day was lost
    /// when it was shown.
    func testMakingTheMateAfterBeingShownItKeepsTheDayLost() async throws {
        let session = try mateInTwo(day: 10, streakStore: store)
        await session.showNextMove()
        await session.showNextMove()
        XCTAssertEqual(session.dayResult, .revealed)
        session.undo()
        XCTAssertFalse(session.isRevealed)

        await session.play(move("e1 e10"))
        XCTAssertTrue(session.isSolved, "this time, the player's own")
        XCTAssertEqual(session.dayResult, .revealed)
        XCTAssertEqual(store.puzzleStreak.count(on: 10), 0)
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
        // Each a mate in two moves or three: nothing that is over in one, and no "win a piece".
        XCTAssertEqual(Set(puzzles.map(\.goal)), [.mate])
        XCTAssertEqual(Set(puzzles.map(\.solverMoves)), [2, 3])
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

    /// The sixth day running earns Sixth Sense, as the puzzle is solved.
    func testSolvingASixthDayInARowEarnsSixthSense() async throws {
        var streak = PuzzleStreak()
        for day in 5...9 { streak.solve(on: day) }
        store.puzzleStreak = streak
        let achievements = SpyAchievementService()
        let start = Game(glinski, from: Position(glinski, white: "Ka1 Rf3", black: "Kl6 Qf9"))
        let puzzle = try XCTUnwrap(DailyPuzzle(
            start: start, solution: [move("f3 f9"), move("l6 l5"), move("f9 f8")], goal: .material))
        let session = PuzzleSession(
            puzzle, day: 10, pause: .zero, sounds: nil, streakStore: store, achievements: achievements)

        await session.play(move("f3 f9"))
        XCTAssertEqual(achievements.unlocked, [], "not until it is solved")
        await session.play(move("f9 f8"))
        XCTAssertEqual(session.streak.count(on: 10), 6)
        XCTAssertEqual(achievements.unlocked, [.sixthSense])
    }

    func testTheStreakReachingTwoDaysAsksForAReview() async throws {
        let reviews = SpyReviewPrompting()
        var asked: [Int] = []
        for day in 1...3 {
            let start = Game(glinski, from: Position(glinski, white: "Ka1 Rf3", black: "Kl6 Qf9"))
            let puzzle = try XCTUnwrap(DailyPuzzle(
                start: start, solution: [move("f3 f9"), move("l6 l5"), move("f9 f8")], goal: .material))
            let session = PuzzleSession(
                puzzle, day: day, pause: .zero, sounds: nil, streakStore: store, reviews: reviews)
            let before = reviews.requests
            await session.play(move("f3 f9"))
            await session.play(move("f9 f8"))
            if reviews.requests > before { asked.append(day) }
        }
        XCTAssertEqual(asked, [2])
    }

    /// Shown a move on the way, the player who makes the last one has solved it: the day counts.
    func testAPuzzleFinishedAfterAShownMoveKeepsTheStreak() async throws {
        var yesterday = PuzzleStreak()
        yesterday.solve(on: 9)
        store.puzzleStreak = yesterday
        let session = try mateInThree(day: 10, streakStore: store)

        await session.showNextMove()
        XCTAssertNil(store.puzzleStreak.result(on: 10), "nothing is settled until the last move")
        XCTAssertEqual(session.streak.count(on: 10), 1, "yesterday's, still going")

        await session.play(move("g3 g9"))
        await session.play(move("g9 h7"))
        XCTAssertTrue(session.isSolved)
        XCTAssertEqual(store.puzzleStreak.result(on: 10), .solved)
        XCTAssertEqual(store.puzzleStreak.count(on: 10), 2)
    }

    /// Shown the last move, the puzzle was seen and not solved, whoever made the moves before it.
    func testBeingShownTheLastMoveEndsTheStreak() async throws {
        var yesterday = PuzzleStreak()
        yesterday.solve(on: 9)
        store.puzzleStreak = yesterday
        let session = try mateInTwo(day: 10, streakStore: store)
        await session.play(move("d5 f9"))
        await session.showNextMove()
        XCTAssertTrue(session.isOver)
        XCTAssertFalse(session.isSolved)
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
        await first.showNextMove()
        await first.showNextMove()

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
