package com.owlorchard.hexchess

/// A move: where from, where to, and what a promoting pawn becomes.
///
/// ANDROID: a value class over one `Int` (the from tile in its low byte, then the to tile, then
/// the promotion and a bit that says there is one), so that the CPU's millions of moves are
/// numbers, not objects. Made and read as the Swift's: `Move(from = a, to = b, promotion = kind)`.
@JvmInline
value class Move internal constructor(internal val packed: Int) {
  constructor(from: Cell, to: Cell, promotion: PieceKind.ID? = null) : this(
    if (promotion == null) pack(from.index, to.index) else pack(from.index, to.index, promotion.rawValue))

  val from: Cell get() = Cell(index = packed and 0xFF)
  val to: Cell get() = Cell(index = (packed shr 8) and 0xFF)
  val promotion: PieceKind.ID? get() = if (packed and hasPromotion == 0) null else PieceKind.ID(rawValue = promotionRaw)

  /// The promotion's number, zero without one.
  internal val promotionRaw: Int get() = (packed shr 16) and 0xFF
  internal val promotes: Boolean get() = packed and hasPromotion != 0

  override fun toString(): String = "Move(from=${from.index}, to=${to.index}, promotion=${promotion?.rawValue})"

  companion object {
    internal const val hasPromotion = 1 shl 24

    /// A tile is a byte, as the Swift's `Cell` is: one that is not would be read back as another.
    internal fun pack(from: Int, to: Int): Int {
      require(from in 0..255 && to in 0..255) { "a board has at most 255 tiles" }
      return from or (to shl 8)
    }

    internal fun pack(from: Int, to: Int, promotion: Int): Int =
      pack(from, to) or ((promotion and 0xFF) shl 16) or hasPromotion
  }
}

/// A move that was played, and what it did.
data class MoveRecord(
  val move: Move,
  /// The piece that moved, as it was before any promotion.
  val piece: Piece,
  val captured: Piece?,
  /// Where the captured piece stood. Only differs from `move.to` en passant.
  val capturedOn: Cell?,
  /// Tiles giving check to the other side.
  val checkers: List<Cell>,
  val isCheckmate: Boolean,
  /// For example "fxg5", "Qe7+" or "k10=Q#".
  val notation: String,
) {
  val isEnPassant: Boolean get() = capturedOn != null && capturedOn != move.to
  val isCheck: Boolean get() = checkers.isNotEmpty()

  companion object
}
