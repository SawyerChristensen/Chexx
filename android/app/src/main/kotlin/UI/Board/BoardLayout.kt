package com.owlorchard.hexchess

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/// Where each tile of a board is drawn. Tiles are flat on top, and White is at the bottom. In
/// points (dp), as the Swift's.
internal class BoardLayout(board: BoardShape, fitting: CGSize) {
  /// From the centre of a tile to any of its corners.
  val radius: Double

  /// The board's own size, which fits inside the size asked for. It keeps a tile's radius clear at
  /// the left and the right, so the board never runs to the edge of the screen.
  val size: CGSize
  private val centers: List<CGPoint>

  init {
    val space = fitting
    val unit = UnitBoard.of(board)
    radius = max(0.0, min(space.width / unit.size.width, space.height / unit.size.height))
    size = CGSize(width = unit.size.width * radius, height = unit.size.height * radius)
    centers = unit.centers.map { CGPoint(x = it.x * radius, y = it.y * radius) }
  }

  fun center(of: Cell): CGPoint = centers[of.index]

  /// Where a tile appears with the board turned for a side to be at the bottom.
  fun center(of: Cell, seenFrom: Side): CGPoint {
    val center = center(of = of)
    return if (seenFrom == Side.white) center else CGPoint(x = size.width - center.x, y = size.height - center.y)
  }

  /// The tile at a point. Just outside the board's edge counts, since fingers are not exact.
  fun cell(at: CGPoint): Cell? {
    // The nearest centre is the tile itself, because hexagons are what is nearest to each centre.
    val nearest = centers.indices.minByOrNull { distance(from = at, to = it) } ?: return null
    if (distance(from = at, to = nearest) > radius) return null
    return Cell(index = nearest)
  }

  private fun distance(from: CGPoint, to: Int): Double = hypot(centers[to].x - from.x, centers[to].y - from.y)

  /// How far the board reaches from its middle toward `direction`, a unit vector: to the
  /// farthest corner of a tile that way.
  fun reach(toward: CGVector): Double {
    val middle = CGPoint(x = size.width / 2, y = size.height / 2)
    return centers.flatMap { corners(center = it, radius = radius) }
      .maxOfOrNull { (it.x - middle.x) * toward.dx + (it.y - middle.y) * toward.dy } ?: 0.0
  }

  fun hexagon(at: Cell): List<CGPoint> = corners(center = center(of = at), radius = radius)

  override fun equals(other: Any?): Boolean =
    other is BoardLayout && radius == other.radius && size == other.size && centers == other.centers

  override fun hashCode(): Int = 31 * radius.hashCode() + size.hashCode()

  companion object {
    /// The size of the largest board that fits in `space` with a tile's radius clear above and
    /// below it, as well as the radius it keeps clear at its sides: drawn at that size, no tile is
    /// nearer than a radius to any edge of `space`.
    fun size(of: BoardShape, clearOfEdgesIn: CGSize): CGSize {
      val space = clearOfEdgesIn
      val unit = UnitBoard.of(of).size
      val radius = max(0.0, min(space.width / unit.width, space.height / (unit.height + 2)))
      return CGSize(width = unit.width * radius, height = unit.height * radius)
    }

    /// Width over height.
    fun aspectRatio(of: BoardShape): Double {
      val size = UnitBoard.of(of).size
      return size.width / size.height
    }

    fun corners(center: CGPoint, radius: Double): List<CGPoint> = (0 until 6).map { corner ->
      val angle = corner * PI / 3
      CGPoint(x = center.x + radius * cos(angle), y = center.y + radius * sin(angle))
    }
  }
}

/// A board whose tiles have a radius of one, with its top left corner at zero, and one radius
/// clear at each side.
private class UnitBoard(board: BoardShape) {
  val centers: List<CGPoint>
  val size: CGSize

  init {
    val halfHeight = sqrt(3.0) / 2
    val points = board.coordinates.map { tile ->
      CGPoint(x = tile.q * 1.5, y = -(2 * tile.r + tile.q) * halfHeight)
    }
    // The outermost tiles' side corners are one radius out from their centres.
    val corner = 1.0
    val margin = 1.0
    val left = points.minOf { it.x } - corner - margin
    val right = points.maxOf { it.x } + corner + margin
    val top = points.minOf { it.y } - halfHeight
    val bottom = points.maxOf { it.y } + halfHeight
    centers = points.map { CGPoint(x = it.x - left, y = it.y - top) }
    size = CGSize(width = right - left, height = bottom - top)
  }

  companion object {
    /// A shape's unit board is worked out once: a layout is made at every size a board is drawn at.
    private val made = java.util.concurrent.ConcurrentHashMap<List<HexCoordinate>, UnitBoard>()

    fun of(board: BoardShape): UnitBoard = made.getOrPut(board.coordinates) { UnitBoard(board) }
  }
}
