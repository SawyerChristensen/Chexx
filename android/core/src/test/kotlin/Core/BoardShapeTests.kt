package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BoardShapeTests {
  private val board = Variant.glinski.board

  @Test fun everyTileHasItsOwnName() {
    assertEquals(91, board.cellCount)
    for (cell in board.allCells) {
      assertEquals(cell, board.cell(named = board.name(of = cell)))
    }
    assertEquals(91, board.allCells.map { board.name(of = it) }.toSet().size)
  }

  /// Saved games store these numbers.
  @Test fun cellNumbersArePermanent() {
    val numbers = listOf("a1" to 0, "a6" to 5, "b1" to 6, "f1" to 40, "f11" to 50, "g10" to 60, "l6" to 90)
    for ((name, index) in numbers) assertEquals(name, index, board.cell(named = name)?.index)
  }

  @Test fun namesOffTheBoardAreRefused() {
    for (name in listOf("", "g", "g0", "g11", "j1", "a7", "m1", "1g", "gg")) {
      assertNull(name, board.cell(named = name))
    }
  }

  @Test fun neighboursHaveDifferentShades() {
    for (cell in board.allCells) {
      for (step in HexVector.orthogonals) {
        val next = board.cell(at = board.coordinate(of = cell) + step) ?: continue
        assertNotEquals(board.shade(of = cell), board.shade(of = next))
      }
      for (step in HexVector.diagonals) {
        val next = board.cell(at = board.coordinate(of = cell) + step) ?: continue
        assertEquals(board.shade(of = cell), board.shade(of = next))
      }
    }
  }

  @Test fun directionsAreTheSameOnBothHalves() {
    val steps = mapOf(
      "upRight" to HexVector.upRight, "upLeft" to HexVector.upLeft, "downLeft" to HexVector.downLeft)
    val cases = listOf(
      Triple("g1", "upRight", "h1"), Triple("e4", "upRight", "f5"), Triple("g4", "upLeft", "f5"),
      Triple("f5", "downLeft", "e4"))
    for ((from, direction, to) in cases) {
      val cell = board.cell(named = from)!!
      assertEquals(board.cell(named = to), board.cell(at = board.coordinate(of = cell) + steps[direction]!!))
    }
  }
}
