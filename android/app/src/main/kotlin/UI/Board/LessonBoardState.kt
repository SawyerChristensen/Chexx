package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/// What a `LessonBoard` keeps: the Swift view's own state, and what a touch does to it. (No Swift
/// file of this name: it is `LessonBoard.swift`'s state and its private functions.)
internal class LessonBoardState(val lesson: Lesson, private val scope: CoroutineScope) {
  var reducesMotion = false

  /// The tiles lit: where the pieces may go from where they stand, or, while one moves, from
  /// where it set off.
  var lit: List<Cell> by mutableStateOf(lesson.targets)
    private set
  var isLit by mutableStateOf(true)
    private set

  /// From the tap or drop that sends a piece until the tiles are lit again; touches are ignored.
  private var isMoving = false

  /// The piece picked up (`Lesson.Man.id`), lifted and trembling, with dots where it may go.
  var selected: Cell? by mutableStateOf(null)
    private set

  /// It was already picked up when the finger came down, so lifting the finger where it stands
  /// puts it down.
  private var tapPutsDown = false

  /// The piece under a finger (`Lesson.Man.id`).
  var held: Cell? by mutableStateOf(null)
    private set

  /// Where the finger has taken it, once it has moved.
  var dragLocation: CGPoint? by mutableStateOf(null)
    private set

  /// A pawn's step onto the end of its file, a move for each piece it may become. It is shown
  /// there until the question is answered.
  var promotion: List<Move> by mutableStateOf(emptyList())
    private set

  /// What the pawn becomes is being asked.
  var isAsking by mutableStateOf(false)
    private set

  /// Goes up each time a piece is let go of where it may not go: the phone buzzes, as in a game.
  var refusals by mutableIntStateOf(0)
    private set

  /// The pieces where they are shown: a pawn being promoted on the tile it is going to.
  val shownMen: List<Lesson.Man>
    get() {
      val move = promotion.firstOrNull() ?: return lesson.men
      return lesson.men.map { if (it.cell == move.from) it.copy(cell = move.to) else it }
    }

  /// The tiles that take a tap.
  val touchable: List<Cell>
    get() = if (selected != null) lesson.variant.board.allCells else if (isLit) lit else emptyList()

  /// The piece picked up.
  val picked: Lesson.Man? get() = lesson.men.firstOrNull { it.id == selected }

  // MARK: - The pieces

  /// The piece that takes a touch at `point`: over it where it stands, a square of its own size.
  /// A promoted piece is never picked up: a touch on it is a touch on its tile.
  fun man(at: CGPoint, layout: BoardLayout): Lesson.Man? {
    val reach = layout.radius * BoardTheme.pieceScale / 2
    return shownMen.lastOrNull { man ->
      val center = layout.center(of = man.cell)
      !man.isPromoted && abs(at.x - center.x) <= reach && abs(at.y - center.y) <= reach
    }
  }

  /// A finger came down on `man`.
  fun touched(man: Lesson.Man) {
    if (held != null || isMoving) return
    held = man.id
    tapPutsDown = selected == man.id
    selected = man.id
  }

  fun carried(man: Lesson.Man, to: CGPoint, moved: Boolean) {
    if (held != man.id) return
    if (dragLocation != null || moved) dragLocation = to
  }

  /// On letting go, sent where it was carried, put back if it may not go there, or, not carried,
  /// left picked up, or put down if it already was.
  fun letGo(man: Lesson.Man, at: CGPoint, layout: BoardLayout) {
    if (held != man.id) return
    val cell = layout.cell(at = at)
    if (dragLocation == null || cell == man.cell) {
      // A tap, or carried back to where it stands.
      held = null
      dragLocation = null
      if (tapPutsDown) selected = null
      return
    }
    val moves = cell?.let { to -> lesson.moves(of = man).filter { it.to == to } } ?: emptyList()
    if (moves.isNotEmpty() && send(moves)) return
    refuse()
  }

  /// A tap on a tile, not on a piece: one the piece picked up may go to sends it there, as does
  /// any lit tile the piece that may go there; any other puts the piece down. The edge of a
  /// piece's own tile, past the piece, is the piece.
  fun tap(cell: Cell) {
    val man = lesson.men.firstOrNull { it.cell == cell }
    if (man != null && !man.isPromoted) {
      if (selected == man.id) putDown(animated = true) else selected = man.id
      return
    }
    val moves = picked?.let { lesson.moves(of = it).filter { move -> move.to == cell } } ?: emptyList()
    if (send(moves.ifEmpty { lesson.moves(to = cell) })) return
    if (selected != null) refuse()
  }

  /// Let go where it may not go: put down, with a buzz.
  private fun refuse() {
    refusals += 1
    putDown(animated = true)
  }

  fun putDown(@Suppress("UNUSED_PARAMETER") animated: Boolean) {
    held = null
    dragLocation = null
    selected = null
  }

  // MARK: - Moving

  /// Sends a piece where `moves` go, if it may go there, and says whether it did: the yellow
  /// fades as it sets off, and the tiles are lit again once it has landed. A pawn onto the end
  /// of its file first asks what it becomes.
  fun send(moves: List<Move>): Boolean {
    val move = moves.firstOrNull() ?: return false
    if (isMoving || !isLit || !lit.contains(move.to)) return false
    isMoving = true
    // The dots go at once, as a game's do.
    selected = null
    val promotes = move.promotion != null
    isLit = false
    if (promotes) promotion = moves else lesson.play(move)
    held = null
    dragLocation = null
    after(LessonBoard.glideTime) { if (promotes) ask() else light() }
    return true
  }

  private fun ask() {
    isAsking = true
  }

  /// The pawn becomes the piece chosen, where it stands.
  fun promote(move: Move) {
    isAsking = false
    promotion = emptyList()
    lesson.play(move)
    light()
  }

  /// Asked what it becomes, the player looked away: the pawn goes back.
  fun takeBack() {
    if (!isAsking) return
    isAsking = false
    promotion = emptyList()
    after(LessonBoard.glideTime) { light() }
  }

  /// Lights the tiles the pieces may go to from where they stand.
  private fun light() {
    lit = lesson.targets
    isLit = true
    isMoving = false
  }

  /// `then`, once a glide has run its course; at once with less motion.
  private fun after(seconds: Double, then: () -> Unit) {
    if (reducesMotion) return then()
    scope.launch {
      delay((seconds * 1000).toLong())
      then()
    }
  }
}
