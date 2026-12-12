package com.owlorchard.hexchess

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Stroke
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.delay

// Each of these fills the board's frame, which is `layout.size`: a path made for `layout` is drawn
// as it is. (The Swift scales it to the frame of the moment, `ScaledToFrame`, for a frame that
// glides to its size; here the frame is the layout's from the start.)

/// The empty board. Drawn once, then only moved about as a picture, until the theme changes.
@Composable
internal fun BoardTiles(board: BoardShape, layout: BoardLayout, modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  Spacer(
    modifier.fillMaxSize().drawWithCache {
      val shades = theme.tiles.mapIndexed { shade, color ->
        color to tilesPath(tiles = board.allCells.filter { board.shade(of = it) == shade }, layout = layout, scale = density)
      }
      // Covers the hairline that smoothing leaves between two tiles.
      val hairline = Stroke(width = 0.5f * density)
      onDrawBehind {
        for ((color, path) in shades) {
          drawPath(path, color)
          drawPath(path, color, style = hairline)
        }
      }
    },
  )
}

/// Tiles tinted flat, under the pieces: where the last move left and where it went. Still, unlike a
/// glow, and never animated: the move's own piece slides, the tint is simply there.
@Composable
internal fun BoardTint(tiles: List<Cell>, color: Color, layout: BoardLayout, modifier: Modifier = Modifier, opacity: () -> Float = { 1f }) {
  Spacer(
    modifier.fillMaxSize().drawWithCache {
      val path = tilesPath(tiles = tiles, layout = layout, scale = density)
      onDrawBehind { if (tiles.isNotEmpty()) drawPath(path, color, alpha = opacity()) }
    },
  )
}

/// The checkmated king's tile, red. It fades in once the king has landed on it, on its side
/// (`BoardTheme.mateTile`), and goes at once: stepped back from the mate, the board is as it was.
/// A board that opens on a mate has it red from the start.
@Composable
internal fun BoardMateTile(tile: Cell?, layout: BoardLayout, reducesMotion: Boolean, dark: Boolean, modifier: Modifier = Modifier) {
  val opensOn = remember { tile }
  val opacity = remember { Animatable(if (tile != null) 1f else 0f) }
  LaunchedEffect(tile) {
    if (tile == null) {
      opacity.snapTo(0f)
    } else if (tile != opensOn || opacity.value < 1f) {
      opacity.snapTo(0f)
      val fade = BoardTheme.mateTile(reducesMotion = reducesMotion)
      delay((fade.delay * 1000).toLong())
      opacity.animateTo(1f, tween((BoardTheme.mateTileFade * 1000).toInt(), easing = BoardTheme.easeIn))
    }
  }
  val color = BoardTheme.check(dark)
  Spacer(
    modifier.fillMaxSize().drawWithCache {
      val path = tile?.let { tilesPath(tiles = listOf(it), layout = layout, scale = density) }
      // Covers the hairline that smoothing leaves between it and the next tile.
      val hairline = Stroke(width = 0.5f * density)
      onDrawBehind {
        if (path != null && opacity.value > 0f) {
          drawPath(path, color, alpha = opacity.value)
          drawPath(path, color, alpha = opacity.value, style = hairline)
        }
      }
    },
  )
}

/// Where the piece picked up may go, on the empty tiles: a dot in the middle of each, as chess.com
/// marks it, or a star on one a pawn would be promoted on (Sawyer, December 2026). A tile whose
/// piece would be taken has nothing: the piece glows red instead (`CaptureGlow`; Sawyer, December
/// 2026). Not a tint, which is the last move's (`BoardTint`), and still.
///
/// - `occupied`: the tiles that hold a piece.
/// - `promotions`: the tiles the piece, a pawn, would be promoted on.
/// - `turn`: how far the board is turned, in degrees, which the stars are turned back by, to point up.
@Composable
internal fun BoardTargets(
  tiles: List<Cell>, occupied: Set<Cell>, promotions: Set<Cell>, turn: () -> Float, layout: BoardLayout,
  modifier: Modifier = Modifier,
) {
  val color = LocalAppTheme.current.target
  Spacer(
    modifier.fillMaxSize().drawBehind {
      if (tiles.isEmpty()) return@drawBehind
      val radius = (layout.radius * 0.3 * density).toFloat()
      for (tile in tiles) {
        if (occupied.contains(tile) || promotions.contains(tile)) continue
        val center = layout.center(of = tile)
        drawCircle(color, radius = radius, center = Offset((center.x * density).toFloat(), (center.y * density).toFloat()))
      }
      val stars = stars(tiles.filter { promotions.contains(it) && !occupied.contains(it) }, layout, turn(), density)
      if (stars != null) drawPath(stars, color)
    },
  )
}

/// A five-pointed star on each empty tile a pawn would be promoted on, about as much colour as a
/// dot.
private fun stars(tiles: List<Cell>, layout: BoardLayout, turn: Float, scale: Float): Path? {
  if (tiles.isEmpty()) return null
  val outer = layout.radius * 0.45
  val inner = outer * 0.48
  // Pointing up on screen: in the board's own frame, up turned back by the board's turn.
  val up = -PI / 2 - turn * PI / 180
  val path = Path()
  for (tile in tiles) {
    val center = layout.center(of = tile)
    for (point in 0 until 10) {
      val radius = if (point % 2 == 0) outer else inner
      val angle = up + point * PI / 5
      val x = ((center.x + radius * cos(angle)) * scale).toFloat()
      val y = ((center.y + radius * sin(angle)) * scale).toFloat()
      if (point == 0) path.moveTo(x, y) else path.lineTo(x, y)
    }
    path.close()
  }
  // Its points softened, as a symbol's are: one shape, since the colour is see-through and a line
  // drawn over the fill would show.
  val pen = android.graphics.Paint().apply {
    style = android.graphics.Paint.Style.STROKE
    strokeWidth = (layout.radius * 0.06 * scale).toFloat()
    strokeJoin = android.graphics.Paint.Join.ROUND
  }
  val rim = android.graphics.Path()
  pen.getFillPath(path.asAndroidPath(), rim)
  val whole = android.graphics.Path()
  whole.op(path.asAndroidPath(), rim, android.graphics.Path.Op.UNION)
  return whole.asComposePath()
}

/// Glowing tiles, breathing slowly unless motion is reduced: the pieces giving check.
@Composable
internal fun BoardGlow(tiles: List<Cell>, color: Color, layout: BoardLayout, reducesMotion: Boolean, modifier: Modifier = Modifier) {
  if (tiles.isEmpty()) return
  val opacity: () -> Float = if (reducesMotion) {
    { 0.8f }
  } else {
    val breath = rememberInfiniteTransition(label = "check")
    val phase = breath.animateFloat(0.8f, 0.2f, infiniteRepeatable(tween(800, easing = BoardTheme.easeInOut), RepeatMode.Reverse), label = "check")
    val read = { phase.value }
    read
  }
  Spacer(
    modifier.fillMaxSize().drawWithCache {
      val width = layout.radius * 0.18
      val path = tilesPath(tiles = tiles, layout = layout, scale = density, inset = width * 0.3)
      val line = Stroke(width = (width * density).toFloat())
      onDrawBehind {
        val shown = opacity()
        drawPath(path, color, alpha = 0.3f * shown)
        drawPath(path, color, alpha = shown, style = line)
      }
    },
  )
}
