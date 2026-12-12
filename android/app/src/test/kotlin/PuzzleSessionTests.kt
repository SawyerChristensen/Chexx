package com.owlorchard.hexchess

import kotlin.time.Duration
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class PuzzleSessionTests {
  private val glinski = Variant.glinski

  /// ANDROID: a streak kept in memory, where the Swift's tests keep it in a `UserDefaults` suite
  /// of their own (`PuzzleStreakStore`). The spies are `GameTestDoubles`'s, as in the Swift.
  private class MemoryStore : PuzzleStreakStore {
    var written = 0
    override var puzzleStreak = PuzzleStreak()
      set(value) {
        field = value
        written += 1
      }
  }

  private lateinit var store: MemoryStore

  @Before
  fun setUp() {
    store = MemoryStore()
  }

  private fun move(text: String): Move {
    val names = text.split(" ")
    return Move(from = glinski.board.cell(named = names[0])!!, to = glinski.board.cell(named = names[1])!!)
  }

  private fun puzzle(white: String, black: String, solution: List<String>, goal: DailyPuzzle.Goal): DailyPuzzle {
    val start = Game(glinski, from = Position(glinski, white = white, black = black))
    return DailyPuzzle(start = start, solution = solution.map(::move), goal = goal)!!
  }

  /// The rook takes the queen, the king steps aside, the rook steps down: three moves, so the
  /// player makes two and the session one.
  private fun rookTakesQueenPuzzle() =
    puzzle(white = "Ka1 Rf3", black = "Kl6 Qf9", solution = listOf("f3 f9", "l6 l5", "f9 f8"), goal = DailyPuzzle.Goal.material)

  private fun rookTakesQueen(day: Int = 0, streakStore: PuzzleStreakStore? = null) =
    PuzzleSession(rookTakesQueenPuzzle(), day = day, pause = Duration.ZERO, sounds = null, streakStore = streakStore)

  @Test
  fun testARightMoveStaysAndTheReplyFollows() = runBlocking<Unit> {
    val session = rookTakesQueen()
    session.play(move("f3 f9"))
    assertEquals(listOf(move("f3 f9"), move("l6 l5")), session.game.moves)
    assertEquals(PuzzleSession.Feedback.right, session.feedback)
    assertTrue(session.canMove)
    assertFalse(session.isOver)
  }

  @Test
  fun testAWrongMoveIsTakenBack() = runBlocking<Unit> {
    val session = rookTakesQueen()
    session.play(move("f3 f4"))
    assertEquals(session.puzzle.start.position, session.game.position)
    assertEquals(PuzzleSession.Feedback.wrong, session.feedback)
    assertEquals(0, session.played)
    assertTrue("the player tries again", session.canMove)
  }

  @Test
  fun testTheLastRightMoveSolvesIt() = runBlocking<Unit> {
    val session = rookTakesQueen()
    session.play(move("f3 f9"))
    session.play(move("f9 f8"))
    assertTrue(session.isSolved)
    assertFalse(session.canMove)

    session.play(move("a1 a2"))
    assertEquals("nothing moves once it is solved", 3, session.game.moves.size)
  }

  /// The miner asks for one answer of every move but the last, which may be any mate: a second
  /// one is just as right.
  @Test
  fun testAnyMateSolvesAMatePuzzle() = runBlocking<Unit> {
    val puzzle = puzzle(white = "Ka1 Rb1", black = "Kf11 Pe10 Pg10 Pe9 Pg9", solution = listOf("b1 f5"), goal = DailyPuzzle.Goal.mate)
    val session = PuzzleSession(puzzle, pause = Duration.ZERO, sounds = null)
    session.play(move("b1 f1"))
    assertTrue(session.isSolved)
  }

  /// A mate in two from a CPU game, as the app ships them: the queen checks, the bishop steps
  /// between, the rook mates.
  private fun mateInTwo(day: Int = 0, streakStore: PuzzleStreakStore? = null): PuzzleSession {
    val puzzle = puzzle(
      white = "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
      black = "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7",
      solution = listOf("d5 f9", "c4 f10", "e1 e10"), goal = DailyPuzzle.Goal.mate,
    )
    assertEquals(2, puzzle.solverMoves)
    return PuzzleSession(puzzle, day = day, pause = Duration.ZERO, sounds = null, streakStore = streakStore)
  }

  /// A mate in three from a CPU game: the rook is given up to bring the queen in, the king
  /// steps out of its check, and the queen mates.
  private fun mateInThree(day: Int = 0, streakStore: PuzzleStreakStore? = null): PuzzleSession {
    val puzzle = puzzle(
      white = "Kg1 Qg3 Rg5 Bd1 Bh3 Nh6 Pb2 Pc2 Pd4 Pe4",
      black = "Kh8 Qf9 Ri8 Be6 Nf8 Pb3 Pc7 Pd6 Ph5 Pi4 Pk4",
      solution = listOf("g5 g9", "f9 g9", "g3 g9", "h8 i6", "g9 h7"), goal = DailyPuzzle.Goal.mate,
    )
    assertEquals(3, puzzle.solverMoves)
    return PuzzleSession(puzzle, day = day, pause = Duration.ZERO, sounds = null, streakStore = streakStore)
  }

  @Test
  fun testAMateInTwoTakesBothMoves() = runBlocking<Unit> {
    val session = mateInTwo()
    assertEquals(2, session.movesLeft)
    session.play(move("d5 f9"))
    assertEquals("the defender blocks the check", listOf(move("d5 f9"), move("c4 f10")), session.game.moves)
    assertEquals(PuzzleSession.Feedback.right, session.feedback)
    assertFalse(session.isOver)
    assertEquals("a mate in one is left to find", 1, session.movesLeft)

    session.play(move("e1 e10"))
    assertTrue(session.isSolved)
    assertEquals(Outcome.checkmate(winner = Side.white), session.game.outcome)
    assertEquals(0, session.movesLeft)
  }

  /// Another check is not the answer, however good it looks: it is taken back.
  @Test
  fun testACheckThatDoesNotMateInTimeIsWrong() = runBlocking<Unit> {
    val session = mateInTwo()
    val other = session.game.position.legalMoves().first { candidate ->
      candidate != move("d5 f9") && runCatching { session.game.playing(candidate).game.lastMove?.isCheck }.getOrNull() == true
    }
    session.play(other)
    assertEquals(PuzzleSession.Feedback.wrong, session.feedback)
    assertEquals(session.puzzle.start.position, session.game.position)
  }

  // MARK: - A hint

  /// A hint points to the piece the solution moves next and moves nothing; asked again, it
  /// points again, so the piece wiggles again.
  @Test
  fun testAHintPointsToThePieceToMoveAndMovesNothing() {
    val session = mateInThree()
    assertNull(session.hint)

    session.showHint()
    val hint = session.hint!!
    assertEquals(move("g5 g9").from, hint.cell)
    assertEquals("a hint makes no move", emptyList<Move>(), session.game.moves)
    assertEquals(3, session.movesLeft)
    assertTrue(session.canMove)

    session.showHint()
    assertEquals(hint.cell, session.hint?.cell)
    assertNotEquals("a new hint, for the board to wiggle the piece again", hint, session.hint)
  }

  /// Once a move is made the hint is gone, and the next one points to the next move's piece.
  @Test
  fun testAHintGoesWithTheMoveAndTheNextPointsFurtherOn() = runBlocking<Unit> {
    val session = mateInThree()
    session.showHint()
    session.play(move("g5 g9"))
    assertNull("the piece has moved", session.hint)

    session.showHint()
    assertEquals(move("g3 g9").from, session.hint?.cell)
  }

  /// A hint is not the move: the player who then makes it has solved the puzzle, and the day
  /// counts. Once the puzzle is over there is nothing to point to.
  @Test
  fun testAPuzzleSolvedAfterAHintCounts() = runBlocking<Unit> {
    val session = rookTakesQueen(day = 10, streakStore = store)
    session.showHint()
    session.play(move("f3 f9"))
    session.showHint()
    session.play(move("f9 f8"))
    assertTrue(session.isSolved)
    assertEquals(PuzzleStreak.Result.solved, store.puzzleStreak.result(on = 10))

    session.showHint()
    assertNull(session.hint)
  }

  // MARK: - Showing a move

  /// One press makes the solver's move and the reply follows: a mate in three is a mate in two,
  /// still the player's to find.
  @Test
  fun testShowingAMoveLeavesAShorterMateToFind() = runBlocking<Unit> {
    val session = mateInThree()
    assertEquals(3, session.movesLeft)

    session.showNextMove()
    assertEquals(listOf(move("g5 g9"), move("f9 g9")), session.game.moves)
    assertEquals(2, session.movesLeft)
    assertNull("the move was not the player's to praise", session.feedback)
    assertTrue("the rest is the player's to find", session.canMove)
    assertFalse(session.isRevealed)

    session.play(move("g3 g2"))
    assertEquals("a wrong move is still wrong", PuzzleSession.Feedback.wrong, session.feedback)
    assertEquals(2, session.movesLeft)
  }

  /// Asked for every move, the session plays the whole solution, a move and its reply a press.
  @Test
  fun testShowingEveryMovePlaysTheSolutionOut() = runBlocking<Unit> {
    val session = mateInThree()
    session.showNextMove()
    session.showNextMove()
    assertEquals(4, session.game.moves.size)
    assertEquals(1, session.movesLeft)
    assertFalse(session.isOver)

    session.showNextMove()
    assertEquals(session.puzzle.solution, session.game.moves)
    assertEquals(Outcome.checkmate(winner = Side.white), session.game.outcome)
    assertTrue(session.isOver)
    assertFalse("seen, not solved", session.isSolved)

    session.showNextMove()
    assertEquals("nothing is left to show", 5, session.game.moves.size)
  }

  /// A move may be shown after one the player found, as well as before.
  @Test
  fun testAMoveCanBeShownAfterThePlayersOwn() = runBlocking<Unit> {
    val session = mateInThree()
    session.play(move("g5 g9"))
    session.showNextMove()
    assertEquals(4, session.game.moves.size)
    assertEquals(1, session.movesLeft)

    session.play(move("g9 h7"))
    assertTrue(session.isSolved)
  }

  /// Every puzzle in the file can be set: a bad one would be left out and move every later day.
  /// All are Gliński's game, since puzzles in more than one variant were confusing.
  ///
  /// ANDROID: the file is the iOS project's own, read where it is; the app's copy is an asset
  /// the build makes of it, which only a phone can open.
  @Test
  fun testTheAppShipsAYearOfGlinskiPuzzlesItCanSet() {
    val data = PuzzleRemindersTests.shippedFile().readBytes()
    val records = Json.parseToJsonElement(data.decodeToString()).jsonArray
    assertTrue(records.size >= 365)
    val puzzles = PuzzleSession.shipped(data = data)
    assertEquals(records.size, puzzles.size)
    assertEquals(setOf(Variant.glinski.id), puzzles.map { it.variant.id }.toSet())
    // Each a mate in two moves or three: nothing that is over in one, and no "win a piece".
    assertEquals(setOf(DailyPuzzle.Goal.mate), puzzles.map { it.goal }.toSet())
    assertEquals(setOf(2, 3), puzzles.map { it.solverMoves }.toSet())
    assertNotNull(PuzzleSession.today(puzzles = puzzles, streakStore = null))
  }

  // MARK: - The streak

  /// Solving puts the day on the streak, and keeps it where the session was told to.
  @Test
  fun testSolvingAddsTheDayToTheStreak() = runBlocking<Unit> {
    store.puzzleStreak = PuzzleStreak().solve(on = 9)
    val session = rookTakesQueen(day = 10, streakStore = store)
    assertEquals("yesterday's, still going", 1, session.streak.count(on = 10))

    session.play(move("f3 f9"))
    assertEquals("not until the last move", 1, session.streak.count(on = 10))
    session.play(move("f9 f8"))
    assertEquals(2, session.streak.count(on = 10))
    assertEquals(2, store.puzzleStreak.count(on = 10))
  }

  /// The sixth day running earns Sixth Sense, as the puzzle is solved.
  @Test
  fun testSolvingASixthDayInARowEarnsSixthSense() = runBlocking<Unit> {
    var streak = PuzzleStreak()
    for (day in 5..9) streak = streak.solve(on = day)
    store.puzzleStreak = streak
    val achievements = SpyAchievementService()
    val session = PuzzleSession(
      rookTakesQueenPuzzle(), day = 10, pause = Duration.ZERO, sounds = null, streakStore = store, achievements = achievements,
    )

    session.play(move("f3 f9"))
    assertEquals("not until it is solved", emptyList<AchievementID>(), achievements.unlocked)
    session.play(move("f9 f8"))
    assertEquals(6, session.streak.count(on = 10))
    assertEquals(listOf(AchievementID.sixthSense), achievements.unlocked)
  }

  @Test
  fun testTheStreakReachingTwoDaysAsksForAReview() = runBlocking<Unit> {
    val reviews = SpyReviewPrompting()
    val asked = mutableListOf<Int>()
    for (day in 1..3) {
      val session = PuzzleSession(
        rookTakesQueenPuzzle(), day = day, pause = Duration.ZERO, sounds = null, streakStore = store, reviews = reviews,
      )
      val before = reviews.requests
      session.play(move("f3 f9"))
      session.play(move("f9 f8"))
      if (reviews.requests > before) asked.add(day)
    }
    assertEquals(listOf(2), asked)
  }

  /// Shown a move on the way, the player who makes the last one has solved it: the day counts.
  @Test
  fun testAPuzzleFinishedAfterAShownMoveKeepsTheStreak() = runBlocking<Unit> {
    store.puzzleStreak = PuzzleStreak().solve(on = 9)
    val session = mateInThree(day = 10, streakStore = store)

    session.showNextMove()
    assertNull("nothing is settled until the last move", store.puzzleStreak.result(on = 10))
    assertEquals("yesterday's, still going", 1, session.streak.count(on = 10))

    session.play(move("g3 g9"))
    session.play(move("g9 h7"))
    assertTrue(session.isSolved)
    assertEquals(PuzzleStreak.Result.solved, store.puzzleStreak.result(on = 10))
    assertEquals(2, store.puzzleStreak.count(on = 10))
  }

  /// Shown the last move, the puzzle was seen and not solved, whoever made the moves before it.
  @Test
  fun testBeingShownTheLastMoveEndsTheStreak() = runBlocking<Unit> {
    store.puzzleStreak = PuzzleStreak().solve(on = 9)
    val session = mateInTwo(day = 10, streakStore = store)
    session.play(move("d5 f9"))
    session.showNextMove()
    assertTrue(session.isOver)
    assertFalse(session.isSolved)
    assertEquals(0, session.streak.count(on = 10))
    assertEquals(PuzzleStreak.Result.revealed, store.puzzleStreak.result(on = 10))
  }

  /// Opened again the same day, a puzzle already done is as it was left: it cannot be solved a
  /// second time for a second day on the streak.
  @Test
  fun testAPuzzleAlreadyDoneTodayOpensFinished() = runBlocking<Unit> {
    val first = rookTakesQueen(day = 10, streakStore = store)
    first.play(move("f3 f9"))
    first.play(move("f9 f8"))

    val again = rookTakesQueen(day = 10, streakStore = store)
    assertTrue(again.isSolved)
    assertFalse(again.canMove)
    assertEquals(again.puzzle.solution, again.game.moves)
    assertEquals(1, again.streak.count(on = 10))

    val tomorrow = rookTakesQueen(day = 11, streakStore = store)
    assertTrue("a new day, a puzzle to solve", tomorrow.canMove)
    assertEquals(tomorrow.puzzle.start.position, tomorrow.game.position)
  }

  @Test
  fun testAPuzzleShownTodayOpensShown() = runBlocking<Unit> {
    val first = rookTakesQueen(day = 10, streakStore = store)
    first.showNextMove()
    first.showNextMove()

    val again = rookTakesQueen(day = 10, streakStore = store)
    assertTrue(again.isOver)
    assertFalse("seen, not solved", again.isSolved)
    assertTrue(again.isRevealed)
  }

  /// Without somewhere to keep it, a session leaves the player's real streak alone.
  @Test
  fun testASessionWithNoStoreKeepsNothing() = runBlocking<Unit> {
    val session = rookTakesQueen(day = 10)
    session.play(move("f3 f9"))
    session.play(move("f9 f8"))
    assertEquals(1, session.streak.count(on = 10))
    assertEquals(0, store.written)
  }
}
