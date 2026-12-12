package com.owlorchard.hexchess

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.sqrt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BoardLayoutTests {
  private val board = Variant.glinski.board
  private val layout = BoardLayout(Variant.glinski.board, fitting = CGSize(width = 380.0, height = 900.0))

  @Test fun fillsTheSpaceWithoutOverflowing() {
    // Eleven files: 17 tile radii wide and a radius clear at each side, and eleven tiles tall.
    assertTrue(abs(layout.radius - 20) < 0.001)
    assertTrue(abs(layout.size.width - 380) < 0.001)
    assertTrue(abs(layout.size.height - 220 * sqrt(3.0)) < 0.001)
    val wide = BoardLayout(board, fitting = CGSize(width = 2000.0, height = 100.0))
    assertTrue(abs(wide.size.height - 100) < 0.001)
  }

  @Test fun aTileRadiusIsLeftClearAtEachSide() {
    val corners = board.allCells.flatMap { layout.hexagon(at = it) }
    assertTrue(abs(corners.minOf { it.x } - layout.radius) < 0.001)
    assertTrue(abs(corners.maxOf { it.x } - (layout.size.width - layout.radius)) < 0.001)
    assertTrue(abs(corners.minOf { it.y }) < 0.001)
    assertTrue(abs(corners.maxOf { it.y } - layout.size.height) < 0.001)
  }

  @Test fun clearOfEdgesLeavesARadiusAboveAndBelow() {
    // Tall enough that the width decides: as wide as the space, a radius clear at the sides.
    val tall = BoardLayout.size(of = board, clearOfEdgesIn = CGSize(width = 380.0, height = 900.0))
    assertTrue(abs(tall.width - 380) < 0.001)
    // Wide enough that the height decides: eleven tiles tall, and a radius left over each way.
    val space = CGSize(width = 2000.0, height = 500.0)
    val wide = BoardLayout.size(of = board, clearOfEdgesIn = space)
    val radius = BoardLayout(board, fitting = wide).radius
    assertTrue(abs(wide.height + 2 * radius - space.height) < 0.001)
    assertTrue(abs(wide.height - 11 * sqrt(3.0) * radius) < 0.001)
  }

  @Test fun noSpaceIsNotANegativeBoard() {
    assertEquals(0.0, BoardLayout(board, fitting = CGSize.zero).radius, 0.0)
  }

  @Test fun everyTileIsFoundAtItsCentreAndNearItsEdges() {
    for (cell in board.allCells) {
      val center = layout.center(of = cell)
      assertEquals(cell, layout.cell(at = center))
      for (corner in layout.hexagon(at = cell)) {
        val inside = CGPoint(x = center.x + (corner.x - center.x) * 0.99, y = center.y + (corner.y - center.y) * 0.99)
        assertEquals(cell, layout.cell(at = inside))
      }
    }
  }

  @Test fun farOutsideTheBoardIsNoTile() {
    assertNull(layout.cell(at = CGPoint.zero))
    assertNull(layout.cell(at = CGPoint(x = 190.0, y = -20.0)))
    assertNull(layout.cell(at = CGPoint(x = 0.0, y = layout.size.height / 2)))
  }

  @Test fun neighboursTouch() {
    val f6 = board.cell(named = "f6")!!
    val width = layout.radius * sqrt(3.0)
    for (name in listOf("f7", "g6", "g5", "f5", "e5", "e6")) {
      val other = layout.center(of = board.cell(named = name)!!)
      val center = layout.center(of = f6)
      assertTrue(name, abs(hypot(other.x - center.x, other.y - center.y) - width) < 0.001)
    }
  }

  @Test fun whiteIsAtTheBottomUnlessTurned() {
    val f1 = board.cell(named = "f1")!!
    val f11 = board.cell(named = "f11")!!
    assertTrue(layout.center(of = f1).y > layout.center(of = f11).y)
    assertTrue(layout.center(of = f1, seenFrom = Side.black).y < layout.center(of = f11, seenFrom = Side.black).y)
    val f6 = board.cell(named = "f6")!!
    val center = layout.center(of = f6)
    val turned = layout.center(of = f6, seenFrom = Side.black)
    assertTrue(hypot(center.x - turned.x, center.y - turned.y) < 0.001)
  }
}
