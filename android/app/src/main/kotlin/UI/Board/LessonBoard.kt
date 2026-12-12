package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import kotlin.math.hypot

/// A board with a piece alone on it, for learning how it moves: every tile it may go to is lit
/// yellow, all the time, as the 1.x rules' pictures lit them. The piece is picked up as a game's is
/// (Sawyer, December 2026): a touch lifts it, trembling, with the dots a game shows over the tiles
/// it may go to, and a star where a pawn would be promoted (`BoardTargets`); a second tap puts it
/// down. Picked up, a tap on one of its tiles sends it there, as does dragging it onto one, and a
/// tap on any other tile puts it down. A tap on a lit tile sends the piece that may go there
/// whether or not it was picked up. The yellow fades as the piece sets off, and the tiles it may go
/// to from where it lands fade in once it is there. Nothing marks where it came from: there is no
/// last move here, only a piece and its moves.
///
/// The pawn's board has two (`Lesson`): one to step up its file, and one a step from the end of its
/// file. A pawn that reaches the end asks what it becomes, as a game's does (`PromotionPicker`), and
/// is that piece from then on, going nowhere more and never picked up; a touch outside the question
/// takes the step back. The board starts again only when it is made again: the Learn tab makes it
/// again once its page has left the screen (`key(…) { LessonBoard(…) }`).
///
/// The tiles are the player's theme's (`LocalAppTheme`), as a game's are; the yellow is the same in
/// every theme. Unlike `BoardView` it holds its own state: the lesson is the board's alone.
///
/// Only the lit tiles and the pieces take a touch, or, while a piece is picked up, every tile: a
/// touch anywhere else is left to what holds the board, which may scroll or turn the page.
///
/// - `kind`: The piece, White's, in the middle of the board; pawns, on the tile one starts a game
///   on nearest the middle, so that it may step two, and a step from the end of a file, to be
///   promoted.
/// - `variant`: The Swift's `in:`.
@Composable
fun LessonBoard(kind: PieceKind.ID, variant: Variant = Variant.glinski, modifier: Modifier = Modifier) {
  val scope = rememberCoroutineScope()
  val state = remember(kind, variant) { LessonBoardState(Lesson(kind, variant), scope) }
  val lowMotion by rememberSetting(SharedSetting.lowMotionEnabled)
  val reducesMotion = lowMotion || LocalReduceMotion.current || remember { MotionSettings.isReduceMotionEnabled }
  state.reducesMotion = reducesMotion
  val lesson = state.lesson
  val board = lesson.variant.board
  val dark = isSystemInDarkTheme()
  val words = LocalLayoutDirection.current
  val litOpacity = animateFloatAsState(
    if (state.isLit) 1f else 0f,
    if (reducesMotion) snap() else if (state.isLit) tween(300, easing = BoardTheme.easeIn) else tween(150, easing = LessonBoard.easeOut),
    label = "lit",
  )
  SensoryFeedback(SensoryFeedback.error, trigger = state.refusals)

  NeverMirrored {
    BoxWithConstraints(modifier.aspectRatio(BoardLayout.aspectRatio(of = board).toFloat()), contentAlignment = Alignment.Center) {
      val space = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble())
      val layout = remember(board, space) { BoardLayout(board, fitting = space) }
      val laidOut by rememberUpdatedState(layout)
      Box(Modifier.size(width = layout.size.width.dp, height = layout.size.height.dp)) {
        Box(
          Modifier.fillMaxSize().pointerInput(state) {
            awaitEachGesture {
              val down = awaitFirstDown(requireUnconsumed = false)
              fun point(at: Offset) = CGPoint(x = at.x / density.toDouble(), y = at.y / density.toDouble())
              val start = point(down.position)
              val man = state.man(at = start, layout = laidOut)
              if (man != null) {
                // As a game's piece: picked up as the finger comes down, carried once it moves.
                down.consume()
                state.touched(man)
                var let = false
                try {
                  while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    val place = point(change.position)
                    if (!change.pressed) {
                      change.consume()
                      let = true
                      state.letGo(man, at = place, layout = laidOut)
                      break
                    }
                    // A tap is never perfectly still.
                    state.carried(man, to = place, moved = hypot(place.x - start.x, place.y - start.y) > 3)
                    change.consume()
                  }
                } finally {
                  // The system took the touch away (a page scrolling, say): the piece is put down.
                  if (!let && state.held != null) state.putDown(animated = false)
                }
              } else {
                val tile = laidOut.cell(at = start)
                if (tile == null || !state.touchable.contains(tile)) return@awaitEachGesture
                val up = waitForUpOrCancellation() ?: return@awaitEachGesture
                up.consume()
                laidOut.cell(at = point(up.position))?.let { state.tap(it) }
              }
            }
          },
        ) {
          BoardTiles(board = board, layout = layout)
          BoardTint(tiles = state.lit, color = LessonBoard.litColor, layout = layout, opacity = { litOpacity.value })
          // Where the piece picked up may go, as a game marks it. Never animated: they come with
          // the piece's lifting and go with its setting off, as a game's do.
          val picked = state.picked
          BoardTargets(
            tiles = picked?.let { lesson.targets(of = it) } ?: emptyList(),
            occupied = lesson.men.map { it.cell }.toSet(),
            promotions = picked?.let { lesson.promotions(of = it) } ?: emptySet(),
            turn = { 0f }, layout = layout,
          )
          for (man in state.shownMen) {
            key(man.id) {
              val isLifted = state.selected == man.id
              BoardPiece(
                image = pieceImageName(piece = man.piece, variant = lesson.variant),
                size = layout.radius * BoardTheme.pieceScale, home = layout.center(of = man.cell), board = layout.size,
                isLifted = isLifted, isTakeable = false, glowReach = 0.0, hint = null, isToppled = false, turn = { 0f },
                drag = null, reducesMotion = reducesMotion, dark = dark, modifier = Modifier.zIndex(if (isLifted) 1f else 0f),
                glide = LessonBoard.glide, held = if (state.held == man.id) state.dragLocation else null, glidesWhenLetGo = true,
              )
            }
          }
          Accessibility(state, layout)
        }
        // Its words go the language's way.
        val asked = remember { mutableStateOf(state.promotion) }
        if (state.promotion.isNotEmpty()) asked.value = state.promotion
        CompositionLocalProvider(LocalLayoutDirection provides words) {
          AnimatedVisibility(
            visible = state.isAsking,
            enter = if (reducesMotion) fadeIn(snap()) else fadeIn(tween(300, easing = BoardTheme.easeIn)),
            exit = if (reducesMotion) fadeOut(snap()) else fadeOut(tween(150, easing = LessonBoard.easeOut)),
          ) {
            PromotionPicker(
              moves = asked.value, side = Side.white, variant = lesson.variant, choose = { state.promote(it) }, cancel = { state.takeBack() },
            )
          }
        }
      }
    }
  }
}

/// The pieces, and a button on each lit tile that sends one there: for TalkBack and for UI tests
/// to find, as `BoardAccessibility` is a game's. Touches go through to the board.
@Composable
private fun Accessibility(state: LessonBoardState, layout: BoardLayout) {
  val lesson = state.lesson
  val board = lesson.variant.board
  val side = layout.radius * 1.5
  fun place(cell: Cell): Modifier {
    val center = layout.center(of = cell)
    return Modifier.offset(x = (center.x - side / 2).dp, y = (center.y - side / 2).dp).size(side.dp)
  }
  for (man in state.shownMen) {
    key(man.id) {
      // For example "f6, White, Rook", as a game's board says it.
      val kind = lesson.variant.kind(withID = man.piece.kind)?.let { BoardAccessibility.kindLabel(it) } ?: ""
      val label = listOf(board.name(of = man.cell), BoardAccessibility.sideLabel(man.piece.side), kind).joinToString(", ")
      Box(
        place(man.cell).testTag(A11y.Board.tile(board.name(of = man.cell))).semantics {
          contentDescription = label
          // Picked up, as a game's tile says it.
          if (state.selected == man.id) selected = true
        },
      )
    }
  }
  for (cell in if (state.isLit) state.lit else emptyList()) {
    key(cell) {
      Box(
        place(cell).testTag(A11y.Board.tile(board.name(of = cell))).semantics {
          contentDescription = board.name(of = cell)
          role = Role.Button
          onClick {
            state.send(lesson.moves(to = cell))
            true
          }
        },
      )
    }
  }
}

object LessonBoard {
  /// Over the tiles a piece may go to: bright, so that there is no missing them.
  val litColor = Color(red = 1.0, green = 0.96, blue = 0.62)

  internal val glide: Animation get() = Animation.easeInOut(duration = 0.4)
  internal const val glideTime = 0.4
  internal val easeOut = androidx.compose.animation.core.CubicBezierEasing(0f, 0f, 0.58f, 1f)
}
