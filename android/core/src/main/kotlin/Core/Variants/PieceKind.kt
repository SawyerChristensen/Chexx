package com.owlorchard.hexchess

enum class Side(val rawValue: Int) {
  white(0),
  black(1);

  val opponent: Side get() = if (this == white) black else white

  companion object {
    fun fromRaw(rawValue: Int): Side? = entries.getOrNull(rawValue)
  }
}

/// What a piece is and how it moves. A value, so a variant can invent one.
class PieceKind(
  val id: ID,
  /// Permanent: names the piece's artwork and translation, and appears in saved games.
  val name: String,
  /// For setups and move notation.
  val letter: Char,
  /// In pawns. Ignored for a royal piece.
  val value: Int,
  /// The piece that must not be captured. Each side has exactly one.
  val isRoyal: Boolean = false,
  val movement: Movement,
) {
  /// A number from 1 to 15. Two variants may use one number for different pieces.
  @JvmInline
  value class ID(val rawValue: Int) {
    companion object {
      val pawn = ID(rawValue = 1)
      val knight = ID(rawValue = 2)
      val bishop = ID(rawValue = 3)
      val rook = ID(rawValue = 4)
      val queen = ID(rawValue = 5)
      val king = ID(rawValue = 6)
    }
  }

  // MARK: - The usual army

  companion object {
    val knight = PieceKind(
      id = ID.knight, name = "knight", letter = 'N', value = 3, movement = Movement.steps(leaps = HexVector.knightJumps))
    val bishop = PieceKind(
      id = ID.bishop, name = "bishop", letter = 'B', value = 3, movement = Movement.steps(slides = HexVector.diagonals))
    val rook = PieceKind(
      id = ID.rook, name = "rook", letter = 'R', value = 5, movement = Movement.steps(slides = HexVector.orthogonals))
    val queen = PieceKind(
      id = ID.queen, name = "queen", letter = 'Q', value = 9,
      movement = Movement.steps(slides = HexVector.orthogonals + HexVector.diagonals))
    val king = PieceKind(
      id = ID.king, name = "king", letter = 'K', value = 0, isRoyal = true,
      movement = Movement.steps(leaps = HexVector.orthogonals + HexVector.diagonals))

    fun pawn(movement: PawnMovement): PieceKind =
      PieceKind(id = ID.pawn, name = "pawn", letter = 'P', value = 1, movement = Movement.pawn(movement))
  }
}

/// A piece on the board.
data class Piece(val side: Side, val kind: PieceKind.ID) {
  companion object
}

/// ANDROID: the cases keep the Swift's lower-case names. `pawn`'s value, which has no label in
/// the Swift, is `movement`.
sealed interface Movement {
  /// Slides go any distance until blocked; leaps go straight to their tile. Both capture.
  data class steps(val slides: List<HexVector> = emptyList(), val leaps: List<HexVector> = emptyList()) : Movement

  data class pawn(val movement: PawnMovement) : Movement
}

/// A pawn's moves, written from White's side. Black's are mirrored.
data class PawnMovement(
  /// Directions it may move in without capturing.
  val pushes: List<HexVector>,
  /// Directions it captures in.
  val captures: List<HexVector>,
  /// How far a pawn may push from these tiles, by White's names for them. One tile elsewhere.
  /// Belongs to the tile, not the pawn: in Gliński's game a pawn that captures its way onto
  /// another pawn's starting tile may still push two.
  val longPushes: Map<String, Int>,
  val enPassant: Boolean,
) {
  companion object
}
