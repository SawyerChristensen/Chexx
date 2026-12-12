package com.owlorchard.hexchess

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// The year of puzzles the app ships (`HexChess/Features/Puzzles/DailyPuzzles.json`), each proved
/// again by trying every move. A puzzle that marks a right answer wrong is the worst a puzzle can
/// do, and nothing else would notice one: the app only checks that the line can be played.
class ShippedPuzzlesTests {
  private companion object {
    /// Read from the iOS project, where it is.
    val puzzles: List<DailyPuzzle> by lazy {
      val file = File(repository(), "HexChess/Features/Puzzles/DailyPuzzles.json")
      try {
        DailyPuzzles.puzzles(from = file.readBytes())
      } catch (_: Exception) {
        emptyList()
      }
    }

    /// The repository's root: `hexchess.repo`, or the nearest folder above that holds `Package.swift`.
    fun repository(): File {
      System.getProperty("hexchess.repo")?.let { return File(it) }
      var folder: File? = File("").absoluteFile
      while (folder != null && !File(folder, "Package.swift").exists()) folder = folder.parentFile
      return folder ?: File("").absoluteFile
    }
  }

  @Test fun aYearOfMatesInTwoAndThree() {
    val puzzles = puzzles
    assertTrue(puzzles.size >= 365)
    assertTrue(puzzles.all { it.goal == DailyPuzzle.Goal.mate })
    assertEquals(setOf(2, 3), puzzles.map { it.solverMoves }.toSet())
    // The longer ones are a good part of the year, and never most of it.
    val threes = puzzles.count { it.solverMoves == 3 }
    assertTrue("$threes mates in three", threes * 5 >= puzzles.size && threes * 2 <= puzzles.size)
  }

  @Test fun noPositionIsSetTwice() {
    val positions = puzzles.map { puzzle ->
      puzzle.start.position.pieces.joinToString(" ") {
        "${it.cell.index}:${it.piece.side}${it.piece.kind.rawValue}"
      } + " ${puzzle.solver}"
    }
    assertEquals(positions.size, positions.toSet().size)
  }

  /// As Lichess asks of its puzzles: a side already ahead wins whatever it plays, and its mate
  /// is a formality.
  @Test fun theSolverIsNeverAheadInMaterial() {
    for ((index, puzzle) in puzzles.withIndex()) {
      fun material(side: Side): Int =
        puzzle.start.position.pieces(of = side).sumOf { puzzle.variant.kind(withID = it.piece.kind)?.value ?: 0 }
      assertTrue("puzzle $index", material(puzzle.solver) <= material(puzzle.solver.opponent))
    }
  }

  /// Every move of the solver's but the last is the only one that mates in time, and no reply
  /// of the defender's lets the mate come sooner. The last move is a mate; the app takes any.
  @Test fun everyPuzzleHasOneAnswer() {
    val solvers = mutableMapOf<Variant.ID, MateSolver>()
    for ((index, puzzle) in puzzles.withIndex()) {
      val solver = solvers.getOrPut(puzzle.variant.id) { MateSolver(puzzle.variant) }
      var position = puzzle.start.position
      assertFalse(
        "puzzle $index has a quicker mate", solver.canMate(`in` = position, within = puzzle.solverMoves - 1))

      for ((ply, move) in puzzle.solution.withIndex()) {
        val left = puzzle.solverMoves - (ply + 1) / 2
        if (ply % 2 == 0) {
          val mating = solver.matingMoves(`in` = position, within = left)
          if (left > 1) {
            assertEquals(
              "puzzle $index, move ${ply + 1}: ${mating.size} answers", listOf(move), mating.map { it.move })
          } else {
            assertTrue("puzzle $index does not end in mate", mating.any { it.move == move })
          }
        } else {
          val after = position.applying(move)
          assertTrue("puzzle $index, move ${ply + 1} gets out", solver.canMate(`in` = after, within = left))
          assertTrue(
            "puzzle $index, move ${ply + 1} gives in",
            left == 1 || !solver.canMate(`in` = after, within = left - 1))
        }
        position = position.applying(move)
      }
    }
  }
}
