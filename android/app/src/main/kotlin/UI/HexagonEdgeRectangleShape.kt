package com.owlorchard.hexchess

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

/// A bar with a point at each end, half a hexagon each: the shape of the menu's buttons and of
/// what a game says of a player.
class HexagonEdgeRectangleShape : Shape {
  override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
    val width = size.width
    val height = size.height
    val hexagonHeight = height / 2

    val path = Path()
    path.moveTo(0f, hexagonHeight)
    path.lineTo(hexagonHeight / 2, 0f)
    path.lineTo(width - hexagonHeight / 2, 0f)
    path.lineTo(width, hexagonHeight)
    path.lineTo(width - hexagonHeight / 2, height)
    path.lineTo(hexagonHeight / 2, height)
    path.close()
    return Outline.Generic(path)
  }

  override fun equals(other: Any?): Boolean = other is HexagonEdgeRectangleShape
  override fun hashCode(): Int = 66
}
