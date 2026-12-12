package com.owlorchard.hexchess

import kotlin.math.max
import kotlin.math.min

/// SwiftUI's `RectangleCornerRadii`: a radius of its own for each corner of a rectangle. Leading is
/// the left, as it is for a path (which has no reading direction).
///
///     Path(roundedRect: r, cornerRadii:                 Path(roundedRect = r, cornerRadii =
///          .init(topLeading: 8, bottomLeading: 1,            RectangleCornerRadii(topLeading = 8.0, bottomLeading = 1.0,
///                bottomTrailing: 1, topTrailing: 8))                              bottomTrailing = 1.0, topTrailing = 8.0))
data class RectangleCornerRadii(
  val topLeading: Double = 0.0,
  val bottomLeading: Double = 0.0,
  val bottomTrailing: Double = 0.0,
  val topTrailing: Double = 0.0,
)

/// SwiftUI's `Path(roundedRect:cornerRadii:style:)`: a rectangle with each corner rounded by its
/// own radius — a wireless set's shoulders, a sign's arched head.
///
/// The outline is SwiftUI's own, point for point (read off `Path.forEach` on the Mac): from the
/// middle of the right edge down and round by the bottom, each corner three curves. A continuous
/// corner takes 1.53 radii of each edge it turns between. Where two corners want more of an edge
/// than it has, they share it by their radii, a corner's radius is no more than its share of
/// either edge, and the curve into a shortened edge is drawn in: its two handles slide from where
/// they stand for a full reach (0.868 and 1.088 radii from the corner) to 0.82 and 0.96 radii for
/// one that is only a radius long, evenly between.
fun Path(roundedRect: CGRect, cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = RoundedCornerStyle.continuous): Path {
  val rect = roundedRect.standardized
  val path = Path()

  /// How much of an edge `length` long a corner of `radius` gets, with `other` at its far end.
  fun share(radius: Double, other: Double, length: Double): Double =
    if (radius + other > 0) length * radius / (radius + other) else 0.0

  val topLeading = max(0.0, cornerRadii.topLeading)
  val bottomLeading = max(0.0, cornerRadii.bottomLeading)
  val bottomTrailing = max(0.0, cornerRadii.bottomTrailing)
  val topTrailing = max(0.0, cornerRadii.topTrailing)

  /// A corner at `at`: `back` points along the edge the outline arrives by, away from the corner,
  /// and `on` along the edge it leaves by. `arriving` and `leaving` are its shares of those edges.
  class Corner(val at: CGPoint, val back: CGPoint, val on: CGPoint, radius: Double, val arriving: Double, val leaving: Double) {
    val radius = min(radius, min(arriving, leaving))

    fun point(alongBack: Double, alongOn: Double) = CGPoint(at.x + back.x * alongBack + on.x * alongOn, at.y + back.y * alongBack + on.y * alongOn)

    fun add(to: Path) {
      val r = radius
      if (!(r > 0)) {
        to.addLine(to = at)
        return
      }
      if (style == RoundedCornerStyle.circular) {
        val handle = r * (1 - 0.5522847498)
        to.addLine(to = point(r, 0.0))
        to.addCurve(to = point(0.0, r), control1 = point(handle, 0.0), control2 = point(0.0, handle))
        return
      }
      val reachBack = min(r * reach, arriving)
      val reachOn = min(r * reach, leaving)
      // How far a shortened reach has drawn its handles in: 1 for a full one, 0 for a radius.
      fun drawn(length: Double): Double = ((length / r - 1) / (reach - 1)).coerceIn(0.0, 1.0)
      fun outer(length: Double): Double = (0.96 + (1.08849323 - 0.96) * drawn(length)) * r
      fun inner(length: Double): Double = (0.82 + (0.86840689 - 0.82) * drawn(length)) * r
      to.addLine(to = point(reachBack, 0.0))
      to.addCurve(to = point(0.63149399 * r, 0.07491100 * r), control1 = point(outer(reachBack), 0.0), control2 = point(inner(reachBack), 0.0))
      to.addCurve(
        to = point(0.07491100 * r, 0.63149399 * r),
        control1 = point(0.37282392 * r, 0.16905883 * r), control2 = point(0.16905883 * r, 0.37282392 * r),
      )
      to.addCurve(to = point(0.0, reachOn), control1 = point(0.0, inner(reachOn)), control2 = point(0.0, outer(reachOn)))
    }
  }

  val up = CGPoint(0.0, -1.0)
  val down = CGPoint(0.0, 1.0)
  val left = CGPoint(-1.0, 0.0)
  val right = CGPoint(1.0, 0.0)
  val bottomRight = Corner(
    CGPoint(rect.maxX, rect.maxY), back = up, on = left, radius = bottomTrailing,
    arriving = share(bottomTrailing, topTrailing, rect.height), leaving = share(bottomTrailing, bottomLeading, rect.width),
  )
  val bottomLeft = Corner(
    CGPoint(rect.minX, rect.maxY), back = right, on = up, radius = bottomLeading,
    arriving = share(bottomLeading, bottomTrailing, rect.width), leaving = share(bottomLeading, topLeading, rect.height),
  )
  val topLeft = Corner(
    CGPoint(rect.minX, rect.minY), back = down, on = right, radius = topLeading,
    arriving = share(topLeading, bottomLeading, rect.height), leaving = share(topLeading, topTrailing, rect.width),
  )
  val topRight = Corner(
    CGPoint(rect.maxX, rect.minY), back = left, on = down, radius = topTrailing,
    arriving = share(topTrailing, topLeading, rect.width), leaving = share(topTrailing, bottomTrailing, rect.height),
  )
  path.move(to = CGPoint(rect.maxX, rect.midY + (topRight.radius - bottomRight.radius) / 2))
  bottomRight.add(to = path)
  bottomLeft.add(to = path)
  topLeft.add(to = path)
  topRight.add(to = path)
  path.closeSubpath()
  return path
}

/// How much of an edge a continuous corner takes, in radii.
private const val reach = 1.52866483
