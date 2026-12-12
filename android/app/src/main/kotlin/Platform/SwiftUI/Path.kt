package com.owlorchard.hexchess

import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PathMeasure
import android.graphics.RectF
import android.graphics.Region
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

/// SwiftUI's `RoundedCornerStyle`.
enum class RoundedCornerStyle { circular, continuous }

/// SwiftUI's `FillStyle`.
data class FillStyle(val eoFill: Boolean = false, val antialiased: Boolean = true)

/// SwiftUI's `StrokeStyle`.
data class StrokeStyle(
  val lineWidth: Double = 1.0,
  val lineCap: LineCap = LineCap.butt,
  val lineJoin: LineJoin = LineJoin.miter,
  val miterLimit: Double = 10.0,
  val dash: List<Double> = emptyList(),
  val dashPhase: Double = 0.0,
) {
  enum class LineCap { butt, round, square }
  enum class LineJoin { miter, round, bevel }

  internal fun apply(paint: Paint) {
    paint.style = Paint.Style.STROKE
    paint.strokeWidth = lineWidth.toFloat()
    paint.strokeCap = when (lineCap) {
      LineCap.butt -> Paint.Cap.BUTT
      LineCap.round -> Paint.Cap.ROUND
      LineCap.square -> Paint.Cap.SQUARE
    }
    paint.strokeJoin = when (lineJoin) {
      LineJoin.miter -> Paint.Join.MITER
      LineJoin.round -> Paint.Join.ROUND
      LineJoin.bevel -> Paint.Join.BEVEL
    }
    paint.strokeMiter = miterLimit.toFloat()
    paint.pathEffect = if (dash.size >= 2 && dash.any { it > 0 }) {
      android.graphics.DashPathEffect(FloatArray(dash.size - dash.size % 2) { dash[it].toFloat() }, dashPhase.toFloat())
    } else {
      null
    }
  }
}

/// SwiftUI's `Path`, over Android's: the same calls under the same names, so a drawing ported from
/// the iOS app reads as it did.
///
/// One difference to watch. A Swift `Path` is a value: `var b = a` is a second path. This is an
/// object: write `val b = a.copy()` wherever the Swift goes on to change one of the two.
///
///     Path()                                        Path()
///     Path(rect)                                    Path(rect)
///     Path(ellipseIn: rect)                         Path(ellipseIn = rect)
///     Path(roundedRect: rect, cornerRadius: 8)      Path(roundedRect = rect, cornerRadius = 8.0)
///     Path(roundedRect: r, cornerSize: s)           Path(roundedRect = r, cornerSize = s)
///     Path { p in … }                               Path { p -> … }
///     path.addEllipse(in: rect)                     path.addEllipse(rect)
class Path(
  rect: CGRect? = null,
  ellipseIn: CGRect? = null,
  roundedRect: CGRect? = null,
  cornerRadius: Double = 0.0,
  cornerSize: CGSize? = null,
  style: RoundedCornerStyle = RoundedCornerStyle.continuous,
) {
  internal val platform = android.graphics.Path()

  init {
    if (rect != null) addRect(rect)
    if (ellipseIn != null) addEllipse(ellipseIn)
    if (roundedRect != null) addRoundedRect(roundedRect, cornerSize ?: CGSize(cornerRadius, cornerRadius), style)
  }

  constructor(build: (Path) -> Unit) : this() {
    build(this)
  }

  /// A second path, the same as this one so far — where its last point is included, so a line
  /// added to the copy runs on from there, as it does from a Swift copy.
  fun copy(): Path = Path().also {
    it.platform.set(platform)
    it.currentPoint = currentPoint
    it.subpathStart = subpathStart
  }

  // MARK: Building

  /// Where the path's last point is, in the Swift's sense: null while it's empty.
  var currentPoint: CGPoint? = null
    private set
  private var subpathStart: CGPoint? = null

  fun move(to: CGPoint) {
    platform.moveTo(to.x.toFloat(), to.y.toFloat())
    currentPoint = to
    subpathStart = to
  }

  fun addLine(to: CGPoint) {
    if (currentPoint == null) return move(to)
    platform.lineTo(to.x.toFloat(), to.y.toFloat())
    currentPoint = to
  }

  fun addQuadCurve(to: CGPoint, control: CGPoint) {
    if (currentPoint == null) move(control)
    platform.quadTo(control.x.toFloat(), control.y.toFloat(), to.x.toFloat(), to.y.toFloat())
    currentPoint = to
  }

  fun addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint) {
    if (currentPoint == null) move(control1)
    platform.cubicTo(control1.x.toFloat(), control1.y.toFloat(), control2.x.toFloat(), control2.y.toFloat(), to.x.toFloat(), to.y.toFloat())
    currentPoint = to
  }

  fun closeSubpath() {
    platform.close()
    currentPoint = subpathStart
  }

  fun addRect(rect: CGRect, transform: CGAffineTransform = CGAffineTransform.identity) {
    if (transform.isIdentity) {
      platform.addRect(rect.minX.toFloat(), rect.minY.toFloat(), rect.maxX.toFloat(), rect.maxY.toFloat(), android.graphics.Path.Direction.CW)
      landed(rect.origin)
    } else {
      addPath(Path(rect), transform)
    }
  }

  fun addRects(rects: List<CGRect>) = rects.forEach { addRect(it) }

  fun addEllipse(rect: CGRect, transform: CGAffineTransform = CGAffineTransform.identity) {
    if (transform.isIdentity) {
      platform.addOval(rect.minX.toFloat(), rect.minY.toFloat(), rect.maxX.toFloat(), rect.maxY.toFloat(), android.graphics.Path.Direction.CW)
      landed(CGPoint(rect.maxX, rect.midY))
    } else {
      addPath(Path(ellipseIn = rect), transform)
    }
  }

  fun addRoundedRect(
    rect: CGRect,
    cornerSize: CGSize,
    style: RoundedCornerStyle = RoundedCornerStyle.continuous,
    transform: CGAffineTransform = CGAffineTransform.identity,
  ) {
    if (!transform.isIdentity) {
      val rounded = Path()
      rounded.addRoundedRect(rect, cornerSize, style)
      return addPath(rounded, transform)
    }
    val bounds = rect.standardized
    val half = min(bounds.width, bounds.height) / 2
    val rx = min(abs(cornerSize.width), bounds.width / 2)
    val ry = min(abs(cornerSize.height), bounds.height / 2)
    // The continuous corner takes 1.53 radii of each edge; a corner too big for that is a
    // capsule's end or near it, where the two styles come to the same thing.
    val continuous = style == RoundedCornerStyle.continuous && rx == ry && rx > 0 && rx * continuousReach <= half
    if (continuous) {
      addContinuousRoundedRect(bounds, rx)
    } else {
      platform.addRoundRect(
        bounds.minX.toFloat(), bounds.minY.toFloat(), bounds.maxX.toFloat(), bounds.maxY.toFloat(),
        rx.toFloat(), ry.toFloat(), android.graphics.Path.Direction.CW,
      )
    }
    landed(CGPoint(bounds.minX + rx, bounds.minY))
  }

  /// Apple's continuous corner: the curve eases into the straight edge rather than meeting it at
  /// a tangent. The control points are the ones UIKit's own rounded rectangles are drawn with.
  private fun addContinuousRoundedRect(rect: CGRect, radius: Double) {
    val r = radius
    fun topLeft(x: Double, y: Double) = CGPoint(rect.minX + x * r, rect.minY + y * r)
    fun topRight(x: Double, y: Double) = CGPoint(rect.maxX - x * r, rect.minY + y * r)
    fun bottomRight(x: Double, y: Double) = CGPoint(rect.maxX - x * r, rect.maxY - y * r)
    fun bottomLeft(x: Double, y: Double) = CGPoint(rect.minX + x * r, rect.maxY - y * r)
    fun line(to: CGPoint) = platform.lineTo(to.x.toFloat(), to.y.toFloat())
    fun curve(to: CGPoint, c1: CGPoint, c2: CGPoint) =
      platform.cubicTo(c1.x.toFloat(), c1.y.toFloat(), c2.x.toFloat(), c2.y.toFloat(), to.x.toFloat(), to.y.toFloat())

    val start = topLeft(1.52866483, 0.0)
    platform.moveTo(start.x.toFloat(), start.y.toFloat())
    line(topRight(1.52866471, 0.0))
    curve(topRight(0.66993427, 0.06549600), topRight(1.08849323, 0.0), topRight(0.86840689, 0.0))
    line(topRight(0.63149399, 0.07491100))
    curve(topRight(0.07491176, 0.63149399), topRight(0.37282392, 0.16905899), topRight(0.16906013, 0.37282401))
    curve(topRight(0.0, 1.52866483), topRight(0.0, 0.86840701), topRight(0.0, 1.08849299))
    line(bottomRight(0.0, 1.52866471))
    curve(bottomRight(0.06549569, 0.66993493), bottomRight(0.0, 1.08849323), bottomRight(0.0, 0.86840689))
    line(bottomRight(0.07491111, 0.63149399))
    curve(bottomRight(0.63149399, 0.07491111), bottomRight(0.16905883, 0.37282392), bottomRight(0.37282392, 0.16905883))
    curve(bottomRight(1.52866471, 0.0), bottomRight(0.86840689, 0.0), bottomRight(1.08849323, 0.0))
    line(bottomLeft(1.52866483, 0.0))
    curve(bottomLeft(0.66993397, 0.06549569), bottomLeft(1.08849299, 0.0), bottomLeft(0.86840701, 0.0))
    line(bottomLeft(0.63149399, 0.07491111))
    curve(bottomLeft(0.07491100, 0.63149399), bottomLeft(0.37282401, 0.16905883), bottomLeft(0.16906001, 0.37282392))
    curve(bottomLeft(0.0, 1.52866471), bottomLeft(0.0, 0.86840689), bottomLeft(0.0, 1.08849323))
    line(topLeft(0.0, 1.52866483))
    curve(topLeft(0.06549600, 0.66993397), topLeft(0.0, 1.08849299), topLeft(0.0, 0.86840701))
    line(topLeft(0.07491100, 0.63149399))
    curve(topLeft(0.63149399, 0.07491100), topLeft(0.16906001, 0.37282401), topLeft(0.37282401, 0.16906001))
    curve(topLeft(1.52866483, 0.0), topLeft(0.86840701, 0.0), topLeft(1.08849299, 0.0))
    platform.close()
  }

  fun addLines(lines: List<CGPoint>) {
    val first = lines.firstOrNull() ?: return
    move(first)
    for (point in lines.drop(1)) addLine(point)
  }

  /// An arc of a circle, as SwiftUI draws it on a screen whose y runs down: angles turn clockwise
  /// from three o'clock as they grow, and `clockwise: false` is the way that looks clockwise.
  /// Joined to the path's last point by a line, if it has one.
  fun addArc(
    center: CGPoint,
    radius: Double,
    startAngle: Angle,
    endAngle: Angle,
    clockwise: Boolean,
    transform: CGAffineTransform = CGAffineTransform.identity,
  ) {
    val full = 2 * PI
    var sweep = endAngle.radians - startAngle.radians
    if (clockwise) {
      while (sweep > 0) sweep -= full
      if (sweep < -full) sweep = -full
    } else {
      while (sweep < 0) sweep += full
      if (sweep > full) sweep = full
    }
    if (!transform.isIdentity) return addArc(center, radius, startAngle.radians, sweep, transform)
    addArc(center, radius, startAngle.radians, sweep)
  }

  /// An arc from `startAngle` through `delta`, positive the way that looks clockwise.
  fun addRelativeArc(center: CGPoint, radius: Double, startAngle: Angle, delta: Angle, transform: CGAffineTransform = CGAffineTransform.identity) {
    if (!transform.isIdentity) return addArc(center, radius, startAngle.radians, delta.radians, transform)
    addArc(center, radius, startAngle.radians, delta.radians)
  }

  /// An arc put through a transform, which may make it an ellipse's: as curves of no more than a
  /// quarter turn each, their points transformed. Joined to the path's last point by a line, if
  /// it has one, as the arc with no transform is — where adding it as a path of its own would
  /// start a new outline, and leave a shape that runs through the arc (a round-headed sign) open.
  private fun addArc(center: CGPoint, radius: Double, start: Double, sweep: Double, transform: CGAffineTransform) {
    fun at(angle: Double, along: Double = 0.0) =
      CGPoint(center.x + radius * cos(angle) - along * sin(angle), center.y + radius * sin(angle) + along * cos(angle)).applying(transform)
    addLine(at(start))
    val pieces = maxOf(1, kotlin.math.ceil(abs(sweep) / (PI / 2) - 1e-9).toInt())
    val step = sweep / pieces
    val handle = 4.0 / 3 * tan(step / 4) * radius
    for (piece in 0 until pieces) {
      val from = start + step * piece
      val to = from + step
      addCurve(to = at(to), control1 = at(from, handle), control2 = at(to, -handle))
    }
  }

  private fun addArc(center: CGPoint, radius: Double, start: Double, sweep: Double) {
    val oval = RectF((center.x - radius).toFloat(), (center.y - radius).toFloat(), (center.x + radius).toFloat(), (center.y + radius).toFloat())
    val startDegrees = Math.toDegrees(start).toFloat()
    val sweepDegrees = Math.toDegrees(sweep).toFloat()
    val joins = currentPoint != null
    if (abs(sweepDegrees) >= 359.99f) {
      // Android takes a full turn for none at all. Two halves.
      platform.arcTo(oval, startDegrees, sweepDegrees / 2, !joins)
      platform.arcTo(oval, startDegrees + sweepDegrees / 2, sweepDegrees / 2, false)
    } else {
      platform.arcTo(oval, startDegrees, sweepDegrees, !joins)
    }
    val first = CGPoint(center.x + radius * cos(start), center.y + radius * sin(start))
    if (subpathStart == null || !joins) subpathStart = first
    currentPoint = CGPoint(center.x + radius * cos(start + sweep), center.y + radius * sin(start + sweep))
  }

  /// An arc of `radius` rounding the corner at `tangent1End`, between the line from the path's last
  /// point to it and the line from it to `tangent2End`.
  fun addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: Double) {
    val from = currentPoint ?: return move(tangent1End)
    val ax = from.x - tangent1End.x
    val ay = from.y - tangent1End.y
    val bx = tangent2End.x - tangent1End.x
    val by = tangent2End.y - tangent1End.y
    val aLength = sqrt(ax * ax + ay * ay)
    val bLength = sqrt(bx * bx + by * by)
    val cross = ax * by - ay * bx
    if (aLength == 0.0 || bLength == 0.0 || radius == 0.0 || abs(cross) < 1e-9) return addLine(tangent1End)
    val ux = ax / aLength
    val uy = ay / aLength
    val vx = bx / bLength
    val vy = by / bLength
    val half = kotlin.math.acos((ux * vx + uy * vy).coerceIn(-1.0, 1.0)) / 2
    val reach = radius / tan(half)
    val startPoint = CGPoint(tangent1End.x + ux * reach, tangent1End.y + uy * reach)
    val endPoint = CGPoint(tangent1End.x + vx * reach, tangent1End.y + vy * reach)
    val toCentre = radius / sin(half)
    val bisectorX = ux + vx
    val bisectorY = uy + vy
    val bisectorLength = sqrt(bisectorX * bisectorX + bisectorY * bisectorY)
    val centre = CGPoint(tangent1End.x + bisectorX / bisectorLength * toCentre, tangent1End.y + bisectorY / bisectorLength * toCentre)
    val start = atan2(startPoint.y - centre.y, startPoint.x - centre.x)
    val end = atan2(endPoint.y - centre.y, endPoint.x - centre.x)
    var sweep = end - start
    // The short way round: a corner never turns more than half a circle.
    while (sweep > PI) sweep -= 2 * PI
    while (sweep < -PI) sweep += 2 * PI
    addLine(startPoint)
    addArc(centre, radius, start, sweep)
  }

  fun addPath(path: Path, transform: CGAffineTransform = CGAffineTransform.identity) {
    if (transform.isIdentity) {
      platform.addPath(path.platform)
    } else {
      platform.addPath(path.platform, transform.matrix())
    }
    path.currentPoint?.let { landed(it.applying(transform)) }
  }

  private fun landed(point: CGPoint) {
    currentPoint = point
    subpathStart = point
  }

  // MARK: Asking

  val isEmpty: Boolean get() = platform.isEmpty

  val boundingRect: CGRect
    get() {
      if (platform.isEmpty) return CGRect.nullRect
      val bounds = RectF()
      @Suppress("DEPRECATION")
      platform.computeBounds(bounds, true)
      return CGRect(bounds.left.toDouble(), bounds.top.toDouble(), bounds.width().toDouble(), bounds.height().toDouble())
    }

  fun contains(point: CGPoint, eoFill: Boolean = false): Boolean {
    val bounds = boundingRect
    if (bounds.isNull || !bounds.insetBy(-1.0, -1.0).contains(point)) return false
    // A region is whole pixels: drawn sixteen times the size, to ask to a sixteenth of a point.
    val scaled = android.graphics.Path(platform)
    scaled.fillType = if (eoFill) android.graphics.Path.FillType.EVEN_ODD else android.graphics.Path.FillType.WINDING
    val matrix = Matrix()
    matrix.setTranslate(-bounds.minX.toFloat(), -bounds.minY.toFloat())
    matrix.postScale(hitScale, hitScale)
    scaled.transform(matrix)
    val clip = Region(0, 0, (bounds.width * hitScale).toInt() + 2, (bounds.height * hitScale).toInt() + 2)
    val region = Region()
    region.setPath(scaled, clip)
    return region.contains(((point.x - bounds.minX) * hitScale).toInt(), ((point.y - bounds.minY) * hitScale).toInt())
  }

  // MARK: New paths from this one

  fun applying(transform: CGAffineTransform): Path {
    val result = Path()
    platform.transform(transform.matrix(), result.platform)
    result.currentPoint = currentPoint?.applying(transform)
    result.subpathStart = subpathStart?.applying(transform)
    return result
  }

  fun offsetBy(dx: Double, dy: Double): Path = applying(CGAffineTransform.translation(dx, dy))

  /// The outline of this path stroked, as a shape to fill.
  fun strokedPath(style: StrokeStyle): Path {
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    style.apply(paint)
    val result = Path()
    paint.getFillPath(platform, result.platform)
    return result
  }

  /// The part of this path between two fractions of its length.
  fun trimmedPath(from: Double, to: Double): Path {
    val result = Path()
    val low = min(from, to).coerceIn(0.0, 1.0)
    val high = maxOf(from, to).coerceIn(0.0, 1.0)
    if (high <= low) return result
    var total = 0.0
    val measure = PathMeasure(platform, false)
    do { total += measure.length } while (measure.nextContour())
    if (total <= 0) return result
    val start = low * total
    val stop = high * total
    var walked = 0.0
    val contours = PathMeasure(platform, false)
    do {
      val length = contours.length.toDouble()
      val begin = (start - walked).coerceIn(0.0, length)
      val end = (stop - walked).coerceIn(0.0, length)
      if (end > begin) contours.getSegment(begin.toFloat(), end.toFloat(), result.platform, true)
      walked += length
    } while (contours.nextContour())
    return result
  }

  private fun combined(other: Path, op: android.graphics.Path.Op, eoFill: Boolean): Path {
    val result = Path()
    val mine = android.graphics.Path(platform)
    val theirs = android.graphics.Path(other.platform)
    if (eoFill) {
      mine.fillType = android.graphics.Path.FillType.EVEN_ODD
      theirs.fillType = android.graphics.Path.FillType.EVEN_ODD
    }
    result.platform.op(mine, theirs, op)
    result.windClockwise()
    return result
  }

  /// Turns a path that came out of a set operation so its outlines run the way `addRect`,
  /// `addEllipse` and the rest draw theirs. Core Graphics hands such a path back wound that way, so
  /// a shape added to one afterwards joins it; Android's comes back wound the other, and under the
  /// non-zero rule the same shape cut a hole (a union of two rectangles with a third added inside
  /// filled with a square missing). Only a path that's the wrong way round is touched: it is
  /// redrawn backwards from its own outline, its curves as runs of lines a fiftieth of a point off
  /// at most.
  private fun windClockwise() {
    if (platform.isEmpty) return
    val points = platform.approximate(0.02f)
    val count = points.size / 3
    if (count < 3) return
    // An outline starts wherever two points in a row share a place along the path's length.
    val starts = ArrayList<Int>()
    starts.add(0)
    for (index in 1 until count) {
      if (points[index * 3] == points[(index - 1) * 3]) starts.add(index)
    }
    starts.add(count)
    var doubled = 0.0
    for (contour in 0 until starts.size - 1) {
      val from = starts[contour]
      val to = starts[contour + 1]
      for (index in from until to) {
        val next = if (index + 1 < to) index + 1 else from
        doubled += points[index * 3 + 1].toDouble() * points[next * 3 + 2] - points[next * 3 + 1].toDouble() * points[index * 3 + 2]
      }
    }
    // Positive on a screen whose y runs down is clockwise to the eye: already as wanted.
    if (doubled >= 0) return
    val turned = android.graphics.Path()
    for (contour in 0 until starts.size - 1) {
      val from = starts[contour]
      val to = starts[contour + 1]
      if (to - from < 2) continue
      turned.moveTo(points[(to - 1) * 3 + 1], points[(to - 1) * 3 + 2])
      for (index in to - 2 downTo from) turned.lineTo(points[index * 3 + 1], points[index * 3 + 2])
      turned.close()
    }
    platform.set(turned)
  }

  fun union(other: Path, eoFill: Boolean = false): Path = combined(other, android.graphics.Path.Op.UNION, eoFill)
  fun subtracting(other: Path, eoFill: Boolean = false): Path = combined(other, android.graphics.Path.Op.DIFFERENCE, eoFill)
  fun intersection(other: Path, eoFill: Boolean = false): Path = combined(other, android.graphics.Path.Op.INTERSECT, eoFill)
  fun symmetricDifference(other: Path, eoFill: Boolean = false): Path = combined(other, android.graphics.Path.Op.XOR, eoFill)

  companion object {
    /// How much of an edge a continuous corner takes, in radii.
    private const val continuousReach = 1.52866483
    private const val hitScale = 16f
  }
}

internal fun CGAffineTransform.matrix(): Matrix {
  val matrix = Matrix()
  matrix.setValues(floatArrayOf(a.toFloat(), c.toFloat(), tx.toFloat(), b.toFloat(), d.toFloat(), ty.toFloat(), 0f, 0f, 1f))
  return matrix
}
