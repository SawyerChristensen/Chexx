package com.owlorchard.hexchess

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.ui.graphics.Color

/// The board's sizes and motions, and the reds of a check and a piece that may be taken. Its
/// other colours are the player's `AppTheme`'s.
internal object BoardTheme {
  /// SwiftUI's `Color.red`: the system's red, which is a little lighter in dark mode.
  fun red(dark: Boolean): Color = if (dark) Color(0xFFFF453A) else Color(0xFFFF3B30)

  fun check(dark: Boolean): Color = red(dark)

  /// The glow round a piece the one picked up may take (`CaptureGlow`), the same in every theme.
  fun capture(dark: Boolean): Color = red(dark)

  /// How far that glow reaches past the piece, in tile radii, and how long it takes to swell or
  /// fade.
  const val captureGlowReach = 0.22
  const val captureGlowBreath = 0.8

  /// A piece's width, in tile radii.
  const val pieceScale = 1.7
  const val liftedScale = 1.25

  val slide: Animation get() = Animation.easeInOut(duration = 0.25)
  val drop: Animation get() = Animation.snappy(duration = 0.2)
  val turn: Animation get() = Animation.easeInOut(duration = 0.5)

  /// A checkmated king waits for the mating piece to arrive, then hops a little, turning a
  /// quarter of a circle in the air, and lands on its side; its tile then turns red, over
  /// `mateTileFade`. With less motion it is simply on its side, and the tile turns red as the
  /// piece arrives. The hop is low, so it is quick.
  const val toppleWait = 0.3
  const val toppleFlight = 0.5
  const val mateTileFade = 0.35
  fun mateTile(reducesMotion: Boolean): Animation =
    Animation.easeIn(duration = mateTileFade).delay(if (reducesMotion) 0.25 else toppleWait + toppleFlight)

  /// SwiftUI's ease-in-out and ease-in, for what is animated frame by frame here.
  val easeInOut = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)
  val easeIn = CubicBezierEasing(0.42f, 0f, 1f, 1f)
}
