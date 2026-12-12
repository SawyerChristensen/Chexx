package com.owlorchard.hexchess

/// A tile's place on an endless hex grid, in axial coordinates.
///
/// `q` counts files from left to right and `r` counts tiles up a file. The direction from any tile
/// to its upper-right neighbour is always `(1, 0)`, whichever half of the board it is on, so no rule
/// needs left, centre and right cases.
data class HexCoordinate(val q: Int, val r: Int) {
  operator fun plus(step: HexVector): HexCoordinate = HexCoordinate(q = q + step.q, r = r + step.r)

  companion object
}

/// A step from one tile to another.
data class HexVector(val q: Int, val r: Int) {
  operator fun plus(b: HexVector): HexVector = HexVector(q = q + b.q, r = r + b.r)

  operator fun times(count: Int): HexVector = HexVector(q = q * count, r = r * count)

  operator fun unaryMinus(): HexVector = HexVector(q = -q, r = -r)

  // MARK: - Directions

  companion object {
    val up = HexVector(q = 0, r = 1)
    val upRight = HexVector(q = 1, r = 0)
    val downRight = HexVector(q = 1, r = -1)
    val down = HexVector(q = 0, r = -1)
    val downLeft = HexVector(q = -1, r = 0)
    val upLeft = HexVector(q = -1, r = 1)

    /// The six directions across a tile's edges, clockwise from up. A rook's.
    val orthogonals: List<HexVector> = listOf(up, upRight, downRight, down, downLeft, upLeft)

    /// The six directions through a tile's corners, clockwise from one o'clock. A bishop's.
    val diagonals: List<HexVector> = orthogonals.indices.map { orthogonals[it] + orthogonals[(it + 1) % 6] }

    /// The twelve knight jumps: two tiles straight, then one to either side.
    val knightJumps: List<HexVector> = orthogonals.indices.flatMap { i ->
      listOf(orthogonals[i] * 2 + orthogonals[(i + 1) % 6], orthogonals[i] * 2 + orthogonals[(i + 5) % 6])
    }
  }
}

// MARK: - Seeing the board from the other side

/// How Black's army and Black's "forward" relate to White's.
enum class Mirror {
  /// Top to bottom: each piece faces its counterpart on the same file. Gliński's.
  flipped,

  /// Turned half way round: each piece faces its counterpart on the opposite file.
  rotated;

  internal fun apply(to: HexVector): HexVector = when (this) {
    flipped -> HexVector(q = to.q, r = -to.q - to.r)
    rotated -> -to
  }

  /// Mirrors a tile about the centre of the grid, where `BoardShape.hexagon` is built.
  internal fun apply(to: HexCoordinate): HexCoordinate {
    val step = apply(to = HexVector(q = to.q, r = to.r))
    return HexCoordinate(q = step.q, r = step.r)
  }
}
