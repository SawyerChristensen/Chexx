package com.owlorchard.hexchess

import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.roundToInt

// In the Swift, `CaptureGlow` is in BoardPieces.swift: here it is a file of its own, with the
// blurred outlines Android needs made for it.

/// A piece the one picked up may take glows red round its own outline, the glow swelling and
/// fading over and over while it may be taken (Sawyer, December 2026), as the checking piece's
/// tile breathes (`BoardGlow`); with less motion it glows still.
///
/// Two shadows of the piece's shape: a tight one that lights its outline and a wide one that
/// spreads the light, which one alone, as soft as that, leaves faint. `reach` is how far the glow
/// reaches past the piece's outline.
@Composable
internal fun CaptureGlow(image: String, reach: Double, reducesMotion: Boolean, color: Color, modifier: Modifier = Modifier) {
  val strength: () -> Float = if (reducesMotion) {
    { 0.8f }
  } else {
    val breath = rememberInfiniteTransition(label = "capture")
    val phase = breath.animateFloat(
      0.3f, 1f, infiniteRepeatable(tween((BoardTheme.captureGlowBreath * 1000).toInt(), easing = BoardTheme.easeInOut), RepeatMode.Reverse), label = "capture",
    )
    val read = { phase.value }
    read
  }
  val density = LocalDensity.current.density
  val bitmap = remember(image) { AppleImages.named(image) }
  val paint = remember { android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG or android.graphics.Paint.FILTER_BITMAP_FLAG) }
  /// The outlines blurred, made once for the size the piece is drawn at.
  val made = remember(image, reach) { object { var shadows = emptyList<GlowShadow>() } }
  Spacer(
    modifier.fillMaxSize().drawBehind {
      val picture = bitmap ?: return@drawBehind
      val side = this.size.minDimension.roundToInt()
      if (side <= 0) return@drawBehind
      if (made.shadows.firstOrNull()?.side != side) {
        made.shadows = listOf(reach * 0.35, reach).map { GlowShadow.of(picture, side, radius = it * density) }
      }
      paint.color = color.copy(alpha = color.alpha * strength()).toArgb()
      drawIntoCanvas { canvas ->
        for (shadow in made.shadows) canvas.nativeCanvas.drawBitmap(shadow.alpha, shadow.left, shadow.top, paint)
      }
    },
  )
}

/// A piece's outline blurred, to be drawn in any colour, and where to draw it over the piece.
private class GlowShadow(val side: Int, val alpha: Bitmap, val left: Float, val top: Float) {
  companion object {
    fun of(picture: Bitmap, side: Int, radius: Double): GlowShadow {
      val height = (side.toDouble() * picture.height / picture.width).roundToInt().coerceIn(1, side)
      val scaled = Bitmap.createScaledBitmap(picture, side, height, true)
      // SwiftUI's shadow radius is the blur's deviation; Android's blur spreads by 0.57735 of its
      // radius and half a pixel more.
      val blur = android.graphics.Paint().apply {
        maskFilter = BlurMaskFilter(((radius - 0.5) / 0.57735).coerceAtLeast(0.5).toFloat(), BlurMaskFilter.Blur.NORMAL)
      }
      val offset = IntArray(2)
      val alpha = scaled.extractAlpha(blur, offset)
      return GlowShadow(side, alpha, left = offset[0].toFloat(), top = (side - height) / 2f + offset[1])
    }
  }
}
