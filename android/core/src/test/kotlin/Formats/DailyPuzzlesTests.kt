package com.owlorchard.hexchess

import com.owlorchard.hexchess.FormatsFixtures.move
import java.io.File
import java.time.Instant
import java.time.ZonedDateTime
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class DailyPuzzlesTests {
  /// As `hexchess puzzles` writes one, including the fields the app does not read.
  fun record(
    white: String = "Ka1 Rf3", black: String = "Kl6 Qf9", side: String = "white", goal: String = "material",
    moves: List<String> = listOf("f3-f9"), variant: String = "glinski",
  ): String = """
    {"variant": "$variant", "position": {"white": "$white", "black": "$black"},
     "sideToMove": "$side", "goal": "$goal", "mateIn": 2, "solution": ["Rxf9"],
     "solutionMoves": [${moves.joinToString(", ") { "\"$it\"" }}],
     "difficulty": {"choices": 60, "tries": 4, "defences": 2, "keyChecks": true,
                    "keyTakes": 0, "keyPiece": "Q", "keyIsOffered": false, "quietMoves": 0,
                    "sacrifices": 0, "lead": -2, "defenderMaterial": 30},
     "source": {"seed": 1, "game": 0, "ply": 47, "slip": "g10-f11", "white": "extraHard",
                "black": "extraHard"}}
    """

  /// A mate in two from a CPU game: the queen checks, the bishop steps between, the rook mates.
  fun mateInTwo(moves: List<String> = listOf("d5-f9", "c4-f10", "e1-e10")): String = record(
    white = "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
    black = "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7", goal = "mate", moves = moves)

  fun puzzles(vararg records: String): List<DailyPuzzle> =
    DailyPuzzles.puzzles(from = "[${records.joinToString(",")}]".toByteArray())

  @Test fun readsWhatTheMinerWrites() {
    val puzzle = puzzles(record()).first()
    assertEquals(Variant.ID(rawValue = "glinski"), puzzle.variant.id)
    assertEquals(Side.white, puzzle.solver)
    assertEquals(DailyPuzzle.Goal.material, puzzle.goal)
    assertEquals(listOf(Variant.glinski.move("f3 f9")), puzzle.solution)
    assertEquals(Position(Variant.glinski, white = "Ka1 Rf3", black = "Kl6 Qf9"), puzzle.start.position)
  }

  @Test fun readsAMate() {
    val puzzle = puzzles(mateInTwo()).first()
    assertEquals(DailyPuzzle.Goal.mate, puzzle.goal)
    assertEquals(2, puzzle.solverMoves)
    assertEquals("the defender's reply between the solver's two moves", 3, puzzle.solution.size)

    val inOne = record(white = "Ka1 Rb1 Pc1", black = "Kf11 Pe10 Pg10 Pe9 Pg9", goal = "mate", moves = listOf("b1-f5"))
    assertEquals(1, puzzles(inOne).firstOrNull()?.solverMoves)
  }

  /// A "mate" that does not end in checkmate is not one.
  @Test fun leavesOutAMateThatDoesNotMate() {
    assertTrue(puzzles(record(goal = "mate")).isEmpty())
    assertTrue("a check, and the line stops", puzzles(mateInTwo(moves = listOf("d5-f9"))).isEmpty())
    assertTrue("the rook stops short", puzzles(mateInTwo(moves = listOf("d5-f9", "c4-f10", "e1-e9"))).isEmpty())
  }

  /// Any of these would stop the app if it were set up.
  @Test fun leavesOutPiecesItCannotSetUp() {
    val cases = listOf(
      "Ka1 Rz3" to "Kl6 Qf9", "Ka1 Xf3" to "Kl6 Qf9", "Rf3" to "Kl6 Qf9", "Ka1 Kb1 Rf3" to "Kl6 Qf9",
    )
    for ((white, black) in cases) {
      assertEquals(white, 1, puzzles(record(white = white, black = black), record()).size)
    }
  }

  @Test fun leavesOutSolutionsThatAreNotLegal() {
    assertTrue(puzzles(record(moves = listOf("f3-f10"))).isEmpty())
    assertTrue("ends on the defender's move", puzzles(record(moves = listOf("f3-f9", "l6-l5"))).isEmpty())
    assertTrue("the wrong side moves", puzzles(record(side = "black")).isEmpty())
    assertTrue(puzzles(record(variant = "chess")).isEmpty())
  }

  @Test fun refusesAFileThatIsNotPuzzles() {
    assertEquals(
      FormatError.notAPuzzleFile, assertThrows(FormatError::class.java) { DailyPuzzles.puzzles(from = "{}".toByteArray()) })
  }

  @Test fun setsTheNextPuzzleEachDayAndGoesRound() {
    val zone = TimeZone.getTimeZone("Europe/Amsterdam")
    fun index(year: Int, month: Int, day: Int, hour: Int = 12, count: Int = 365): Int {
      val date = ZonedDateTime.of(year, month, day, hour, 0, 0, 0, zone.toZoneId()).toEpochSecond().toDouble()
      return DailyPuzzles.index(`for` = date, `in` = zone, count = count)
    }
    assertEquals(0, index(2026, 1, 1))
    assertEquals(1, index(2026, 1, 2))
    assertEquals(364, index(2026, 12, 31))
    assertEquals(0, index(2027, 1, 1))
    // Late at night and early in the morning of one day are the same day, across a clock change.
    assertEquals(index(2026, 3, 29, hour = 23), index(2026, 3, 29, hour = 0))
    assertEquals(index(2026, 3, 29) + 1, index(2026, 3, 30))
    assertEquals(0, index(2026, 1, 3, count = 2))
    assertEquals(6, index(2025, 12, 31, count = 7))
  }

  /// Days count from 1 January 2026 by the Gregorian calendar, whatever calendar the phone shows.
  @Test fun todayIsDay336() {
    val date = Instant.parse("2026-12-03T12:00:00Z").epochSecond.toDouble()
    assertEquals(336, DailyPuzzles.index(`for` = date, `in` = TimeZone.getTimeZone("GMT"), count = 365))
  }

  /// The day a streak counts in keeps going up past the last puzzle, where the index goes round.
  @Test fun daysKeepCountingPastAYear() {
    val gmt = TimeZone.getTimeZone("GMT")
    val date = Instant.parse("2027-01-02T12:00:00Z").epochSecond.toDouble()
    assertEquals(366, DailyPuzzles.day(`for` = date, `in` = gmt))
    assertEquals(1, DailyPuzzles.index(`for` = date, `in` = gmt, count = 365))
    val before = Instant.parse("2025-12-31T12:00:00Z").epochSecond.toDouble()
    assertEquals(-1, DailyPuzzles.day(`for` = before, `in` = gmt))
  }

  /// ANDROID: not in the Swift's tests of the format (`ShippedPuzzlesTests`, with the CPU's, proves
  /// each one). The year of puzzles the app ships, read where the iOS project keeps it: every one
  /// of them is set up, and is a mate in two moves or three.
  @Test fun theShippedYearIsRead() {
    val file = File(FormatsFixtures.repository, "HexChess/Features/Puzzles/DailyPuzzles.json")
    val puzzles = DailyPuzzles.puzzles(from = file.readBytes())
    assertEquals(365, puzzles.size)
    for (puzzle in puzzles) {
      assertEquals(DailyPuzzle.Goal.mate, puzzle.goal)
      assertTrue(puzzle.solverMoves == 2 || puzzle.solverMoves == 3)
    }
  }
}
