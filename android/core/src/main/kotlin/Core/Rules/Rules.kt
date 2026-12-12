package com.owlorchard.hexchess

/// A variant compiled into tables, once, so that making moves is only table lookups.
///
/// Tables about a piece on a tile have one row per `row(code, cell)`.
///
/// ANDROID: a code and a cell are `Int`s, and the tables plain arrays of numbers (`FlatTable.kt`).
class Rules internal constructor(
  val board: BoardShape, pieces: List<PieceKind>, setup: Setup, promotion: PromotionRule, val draws: DrawRules,
) {
  val cellCount: Int = board.cellCount
  val kinds: List<PieceKind> = pieces

  /// How many directions any piece here slides in.
  internal val directionCount: Int

  /// The tiles from a cell to the edge. Row: cell × directionCount + direction.
  internal val rays: FlatLists

  /// By code: a bit for each direction the piece slides in.
  internal val slides: IntArray

  /// By code: a bit for each direction in which to look to find the piece attacking you.
  internal val slidesSeenFrom: IntArray

  internal val leaps: FlatLists
  internal val pawnCaptures: FlatLists

  /// The tiles a pawn may push over, nearest first. Row: row(code, cell) × pathsPerPawn + path.
  internal val pawnPaths: FlatLists
  internal val pathsPerPawn: Int
  val isPawn: BooleanArray
  internal val allowsEnPassant: BooleanArray

  /// By side: the pieces that leap or capture as pawns.
  internal val steppers: FlatLists

  /// Where a leaper or pawn could attack a cell from.
  internal val stepsTo: FlatLists

  internal val promotes: BooleanArray

  /// Kinds, as numbers.
  internal val promotionChoices: IntArray

  val isRoyal: BooleanArray
  internal val setup: List<PlacedPiece>

  internal val keys: LongArray
  internal val blackToMoveKey: ULong

  init {
    val compiled = CompiledPieces(board = board, pieces = pieces, mirror = setup.black)
    val count = board.cellCount

    directionCount = compiled.directions.size
    rays = FlatLists(compiled.rays)
    slides = compiled.slides
    slidesSeenFrom = compiled.slidesSeenFrom
    leaps = FlatLists(compiled.leaps.asList())
    pawnCaptures = FlatLists(compiled.pawnCaptures.asList())
    pathsPerPawn = compiled.pathsPerPawn
    pawnPaths = FlatLists(compiled.pawnPaths.asList())
    isPawn = compiled.isPawn
    allowsEnPassant = compiled.allowsEnPassant
    steppers = FlatLists(compiled.steppers.map { it.toIntArray() })
    stepsTo = FlatLists(compiled.stepsTo.asList())
    promotes = compiled.promotionTiles(promotion.zone)
    promotionChoices = promotion.choices.map { it.rawValue }.toIntArray()
    isRoyal = BooleanArray(Piece.codeCount) { code ->
      pieces.any { it.isRoyal && it.id.rawValue == code.codeKind }
    }
    this.setup = setup.pieces(of = pieces, on = board)

    keys = LongArray(Piece.codeCount * count) { hashKey(it.toULong() + 1uL).toLong() }
    blackToMoveKey = hashKey(0uL)

    for (side in Side.entries) {
      val royals = this.setup.filter { it.piece.side == side && isRoyal[it.piece.code] }
      require(royals.size == 1) { "each side needs exactly one royal piece" }
    }
    require(promotionChoices.all { choice -> pieces.any { it.id.rawValue == choice } }) {
      "a pawn promotes to a piece this variant does not have"
    }
  }

  fun row(code: Int, cell: Int): Int = code * cellCount + cell

  /// How many single pushes a pawn needs to promote from each tile. Nil where it cannot.
  fun pushesToPromotion(code: Int): List<Int?> {
    val result = arrayOfNulls<Int>(cellCount)
    for (cell in 0 until cellCount) if (promotes[row(code, cell)]) result[cell] = 0
    for (distance in 1..cellCount) {
      for (cell in 0 until cellCount) {
        if (result[cell] != null) continue
        val reaches = (0 until pathsPerPawn).any { path ->
          val next = pawnPaths.first(row(code, cell) * pathsPerPawn + path)
          next >= 0 && result[next] == distance - 1
        }
        if (reaches) result[cell] = distance
      }
    }
    return result.asList()
  }

  /// The part of a position's hash that says this piece is on this tile.
  internal fun key(code: Int, cell: Int): ULong = keys[code * cellCount + cell].toULong()

  /// The part of a position's hash that says this pawn may be captured en passant. Code zero is
  /// an empty tile, so its row is free.
  internal fun enPassantKey(pawn: Int): ULong = keys[pawn].toULong()
}

/// The same number every time, so a hash means the same thing in every run.
private fun hashKey(seed: ULong): ULong {
  var z = seed * 0x9E37_79B9_7F4A_7C15uL + 0x1234_5678_9ABC_DEF1uL
  z = (z xor (z shr 30)) * 0xBF58_476D_1CE4_E5B9uL
  z = (z xor (z shr 27)) * 0x94D0_49BB_1331_11EBuL
  return z xor (z shr 31)
}
