package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/// A game's board. Shows the game it is given and reports the moves the player asks for; whoever
/// owns the game plays them and passes the new one in. Holds no game state of its own.
///
/// - `orientation`: The side at the bottom.
/// - `movable`: The sides whose pieces may be picked up, when it is their turn.
/// - `showsLegalMoves`: Whether to light up where a picked-up piece can go.
/// - `showsLastMove`: Whether the tile the last move left and the one it went to are tinted.
/// - `showsCoordinates`: Whether the edge tiles carry their file's letter and rank's number.
/// - `lowMotion`: As well as the system's own setting.
/// - `hint`: A piece to point the player to, which wiggles each time a new one comes.
/// - `passesIdleTouches`: Whether a touch that would do nothing, while nothing is picked up, goes
///   to what holds the board: on a page that scrolls, a swipe that starts on an empty tile scrolls
///   it (`takesTouch`).
/// - `onPickUp`: Called with the piece's tile, or nil when it is put down.
/// - `onMove`: Called with a legal move.
///
/// As large as fits the room its modifier gives it, at the board's own shape.
///
// ANDROID: the Swift asks the screen for 120 frames a second while a finger is down
// (`FrameRateRequest`) and tells the playground's drag meter of each move of the finger; Android
// draws a touch at the screen's own rate, and there is no playground here.
@Composable
fun BoardView(
  game: Game,
  orientation: Side = Side.white,
  movable: Set<Side> = setOf(Side.white, Side.black),
  showsLegalMoves: Boolean = true,
  showsLastMove: Boolean = true,
  showsCoordinates: Boolean = false,
  lowMotion: Boolean = false,
  hint: BoardHint? = null,
  passesIdleTouches: Boolean = false,
  onPickUp: (Cell?) -> Unit = {},
  onMove: (Move) -> Unit,
  modifier: Modifier = Modifier,
) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  val reducesMotion = lowMotion || LocalReduceMotion.current || remember { MotionSettings.isReduceMotionEnabled }
  val interaction = remember { BoardInteraction() }
  var promotion by remember { mutableStateOf<List<Move>>(emptyList()) }
  var refusals by remember { mutableIntStateOf(0) }
  val drag = remember { DragTracker() }
  /// Between a press and its release.
  var isPressed by remember { mutableStateOf(false) }
  val words = LocalLayoutDirection.current

  val now by rememberUpdatedState(BoardMoment(game, movable, promotion, passesIdleTouches, onMove))

  fun press(cell: Cell?) {
    interaction.press(cell, game = now.game, movable = if (now.promotion.isEmpty()) now.movable else emptySet())
  }

  fun release(cell: Cell?) {
    val result = interaction.release(cell)
    drag.location = null
    when (result) {
      is BoardInteraction.Release.nothing -> {}
      is BoardInteraction.Release.move -> now.onMove(result.move)
      is BoardInteraction.Release.promotion -> promotion = result.moves
      is BoardInteraction.Release.refused -> refusals += 1
    }
  }

  fun cancelTouch() {
    isPressed = false
    interaction.cancel()
    drag.location = null
  }

  fun putDown() {
    interaction.putDown()
    promotion = emptyList()
    drag.location = null
  }

  OnChange(game.position) { _, _ -> putDown() }
  // Nothing stays picked up on a board that takes no moves: one that has just been stepped back
  // to an earlier move may show the very position it showed before.
  OnChange(movable) { _, _ -> if (movable.isEmpty()) putDown() }
  OnChange(interaction.selected) { _, selected -> onPickUp(selected) }
  SensoryFeedback(SensoryFeedback.error, trigger = refusals)
  // A wiggle TalkBack cannot see: it says the piece's tile instead.
  val view = LocalView.current
  OnChange(hint) { _, hint ->
    if (hint != null) view.announceForAccessibility(BoardAccessibility.label(`for` = hint.cell, game = game))
  }

  val board = game.board
  val pieces = remember(game) { game.placedPieces }
  /// The king checkmated, which lies toppled on a red tile, whichever side it is.
  val matedKing = (game.outcome as? Outcome.checkmate)?.let { game.position.royalCell(of = it.winner.opponent) }
  /// Where the last move left and where it went.
  val lastMoveTiles = game.lastMove?.move?.takeIf { showsLastMove }?.let { listOf(it.from, it.to) } ?: emptyList()
  /// The pieces the piece picked up may take, which glow red where an empty tile has a dot.
  val takeable = if (showsLegalMoves) interaction.targets.filter { game.position[it] != null }.toSet() else emptySet()
  /// A pawn waiting to be promoted is shown where it is going.
  val shownPieces = promotion.firstOrNull()?.let { move ->
    pieces.mapNotNull { placed ->
      if (placed.cell == move.to) null else if (placed.cell == move.from) placed.copy(cell = move.to) else placed
    }
  } ?: pieces

  val turned = animated(if (orientation == Side.white) 0f else 180f, if (reducesMotion) null else BoardTheme.turn)
  val turn = remember(turned) { { turned.value } }
  // They go at once: faded out while the board moved, they stood where it had been.
  val coordinates = animateFloatAsState(if (showsCoordinates) 1f else 0f, if (showsCoordinates) tween(350) else snap(), label = "coordinates")

  // Left to right in every language, as a chess player reads a board.
  NeverMirrored {
    BoxWithConstraints(modifier.aspectRatio(BoardLayout.aspectRatio(of = board).toFloat()), contentAlignment = Alignment.Center) {
      val space = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble())
      val layout = remember(board, space) { BoardLayout(board, fitting = space) }
      val laidOut by rememberUpdatedState(layout)
      Box(Modifier.size(width = layout.size.width.dp, height = layout.size.height.dp)) {
        Box(
          Modifier.fillMaxSize()
            .graphicsLayer { rotationZ = turned.value }
            .pointerInput(Unit) {
              awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                val start = CGPoint(x = down.position.x / density.toDouble(), y = down.position.y / density.toDouble())
                if (!now.takesTouch(start, laidOut, interaction, isPressed)) return@awaitEachGesture
                down.consume()
                isPressed = true
                var let = false
                try {
                  press(laidOut.cell(at = start))
                  var last = start
                  while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    last = CGPoint(x = change.position.x / density.toDouble(), y = change.position.y / density.toDouble())
                    if (!change.pressed) {
                      change.consume()
                      isPressed = false
                      let = true
                      release(laidOut.cell(at = last))
                      break
                    }
                    // A tap is never perfectly still.
                    val moved = hypot(last.x - start.x, last.y - start.y) > 3
                    if (interaction.isHolding && (moved || drag.location != null)) drag.location = last
                    change.consume()
                  }
                } finally {
                  // The system took the touch away.
                  if (!let) cancelTouch()
                }
              }
            },
        ) {
          BoardTiles(board = board, layout = layout)
          BoardTint(tiles = lastMoveTiles, color = theme.lastMove, layout = layout)
          BoardMateTile(tile = matedKing, layout = layout, reducesMotion = reducesMotion, dark = dark)
          if (showsCoordinates) BoardCoordinates(board = board, layout = layout, turn = turn, opacity = { coordinates.value })
          BoardGlow(
            tiles = if (game.outcome == null) game.position.checkers else emptyList(), color = BoardTheme.check(dark),
            layout = layout, reducesMotion = reducesMotion,
          )
          BoardTargets(
            tiles = if (showsLegalMoves) interaction.targets else emptyList(),
            occupied = pieces.map { it.cell }.toSet(), promotions = interaction.promotions, turn = turn, layout = layout,
          )
          BoardPieces(
            pieces = shownPieces, variant = game.variant, layout = layout, lifted = interaction.selected, takeable = takeable,
            lastMovedTo = game.lastMove?.move?.to, hint = hint, toppled = matedKing, turn = turn, drag = drag,
            reducesMotion = reducesMotion, dark = dark,
          )
        }
        BoardAccessibility(
          game = game, layout = layout, orientation = orientation, selected = interaction.selected,
          // A tap made without a finger, by TalkBack or a keyboard.
          touch = { cell ->
            press(cell)
            release(cell)
          },
        )
        // Its words go the language's way, as the rest of the app's do.
        val asked = remember { mutableStateOf(promotion) }
        if (promotion.isNotEmpty()) asked.value = promotion
        CompositionLocalProvider(LocalLayoutDirection provides words) {
          AnimatedVisibility(visible = promotion.isNotEmpty(), enter = fadeIn(), exit = fadeOut()) {
            PromotionPicker(
              moves = asked.value, side = game.sideToMove, variant = game.variant,
              choose = { move ->
                promotion = emptyList()
                onMove(move)
              },
              cancel = { promotion = emptyList() },
            )
          }
        }
      }
    }
  }
}

/// What the board is showing at the moment, for a touch that began earlier to go by.
private class BoardMoment(
  val game: Game, val movable: Set<Side>, val promotion: List<Move>, val passesIdleTouches: Boolean, val onMove: (Move) -> Unit,
) {
  /// Where the board takes a touch: all of it, or, passing idle touches, only the tiles of the
  /// pieces that may be picked up until one is. A touch anywhere else then would do nothing here
  /// (`BoardInteraction.press`). Once a finger is down or a piece is up, all of it again.
  fun takesTouch(point: CGPoint, layout: BoardLayout, interaction: BoardInteraction, isPressed: Boolean): Boolean {
    if (!passesIdleTouches || interaction.selected != null || isPressed) return true
    val side = game.sideToMove
    if (game.outcome != null || promotion.isNotEmpty() || !movable.contains(side)) return false
    val cell = layout.cell(at = point) ?: return false
    return game.position[cell]?.side == side
  }
}

/// The Swift's statics: `BoardView.size(of:clearOfEdgesIn:)` and the rest. In points (dp).
object BoardView {
  /// The size to draw a board of `shape` at, as large as fits in `space` with no tile nearer
  /// than a tile's radius to any of its edges. The board keeps that much clear at its sides
  /// itself; this leaves it above and below too.
  fun size(of: BoardShape, clearOfEdgesIn: CGSize): CGSize = BoardLayout.size(of = of, clearOfEdgesIn = clearOfEdgesIn)

  /// How far past a board drawn `width` wide its files' letters reach, under it for White and
  /// over it for Black, which whatever is put there keeps clear of (`showsCoordinates`).
  fun roomForCoordinates(beside: BoardShape, width: Double): Double =
    BoardLayout(beside, fitting = CGSize(width = width, height = Double.MAX_VALUE)).radius * BoardCoordinates.overflow

  /// From a checkmating move until its king has landed on its side and its tile is red: what
  /// says the game is over waits this long, so as not to cover it.
  val checkmateTime: Duration = (BoardTheme.toppleWait + BoardTheme.toppleFlight + BoardTheme.mateTileFade).seconds

  /// How far a board of `shape` drawn `width` wide reaches from its middle, upright, toward
  /// `angle` clockwise from straight up: to the farthest corner of a tile that way, from
  /// whichever side it is seen. What stands beside a turned board keeps clear of it so.
  fun reach(of: BoardShape, width: Double, toward: Angle): Double {
    val layout = BoardLayout(of, fitting = CGSize(width = width, height = Double.MAX_VALUE))
    val way = CGVector(dx = sin(toward.radians), dy = -cos(toward.radians))
    // Seen from Black's side, the board is turned half a circle.
    return max(layout.reach(toward = way), layout.reach(toward = CGVector(dx = -way.dx, dy = -way.dy)))
  }
}

/// A piece the player is pointed to, as a puzzle's hint points to the piece to move. It is not
/// tinted: it rocks on its base, twice, each time a hint comes, and TalkBack says its tile.
///
/// `count` goes up with each hint, so that the same piece pointed to again wiggles again.
data class BoardHint(val cell: Cell, val count: Int)

/// Left to right in every language, for what a chess player reads one way only: the board and a
/// game's score. A right-to-left language, Arabic or Hebrew, would otherwise mirror them: king
/// and queen change sides, and each side's score lands beside the other. The rest of a game, its
/// move list and buttons included, mirrors. (The Swift's `neverMirrored()`.)
@Composable
fun NeverMirrored(content: @Composable () -> Unit) {
  CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr, content = content)
}
