package com.owlorchard.hexchess

/// The move format of 1.x: a variant byte, then two bytes for each move, from and to. A promotion
/// adds 91 to 94 to the second byte.
///
/// Still written, not just read: the other player of an online or iMessage game may be on 1.x, and
/// the Cloud Functions read it. Only Gliński's game fits, because tile numbers stop at 90.
///
/// The Swift's bytes (`[UInt8]`) are whole numbers from 0 to 255 here, a `List<Int>`, as the
/// server's JSON and the recorded games have them; a number that is no byte is refused.
object HexPgnV1 {
  /// 1.x reserved 1, 10 and 11 for other games but never wrote them.
  internal const val glinskiByte = 0
  private const val promotionBase = 91
  private val promotions = listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight)
  private val board = Variant.glinski.board

  /// Ignores a half-written last move, as 1.x does.
  fun moves(from: List<Int>): List<Move> {
    val bytes = from
    val variant = bytes.firstOrNull() ?: return emptyList()
    if (variant != glinskiByte) throw FormatError.unknownVariant("$variant")

    val moves = mutableListOf<Move>()
    var index = 1
    while (index + 1 < bytes.size) {
      val side = if (moves.size % 2 == 0) Side.white else Side.black
      moves.add(move(bytes[index], bytes[index + 1], by = side))
      index += 2
    }
    return moves
  }

  /// Always starts with the variant byte, even with no moves.
  fun bytes(`for`: List<Move>): List<Int> {
    val bytes = mutableListOf(glinskiByte)
    for (move in `for`) {
      var to = move.to.index
      val promotion = move.promotion
      if (promotion != null) {
        val choice = promotions.indexOf(promotion)
        if (choice < 0) throw FormatError.unreadableMove("$move")
        to += promotionBase + choice
      }
      // The Swift stops here on a number that is no byte; no board of 1.x's has such a tile.
      if (move.from.index !in 0..255 || to !in 0..255) throw FormatError.unreadableMove("$move")
      bytes.add(move.from.index)
      bytes.add(to)
    }
    return bytes
  }

  /// One move from its two bytes. The side tells promotions apart.
  internal fun move(from: Int, to: Int, by: Side): Move {
    val side = by
    if (from !in 0 until board.cellCount || to !in 0..255) throw FormatError.unreadableMove("$from $to")
    val origin = Cell(index = from)
    if (to < promotionBase) return Move(from = origin, to = Cell(index = to))

    // The bytes for different pieces overlap, but only one of them names a tile this side can
    // promote on: those are at least six apart.
    for ((choice, kind) in promotions.withIndex()) {
      val tile = to - promotionBase - choice
      if (tile < 0 || tile >= board.cellCount) continue
      val cell = Cell(index = tile)
      if (isEndOfFile(cell, `for` = side)) return Move(from = origin, to = cell, promotion = kind)
    }
    throw FormatError.unreadableMove("$from $to")
  }

  private fun isEndOfFile(cell: Cell, `for`: Side): Boolean {
    val ahead = if (`for` == Side.white) HexVector.up else HexVector.down
    return board.cell(at = board.coordinate(of = cell) + ahead) == null
  }
}
