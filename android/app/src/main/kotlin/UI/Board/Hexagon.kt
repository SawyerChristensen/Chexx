package com.owlorchard.hexchess

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/// A hexagon, flat on top, as large as fits: `Modifier.clip(Hexagon())`, `.background(colour, Hexagon())`.
class Hexagon : Shape {
  override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
    val radius = min(size.width / 2.0, size.height / sqrt(3.0))
    val path = Path()
    path.addHexagon(center = CGPoint(x = size.width / 2.0, y = size.height / 2.0), radius = radius, scale = 1f)
    return Outline.Generic(path)
  }

  override fun equals(other: Any?): Boolean = other is Hexagon
  override fun hashCode(): Int = 6
}

/// The Swift's `Path(hexagon:radius:)`, added to this path: `center` and `radius` in points, drawn
/// `scale` pixels to the point.
internal fun Path.addHexagon(center: CGPoint, radius: Double, scale: Float) {
  BoardLayout.corners(center = center, radius = radius).forEachIndexed { index, corner ->
    val x = (corner.x * scale).toFloat()
    val y = (corner.y * scale).toFloat()
    if (index == 0) moveTo(x, y) else lineTo(x, y)
  }
  close()
}

/// Several tiles at once, each `inset` smaller than its place: the Swift's `Path(tiles:in:inset:)`,
/// in pixels, `scale` to the point.
internal fun tilesPath(tiles: Collection<Cell>, layout: BoardLayout, scale: Float, inset: Double = 0.0): Path {
  val path = Path()
  for (tile in tiles) {
    path.addHexagon(center = layout.center(of = tile), radius = max(0.0, layout.radius - inset), scale = scale)
  }
  return path
}
