package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.cos
import kotlin.math.sin

/// A white outline round a piece on the dark background, as the king logo's dark variant has one
/// (Sawyer, December 2026): round both sides' kings and every piece taken, white and black alike.
/// A line, not a glow: the piece's silhouette is drawn white a little to every side and put behind
/// it, which stays sharp where a blurred shadow reads as a smudge. Nothing in light mode.
///
/// ANDROID: a view modifier in the Swift; here it draws `content` itself, nine times in dark
/// mode. `width` is how far the line stands out from the piece, in dp.
@Composable
fun PieceOutline(width: Double, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
  val isDark = isSystemInDarkTheme()
  if (!isDark) {
    Box(modifier) { content() }
    return
  }
  val reach = with(LocalDensity.current) { width.toFloat() * density }
  // One picture, so that a shadow falls from it once.
  Box(modifier.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
    // The silhouette is put at this many points round the piece; a line this thin has no gaps.
    for (step in 0 until PieceOutlineSteps) {
      val angle = step.toDouble() / PieceOutlineSteps * 2 * Math.PI
      Box(
        Modifier.graphicsLayer {
          translationX = (reach * cos(angle)).toFloat()
          translationY = (reach * sin(angle)).toFloat()
          colorFilter = PieceOutlineWhite
        }
      ) { content() }
    }
    content()
  }
}

private const val PieceOutlineSteps = 8

/// Every colour white, the picture's own alpha kept: the Swift's `brightness(1)`.
private val PieceOutlineWhite = ColorFilter.colorMatrix(
  ColorMatrix(floatArrayOf(0f, 0f, 0f, 0f, 255f, 0f, 0f, 0f, 0f, 255f, 0f, 0f, 0f, 0f, 255f, 0f, 0f, 0f, 1f, 0f)))
