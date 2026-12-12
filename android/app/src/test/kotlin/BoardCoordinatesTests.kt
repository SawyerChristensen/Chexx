package com.owlorchard.hexchess

import kotlin.math.hypot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/// The letters and numbers round the board's rim.
class BoardCoordinatesTests {
  private val board = Game(Variant.glinski).board
  private fun cell(name: String): Cell = board.cell(named = name)!!

  @Test fun everyFileHasItsLetterAtItsFootAndEveryRankItsNumberAtItsFirstTile() {
    val labels = BoardCoordinates.labels(on = board)
    val letters = labels.take(11)
    val numbers = labels.takeLast(11)
    assertEquals(22, labels.size)
    assertEquals("abcdefghikl".map { it.toString() }, letters.map { it.text })
    assertEquals("abcdefghikl".map { cell("${it}1") }, letters.map { it.cell })
    assertEquals((1..11).map { it.toString() }, numbers.map { it.text })
    assertEquals(listOf("a1", "a2", "a3", "a4", "a5", "a6", "b7", "c8", "d9", "e10", "f11").map { cell(it) }, numbers.map { it.cell })
  }

  /// A piece covers its tile, so a label on one would be hidden: each is outside every tile.
  @Test fun everyLabelIsOffTheTiles() {
    val layout = BoardLayout(board, fitting = CGSize(width = 400.0, height = 1000.0))
    for (label in BoardCoordinates.labels(on = board)) {
      val tile = layout.center(of = label.cell)
      val place = CGPoint(x = tile.x + label.offset.x * layout.radius, y = tile.y + label.offset.y * layout.radius)
      val nearest = board.allCells.map { layout.center(of = it) }.minOf { hypot(it.x - place.x, it.y - place.y) }
      assertTrue("${label.text} is on a tile", nearest > layout.radius)
      // And no further past the board's frame than what holds the board leaves clear.
      assertTrue(place.y < layout.size.height + layout.radius * BoardCoordinates.overflow)
    }
  }
}
