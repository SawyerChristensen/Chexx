package com.owlorchard.hexchess

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

// Core Graphics' geometry, as the Swift is written against it: points, not pixels, in Doubles
// (CGFloat), so a drawing ported from the iOS app keeps its numbers as they are. Immutable: where
// the Swift changes one in place (`rect.origin.x += 4`), the Kotlin makes another (`rect.copy(…)`
// or `offsetBy`).

data class CGPoint(val x: Double = 0.0, val y: Double = 0.0) {
  operator fun plus(other: CGPoint) = CGPoint(x + other.x, y + other.y)
  operator fun minus(other: CGPoint) = CGPoint(x - other.x, y - other.y)
  operator fun times(scale: Double) = CGPoint(x * scale, y * scale)

  fun applying(transform: CGAffineTransform) = transform.apply(this)

  companion object {
    val zero = CGPoint(0.0, 0.0)
  }
}

data class CGVector(val dx: Double = 0.0, val dy: Double = 0.0) {
  companion object {
    val zero = CGVector(0.0, 0.0)
  }
}

data class CGSize(val width: Double = 0.0, val height: Double = 0.0) {
  operator fun times(scale: Double) = CGSize(width * scale, height * scale)

  companion object {
    val zero = CGSize(0.0, 0.0)
  }
}

data class CGRect(val x: Double = 0.0, val y: Double = 0.0, val width: Double = 0.0, val height: Double = 0.0) {
  constructor(origin: CGPoint, size: CGSize) : this(origin.x, origin.y, size.width, size.height)

  val origin: CGPoint get() = CGPoint(x, y)
  val size: CGSize get() = CGSize(width, height)
  val minX: Double get() = min(x, x + width)
  val midX: Double get() = x + width / 2
  val maxX: Double get() = max(x, x + width)
  val minY: Double get() = min(y, y + height)
  val midY: Double get() = y + height / 2
  val maxY: Double get() = max(y, y + height)
  val center: CGPoint get() = CGPoint(midX, midY)
  val isEmpty: Boolean get() = width == 0.0 || height == 0.0
  val isNull: Boolean get() = x.isInfinite() || y.isInfinite()

  /// Positive width and height, the same rectangle.
  val standardized: CGRect get() = CGRect(minX, minY, abs(width), abs(height))

  fun insetBy(dx: Double, dy: Double): CGRect = CGRect(minX + dx, minY + dy, abs(width) - 2 * dx, abs(height) - 2 * dy)
  fun offsetBy(dx: Double, dy: Double): CGRect = CGRect(x + dx, y + dy, width, height)

  fun contains(point: CGPoint): Boolean = point.x >= minX && point.x < maxX && point.y >= minY && point.y < maxY
  fun contains(other: CGRect): Boolean = other.minX >= minX && other.maxX <= maxX && other.minY >= minY && other.maxY <= maxY
  fun intersects(other: CGRect): Boolean = !intersection(other).isNull && !intersection(other).isEmpty

  fun union(other: CGRect): CGRect {
    if (isNull) return other
    if (other.isNull) return this
    val left = min(minX, other.minX)
    val top = min(minY, other.minY)
    return CGRect(left, top, max(maxX, other.maxX) - left, max(maxY, other.maxY) - top)
  }

  fun intersection(other: CGRect): CGRect {
    val left = max(minX, other.minX)
    val top = max(minY, other.minY)
    val right = min(maxX, other.maxX)
    val bottom = min(maxY, other.maxY)
    return if (right < left || bottom < top) nullRect else CGRect(left, top, right - left, bottom - top)
  }

  fun applying(transform: CGAffineTransform): CGRect {
    val corners = listOf(CGPoint(minX, minY), CGPoint(maxX, minY), CGPoint(minX, maxY), CGPoint(maxX, maxY)).map(transform::apply)
    val left = corners.minOf { it.x }
    val top = corners.minOf { it.y }
    return CGRect(left, top, corners.maxOf { it.x } - left, corners.maxOf { it.y } - top)
  }

  companion object {
    val zero = CGRect(0.0, 0.0, 0.0, 0.0)

    /// `CGRect.null`: the rectangle nothing is in, which a union starts from.
    val nullRect = CGRect(Double.POSITIVE_INFINITY, Double.POSITIVE_INFINITY, 0.0, 0.0)
  }
}

/// `[a b c d tx ty]`, as Core Graphics writes it: x′ = a·x + c·y + tx, y′ = b·x + d·y + ty.
data class CGAffineTransform(
  val a: Double = 1.0, val b: Double = 0.0,
  val c: Double = 0.0, val d: Double = 1.0,
  val tx: Double = 0.0, val ty: Double = 0.0,
) {
  val isIdentity: Boolean get() = this == identity

  fun apply(point: CGPoint) = CGPoint(a * point.x + c * point.y + tx, b * point.x + d * point.y + ty)

  /// This transform after `other`: a point goes through `other` first, as with
  /// `CGAffineTransform.concatenating` read the other way round. What `translatedBy`, `scaledBy`
  /// and `rotated(by:)` do — the new step applies to the drawing before everything already here.
  private fun before(other: CGAffineTransform) = CGAffineTransform(
    a = other.a * a + other.b * c,
    b = other.a * b + other.b * d,
    c = other.c * a + other.d * c,
    d = other.c * b + other.d * d,
    tx = other.tx * a + other.ty * c + tx,
    ty = other.tx * b + other.ty * d + ty,
  )

  fun translatedBy(x: Double, y: Double) = before(CGAffineTransform(tx = x, ty = y))
  fun scaledBy(x: Double, y: Double) = before(CGAffineTransform(a = x, d = y))
  fun rotated(by: Double): CGAffineTransform {
    val cosine = cos(by)
    val sine = sin(by)
    return before(CGAffineTransform(a = cosine, b = sine, c = -sine, d = cosine))
  }

  /// `self.concatenating(other)`: this transform first, then `other`.
  fun concatenating(other: CGAffineTransform) = other.before(this)

  fun inverted(): CGAffineTransform {
    val determinant = a * d - b * c
    if (determinant == 0.0) return this
    return CGAffineTransform(
      a = d / determinant, b = -b / determinant,
      c = -c / determinant, d = a / determinant,
      tx = (c * ty - d * tx) / determinant, ty = (b * tx - a * ty) / determinant,
    )
  }

  companion object {
    val identity = CGAffineTransform()

    fun translation(x: Double, y: Double) = CGAffineTransform(tx = x, ty = y)
    fun scale(x: Double, y: Double) = CGAffineTransform(a = x, d = y)
    fun rotation(angle: Double) = identity.rotated(by = angle)
  }
}

/// SwiftUI's `Angle`.
data class Angle(val radians: Double) : Comparable<Angle> {
  val degrees: Double get() = radians * 180 / PI

  operator fun plus(other: Angle) = Angle(radians + other.radians)
  operator fun minus(other: Angle) = Angle(radians - other.radians)
  operator fun times(scale: Double) = Angle(radians * scale)
  operator fun div(scale: Double) = Angle(radians / scale)
  operator fun unaryMinus() = Angle(-radians)
  override fun compareTo(other: Angle) = radians.compareTo(other.radians)

  companion object {
    val zero = Angle(0.0)

    fun degrees(degrees: Double) = Angle(degrees * PI / 180)
    fun radians(radians: Double) = Angle(radians)
  }
}

/// SwiftUI's `UnitPoint`: a place in a rectangle, as fractions of it.
data class UnitPoint(val x: Double, val y: Double) {
  companion object {
    val zero = UnitPoint(0.0, 0.0)
    val center = UnitPoint(0.5, 0.5)
    val leading = UnitPoint(0.0, 0.5)
    val trailing = UnitPoint(1.0, 0.5)
    val top = UnitPoint(0.5, 0.0)
    val bottom = UnitPoint(0.5, 1.0)
    val topLeading = UnitPoint(0.0, 0.0)
    val topTrailing = UnitPoint(1.0, 0.0)
    val bottomLeading = UnitPoint(0.0, 1.0)
    val bottomTrailing = UnitPoint(1.0, 1.0)
  }
}

/// SwiftUI's `EdgeInsets`.
data class EdgeInsets(val top: Double = 0.0, val leading: Double = 0.0, val bottom: Double = 0.0, val trailing: Double = 0.0)

/// `hypot`, `lerp` and the clamps the Swift leans on.
fun hypot(x: Double, y: Double): Double = kotlin.math.hypot(x, y)

fun Double.clamped(to: ClosedFloatingPointRange<Double>): Double = coerceIn(to.start, to.endInclusive)
fun Int.clamped(to: IntRange): Int = coerceIn(to.first, to.last)

/// Swift's `truncatingRemainder(dividingBy:)`: the sign of the dividend, as Kotlin's `%` on Doubles.
fun Double.truncatingRemainder(dividingBy: Double): Double = this % dividingBy

/// Swift's `isMultiple(of:)`.
fun Int.isMultiple(of: Int): Boolean = if (of == 0) this == 0 else this % of == 0
