package com.owlorchard.hexchess

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

// SwiftUI's shapes, as Compose `Shape`s, for `Modifier.clip`, `background(color, shape)` and `border`.
//
//     RoundedRectangle(cornerRadius: 28, style: .continuous)    RoundedRectangle(28.0)
//     .rect(cornerRadius: 12)                                   RoundedRectangle(12.0)
//     Capsule() / .capsule                                      Capsule
//     Circle()                                                  androidx's CircleShape

/// A rounded rectangle with Apple's continuous corners (`Path(roundedRect:)`), its radius in points.
class RoundedRectangle(val cornerRadius: Double, private val style: RoundedCornerStyle = RoundedCornerStyle.continuous) : Shape {
  override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
    val radius = cornerRadius * density.density
    val path = Path(roundedRect = CGRect(0.0, 0.0, size.width.toDouble(), size.height.toDouble()), cornerRadius = radius, style = style)
    return Outline.Generic(path.platform.asComposePath())
  }

  override fun equals(other: Any?) = other is RoundedRectangle && other.cornerRadius == cornerRadius && other.style == style
  override fun hashCode() = cornerRadius.hashCode() * 31 + style.hashCode()
}

/// A rectangle with half-circle ends.
val Capsule: Shape = androidx.compose.foundation.shape.RoundedCornerShape(percent = 50)

/// Any `Path` worked out for the size it's given, as a shape: `Shape`'s `path(in:)`.
class PathShape(private val path: (CGRect) -> Path) : Shape {
  override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
    val scale = density.density.toDouble()
    val drawn = path(CGRect(0.0, 0.0, size.width / scale, size.height / scale)).applying(CGAffineTransform.scale(scale, scale))
    return Outline.Generic(drawn.platform.asComposePath())
  }
}
