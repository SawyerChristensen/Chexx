package com.owlorchard.hexchess

/// What each side has taken in a game, and who is ahead on the board, as the player bars show
/// them (`PlayerBar`): chess.com's row of captured pieces and its "+3".
class GameMaterial(game: Game) {
  private val takenByWhite: List<Piece>
  private val takenByBlack: List<Piece>
  /// White's pieces on the board less Black's, by the pieces' values.
  private val balance: Int

  init {
    val variant = game.variant
    fun value(piece: Piece): Int = variant.kind(withID = piece.kind)?.value ?: 0

    val white = mutableListOf<Piece>()
    val black = mutableListOf<Piece>()
    for (record in game.records) {
      val captured = record.captured ?: continue
      if (record.piece.side == Side.white) white.add(captured) else black.add(captured)
    }
    // The least valuable first, the pieces of a kind together: pawns, knights, bishops, rooks,
    // queens.
    fun inOrder(pieces: List<Piece>): List<Piece> =
      pieces.sortedWith(compareBy<Piece> { value(it) }.thenBy { it.kind.rawValue.toInt() })
    takenByWhite = inOrder(white)
    takenByBlack = inOrder(black)
    // From the board, not from what was taken: a promoted pawn counts as what it became.
    balance = game.position.pieces.fold(0) { sum, placed ->
      sum + (if (placed.piece.side == Side.white) 1 else -1) * value(placed.piece)
    }
  }

  /// The pieces `side` has taken, the least valuable first.
  fun taken(by: Side): List<Piece> = if (by == Side.white) takenByWhite else takenByBlack

  /// By how much `side` is ahead on the board; null unless it is.
  fun lead(of: Side): Int? {
    val lead = if (of == Side.white) balance else -balance
    return if (lead > 0) lead else null
  }

  override fun equals(other: Any?): Boolean =
    other is GameMaterial && takenByWhite == other.takenByWhite && takenByBlack == other.takenByBlack && balance == other.balance

  override fun hashCode(): Int = listOf(takenByWhite, takenByBlack, balance).hashCode()
}
