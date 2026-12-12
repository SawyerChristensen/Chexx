package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// The Learn tab's boards: a piece alone, the tiles it may go to lit (`LessonBoard`).
class LessonTests {
  private val glinski = Variant.glinski
  private val board = glinski.board
  private fun name(cell: Cell): String = board.name(of = cell)
  private fun cell(name: String): Cell = board.cell(named = name)!!

  /// Each starts in the middle, with as many tiles lit as the 1.x pictures had dots.
  @Test fun eachPieceStartsInTheMiddle() {
    for ((kind, tiles) in listOf(PieceKind.ID.rook to 30, PieceKind.ID.bishop to 12, PieceKind.ID.queen to 42, PieceKind.ID.king to 12, PieceKind.ID.knight to 12)) {
      val lesson = Lesson(kind, glinski)
      assertEquals(listOf("f6"), lesson.men.map { name(it.cell) })
      assertEquals(tiles, lesson.targets.size)
      assertEquals("each tile once", tiles, lesson.targets.toSet().size)
      assertFalse(lesson.targets.contains(cell("f6")))
    }
  }

  /// One pawn starts on the nearest tile to the middle that a pawn starts a game on, and may step
  /// one tile or two; the other a step from the end of its file, which it may only step onto.
  @Test fun thePawnsBoardHasTwo() {
    val lesson = Lesson(PieceKind.ID.pawn, glinski)
    assertEquals(listOf("f5", "d8"), lesson.men.map { name(it.cell) })
    assertEquals(listOf("d9", "f6", "f7"), lesson.targets.map { name(it) }.sorted())
    val promotions = lesson.moves(to = cell("d9"))
    assertEquals("one step, never two", List(4) { cell("d8") }, promotions.map { it.from })
    assertEquals(listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight), promotions.mapNotNull { it.promotion })
  }

  @Test fun aPieceGoesOnlyWhereItIsLit() {
    val lesson = Lesson(PieceKind.ID.rook, glinski)
    assertFalse("a bishop's move", lesson.play(Move(from = cell("f6"), to = cell("g7"))))
    assertEquals("f6", name(lesson.men[0].cell))
    assertTrue(lesson.play(Move(from = cell("f6"), to = cell("f10"))))
    assertEquals("f10", name(lesson.men[0].cell))
    assertTrue("back down the file", lesson.targets.contains(cell("f1")))
  }

  /// Promoted, a pawn is the piece chosen, and goes nowhere more: the other is all that is lit.
  @Test fun aPromotedPawnStaysPut() {
    val lesson = Lesson(PieceKind.ID.pawn, glinski)
    assertFalse("a pawn becomes something", lesson.play(Move(from = cell("d8"), to = cell("d9"))))
    assertTrue(lesson.play(Move(from = cell("d8"), to = cell("d9"), promotion = PieceKind.ID.knight)))
    assertEquals(Piece(Side.white, PieceKind.ID.knight), lesson.men[1].piece)
    assertTrue(lesson.men[1].isPromoted)
    assertEquals(listOf("f6", "f7"), lesson.targets.map { name(it) }.sorted())
  }

  /// A star, not a dot, where a pawn picked up would be promoted: the end of its file once it is a
  /// step from it, and nowhere once it has been.
  @Test fun theTilesAPawnIsPromotedOnAreStarred() {
    val lesson = Lesson(PieceKind.ID.pawn, glinski)
    assertTrue(lesson.promotions(of = lesson.men[0]).isEmpty())
    assertEquals(listOf("d9"), lesson.promotions(of = lesson.men[1]).map { name(it) })
    var from = cell("f5")
    for (step in listOf("f7", "f8", "f9", "f10")) {
      lesson.play(Move(from = from, to = cell(step)))
      from = cell(step)
    }
    assertEquals(listOf("f11"), lesson.promotions(of = lesson.men[0]).map { name(it) })
    lesson.play(Move(from = from, to = cell("f11"), promotion = PieceKind.ID.rook))
    lesson.play(Move(from = cell("d8"), to = cell("d9"), promotion = PieceKind.ID.bishop))
    assertTrue(lesson.men.all { lesson.promotions(of = it).isEmpty() })
    val queen = Lesson(PieceKind.ID.queen, glinski)
    assertTrue(queen.promotions(of = queen.men[0]).isEmpty())
  }

  /// Picked up, a piece has dots on its own tiles alone: each pawn's, not the other's.
  @Test fun aPiecePickedUpHasDotsOnItsOwnTiles() {
    val lesson = Lesson(PieceKind.ID.pawn, glinski)
    assertEquals(listOf("f6", "f7"), lesson.targets(of = lesson.men[0]).map { name(it) }.sorted())
    assertEquals("four promotions, one tile", listOf("d9"), lesson.targets(of = lesson.men[1]).map { name(it) })
  }

  /// The other pawn walks up its file and is promoted at the end of it, as any pawn is.
  @Test fun thePawnUpTheMiddleIsPromotedToo() {
    val lesson = Lesson(PieceKind.ID.pawn, glinski)
    var from = cell("f5")
    for (step in listOf("f7", "f8", "f9", "f10")) {
      assertTrue(lesson.play(Move(from = from, to = cell(step))))
      from = cell(step)
    }
    assertEquals(4, lesson.moves(to = cell("f11")).size)
    assertTrue(lesson.play(Move(from = from, to = cell("f11"), promotion = PieceKind.ID.queen)))
    assertEquals(Piece(Side.white, PieceKind.ID.queen), lesson.men[0].piece)
    assertEquals(listOf("d9"), lesson.targets.map { name(it) })
  }
}
